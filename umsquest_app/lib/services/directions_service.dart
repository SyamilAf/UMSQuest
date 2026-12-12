import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import '../models/localized_text.dart';

import '../platform/directions_client_io.dart'
    if (dart.library.js_interop) '../platform/directions_client_web.dart';

/// A point on a route.
class RoutePoint {
  const RoutePoint(this.lat, this.lng);
  final double lat;
  final double lng;
}

/// How the player travels: walking, by bike or by car. Each mode keeps all
/// of its routing settings here, in one place.
///
/// Values were checked against real Mapbox routes on campus (December 2026):
/// cycling routes ran at 4.1-6.0 m/s, driving at 5.3-10.1 m/s, and the
/// one-way roads made some car and bike routes 8-13x the straight-line
/// distance (382 m apart was a 4.9 km drive one way and 2.95 km back).
enum TravelMode {
  walking(
    profile: 'mapbox/walking',
    fallbackSpeed: 1.25, // m/s, a relaxed campus walk
    minSpeed: 0.8,
    maxSpeed: 2.0,
    // A walking route many times longer than the straight line usually means
    // Mapbox detoured around a campus path it doesn't know (existing rule).
    detourFactor: 4,
    detourSlackMeters: 300,
    allowsStraightLine: true,
    // Navigation: unchanged from before travel modes.
    nearbyMeters: 70,
    arriveMeters: 25,
    rerouteMeters: 40,
  ),
  cycling(
    profile: 'mapbox/cycling',
    fallbackSpeed: 4.2, // m/s, about 15 km/h
    minSpeed: 2.5,
    maxSpeed: 7.0,
    // Bikes stay on the roads, so the road loop is the real route even when
    // it's long (measured: 10.5x for 382 m). Only reject a route that
    // clearly leaves campus.
    detourFactor: 8,
    detourSlackMeters: 1500,
    allowsStraightLine: true,
    // About 3x walking speed: the nearby card shows ~20 s out, as when
    // walking (70 m is ~55 s on foot). Arrival is a little wider, since a
    // bike is parked at the door, and a cyclist drifts further off a path
    // before it's worth asking for a new route.
    nearbyMeters: 100,
    arriveMeters: 30,
    rerouteMeters: 50,
  ),
  driving(
    profile: 'mapbox/driving',
    fallbackSpeed: 8.0, // m/s, about 30 km/h campus speed
    minSpeed: 3.0,
    maxSpeed: 14.0,
    // One-way roads make long loops normal (measured: 12.9x for 382 m).
    // Only a really absurd drive is rejected, and then walking is better.
    detourFactor: 10,
    detourSlackMeters: 4000,
    allowsStraightLine: false,
    // 200 m is ~25 s at campus speed. Within 60 m (or when the road part of
    // the route is nearly done) the player is told to park and walk; the
    // place itself still counts as reached at the walking 25 m. 80 m off
    // route allows for GPS drift at speed and wide roads before rerouting.
    nearbyMeters: 200,
    arriveMeters: 60,
    rerouteMeters: 80,
  );

  const TravelMode({
    required this.profile,
    required this.fallbackSpeed,
    required this.minSpeed,
    required this.maxSpeed,
    required this.detourFactor,
    required this.detourSlackMeters,
    required this.allowsStraightLine,
    required this.nearbyMeters,
    required this.arriveMeters,
    required this.rerouteMeters,
  });

  /// Mapbox Directions profile.
  final String profile;

  /// Speed used when Mapbox gives no duration (and for a straight line).
  final double fallbackSpeed;

  /// Limits for the speed a route's own duration implies.
  final double minSpeed;
  final double maxSpeed;

  /// A Mapbox route is accepted only if it's shorter than
  /// straight * detourFactor + detourSlackMeters.
  final double detourFactor;
  final double detourSlackMeters;

  /// Whether a straight "direct line" may stand in when Mapbox has no route.
  /// Not for driving: a car can't drive in a straight line.
  final bool allowsStraightLine;

  /// Navigation: the nearby card shows within [nearbyMeters] of the place,
  /// the place is reached within [arriveMeters] (driving: "park and walk"
  /// instead), and a new route is asked for beyond [rerouteMeters] off it.
  final double nearbyMeters;
  final double arriveMeters;
  final double rerouteMeters;

  bool acceptsDetour(double routeMeters, double straightMeters) =>
      routeMeters < straightMeters * detourFactor + detourSlackMeters;
}

/// Older name, kept so existing code still reads the same.
typedef WalkingRoute = TravelRoute;

/// Mapbox's walkway_bias for walking routes. Mapbox gives no alternatives
/// for walking, so the walking options come from asking with each bias (in
/// parallel) and dropping the duplicates.
enum WalkwayBias {
  /// Prefer footpaths and walkways.
  footpaths('1', 'Footpath', 'Laluan pejalan kaki'),

  /// Mapbox's own choice.
  standard('0', null, null),

  /// Prefer the roadside.
  road('-1', 'Along the road', 'Sepanjang jalan raya');

  const WalkwayBias(this.value, this.labelEn, this.labelMs);

  /// The walkway_bias query value.
  final String value;

  /// What a route found only with this bias is called on its card.
  final String? labelEn;
  final String? labelMs;

  /// That name in the app's language.
  String? get label => labelEn == null ? null : tr(labelEn!, labelMs ?? labelEn!);
}

/// The part of a route that follows one admin-drawn campus shortcut
/// (points [startIndex]..[endIndex] of the route), or stairs from Mapbox's
/// own map data ([mapStairs]).
class RouteShortcutPart {
  const RouteShortcutPart({
    required this.shortcutId,
    required this.name,
    required this.typeKey,
    required this.startIndex,
    required this.endIndex,
  });

  final String shortcutId;
  final String name;

  /// 'stairs', 'footpath' or 'covered_walkway'.
  final String typeKey;
  final int startIndex;
  final int endIndex;

  bool get isStairs => typeKey == 'stairs';

  /// [shortcutId] of stairs found in Mapbox's map data (not admin-drawn).
  static const mapStairs = 'map-stairs';
  bool get isMapStairs => shortcutId == mapStairs;
}

/// A route from the player to a place.
class TravelRoute {
  const TravelRoute({
    required this.points,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.isStraightLine,
    this.mode = TravelMode.walking,
    this.via,
    this.shortcutParts = const [],
  });

  /// The same route, described as [via].
  TravelRoute withVia(String? via) => TravelRoute(
        points: points,
        distanceMeters: distanceMeters,
        durationSeconds: durationSeconds,
        isStraightLine: isStraightLine,
        mode: mode,
        via: via,
        shortcutParts: shortcutParts,
      );

  final List<RoutePoint> points;
  final double distanceMeters;
  final double durationSeconds;
  final TravelMode mode;

  /// True when Mapbox had no route (for example a path inside campus it
  /// doesn't know), so the app falls back to a straight line. Never true for
  /// driving.
  final bool isStraightLine;

  /// What the route keeps to, shown on its card ("Footpath", "Along the
  /// road"), or null when there's nothing to say.
  final String? via;

  /// Where the route follows campus shortcuts (walking only), in order.
  final List<RouteShortcutPart> shortcutParts;

  /// Admin-drawn shortcuts or stairs: not a plain Mapbox route.
  bool get usesShortcuts => shortcutParts.isNotEmpty;

  /// Taken through stairs from Mapbox's map data ("Via stairs").
  bool get usesMapStairs => shortcutParts.any((p) => p.isMapStairs);

  /// Uses at least one admin-drawn campus shortcut.
  bool get usesCampusShortcuts => shortcutParts.any((p) => !p.isMapStairs);

  /// Travel speed implied by the route, used to turn the remaining
  /// distance into minutes.
  double get metersPerSecond {
    if (durationSeconds <= 0 || distanceMeters <= 0) return mode.fallbackSpeed;
    return (distanceMeters / durationSeconds).clamp(mode.minSpeed, mode.maxSpeed).toDouble();
  }

  /// Travel time as the app shows it (distance at [metersPerSecond]), so
  /// "Fastest" always matches the times on the cards.
  double get travelSeconds => distanceMeters / metersPerSecond;
}

/// What a route option is best at, shown on its card.
enum RouteTag { fastest, shortest, alternative }

/// The usable routes for one travel mode, fastest first (at most
/// [DirectionsService.maxRoutes]).
class RouteAlternatives {
  const RouteAlternatives({required this.mode, required this.routes, this.requestFailed = false});

  final TravelMode mode;

  /// Fastest first. Walking and cycling always have at least one (the direct
  /// line when Mapbox has none); driving is empty when there's no car route.
  final List<TravelRoute> routes;

  /// Mapbox couldn't be reached or refused the request (offline, timeout,
  /// bad token), as opposed to answering that there is no route.
  final bool requestFailed;

  bool get isEmpty => routes.isEmpty;

  /// The route to use when the player doesn't choose: the fastest.
  TravelRoute? get best => routes.isEmpty ? null : routes.first;

  /// The shortest route, by distance (the first one on a tie).
  int get shortestIndex {
    var best = 0;
    for (var i = 1; i < routes.length; i++) {
      if (routes[i].distanceMeters < routes[best].distanceMeters) best = i;
    }
    return best;
  }

  /// "Fastest" for the first route; "Shortest" for the shortest when it's a
  /// different route (when the fastest is also the shortest it's only
  /// "Fastest"); "Alternative" for the rest.
  RouteTag tagAt(int index) {
    if (index == 0) return RouteTag.fastest;
    if (index == shortestIndex) return RouteTag.shortest;
    return RouteTag.alternative;
  }
}

/// Where the player is along a route.
class RouteProgress {
  const RouteProgress({
    required this.remainingMeters,
    required this.offRouteMeters,
    required this.next,
    required this.remainingPath,
    this.nextIndex = 0,
  });

  /// The first of the route's points still ahead of the player.
  final int nextIndex;

  /// The part of the route still ahead, starting where the player is
  /// (so the trail on the map shrinks as they move).
  final List<RoutePoint> remainingPath;

  /// Distance still to go along the route.
  final double remainingMeters;

  /// How far the player is from the route line.
  final double offRouteMeters;

  /// The next turn/point ahead, used for the banner arrow and the camera.
  final RoutePoint next;
}

/// Directions from the Mapbox Directions API (the same Mapbox account and
/// public token as the map). Walking and cycling fall back to a straight
/// line; driving doesn't.
class DirectionsService {
  static const walkingSpeed = 1.25; // m/s, same as TravelMode.walking

  /// Walking route, never null (falls back to a straight line). Same
  /// behaviour as before travel modes existed.
  Future<TravelRoute> walkingRoute(RoutePoint from, RoutePoint to) async =>
      (await route(from, to, TravelMode.walking))!;

  /// At most this many route options per mode.
  static const maxRoutes = 3;

  /// The best (fastest) route for [mode]. Walking and cycling always return
  /// a route (a straight "direct line" when Mapbox has none). Driving returns
  /// null when there's no usable car route (none found, too long a detour,
  /// offline), so the UI can offer walking instead.
  Future<TravelRoute?> route(RoutePoint from, RoutePoint to, TravelMode mode) async =>
      (await routes(from, to, mode)).best;

  /// Every usable route for [mode] (Mapbox alternatives), fastest first.
  /// Walking asks once per [WalkwayBias], in parallel, since Mapbox gives no
  /// walking alternatives. Each route passes the mode's detour check;
  /// near-duplicates are dropped (the faster one stays). When none is left,
  /// walking and cycling get the direct line and driving gets an empty list.
  /// [requestFailed] means every request failed.
  Future<RouteAlternatives> routes(RoutePoint from, RoutePoint to, TravelMode mode) async {
    final straight = distanceBetween(from, to);
    final biases = mode == TravelMode.walking ? WalkwayBias.values : const <WalkwayBias?>[null];
    final answers = await Future.wait([for (final bias in biases) _request(from, to, mode, straight, bias)]);
    final failed = answers.every((a) => a.failed);
    final found = [for (final a in answers) ...a.routes];

    found.sort((a, b) {
      final byTime = a.route.travelSeconds.compareTo(b.route.travelSeconds);
      return byTime != 0 ? byTime : a.route.distanceMeters.compareTo(b.route.distanceMeters);
    });
    // Duplicates join the faster route's group: a route that only the
    // footpath bias (or only the road bias) found is named after it.
    final kept = <TravelRoute>[];
    final keptBiases = <Set<WalkwayBias?>>[];
    for (final item in found) {
      final same = kept.indexWhere((k) => nearlySameRoute(k, item.route));
      if (same >= 0) {
        keptBiases[same].add(item.bias);
      } else if (kept.length < maxRoutes) {
        kept.add(item.route);
        keptBiases.add({item.bias});
      }
    }
    for (var i = 0; i < kept.length; i++) {
      final named = keptBiases[i].where((b) => b?.label != null).toList();
      if (named.length == 1) kept[i] = kept[i].withVia(named.single!.label);
    }
    if (kept.isEmpty && mode.allowsStraightLine) {
      kept.add(TravelRoute(
        points: [from, to],
        distanceMeters: straight,
        durationSeconds: straight / mode.fallbackSpeed,
        isStraightLine: true,
        mode: mode,
      ));
    }
    return RouteAlternatives(mode: mode, routes: List.unmodifiable(kept), requestFailed: failed);
  }

  /// One walking leg (Mapbox's own choice, no alternatives), for joining
  /// onto a campus shortcut. A leg under [straightLegMeters] is just a
  /// straight line (no request). A short leg ([shortLegMeters]) is also
  /// walked straight when Mapbox has no route, or only a long way round (a
  /// shortcut that ends at a building's door, far from the road Mapbox
  /// knows, shouldn't send the player round by that road). Otherwise null
  /// when Mapbox fails or has no route. [shortMeters] replaces
  /// [shortLegMeters] (map stairs use less: their ends aren't drawn by an
  /// admin who knows the way on).
  Future<TravelRoute?> walkingLeg(RoutePoint from, RoutePoint to, {double shortMeters = shortLegMeters}) async {
    final straight = distanceBetween(from, to);
    TravelRoute line() => TravelRoute(
          points: [from, to],
          distanceMeters: straight,
          durationSeconds: straight / TravelMode.walking.fallbackSpeed,
          isStraightLine: true,
        );
    if (straight < straightLegMeters) return line();
    final answer = await _request(from, to, TravelMode.walking, straight, WalkwayBias.standard);
    final short = straight <= shortMeters;
    if (answer.routes.isNotEmpty) {
      final best = answer.routes.map((r) => r.route).reduce((a, b) => a.travelSeconds <= b.travelSeconds ? a : b);
      return short && best.distanceMeters > straight * 2 + 30 ? line() : best;
    }
    return !answer.failed && short ? line() : null;
  }

  /// Mapbox Directions takes at most 25 coordinates per request (walking,
  /// cycling and driving, December 2026).
  static const maxWaypoints = 25;

  /// The way along [points] in order, as ONE Directions request (one per 25
  /// points): a path for each leg, points[i] → points[i + 1]. A leg Mapbox
  /// has no sensible route for (none, or a detour the mode rejects) is null,
  /// so the caller draws it straight. Null when the request failed
  /// (offline, timeout, refused). Used to draw a planned tour; its times
  /// come from the Matrix API (TravelMatrixService).
  Future<List<List<RoutePoint>?>?> legPaths(List<RoutePoint> points, TravelMode mode) async {
    if (points.length < 2) return const [];
    final legs = <List<RoutePoint>?>[];
    // Chunks share their end point, so every leg is asked for once.
    for (var first = 0; first < points.length - 1; first += maxWaypoints - 1) {
      final chunk = points.sublist(first, math.min(points.length, first + maxWaypoints));
      final part = await _legRequest(chunk, mode);
      if (part == null) return null;
      legs.addAll(part);
    }
    return legs;
  }

  Future<List<List<RoutePoint>?>?> _legRequest(List<RoutePoint> points, TravelMode mode) async {
    try {
      final uri = Uri.https(
        'api.mapbox.com',
        '/directions/v5/${mode.profile}/${points.map((p) => '${p.lng},${p.lat}').join(';')}',
        {
          'geometries': 'geojson',
          'overview': 'false',
          'steps': 'true',
          'access_token': directionsAccessToken,
        },
      );
      final client = createDirectionsClient();
      try {
        final response = await client.send(http.Request('GET', uri)).timeout(const Duration(seconds: 10));
        final body = await response.stream.transform(utf8.decoder).join();
        // 422 is "no route between these points": every leg is drawn straight.
        if (response.statusCode == 422) return List.filled(points.length - 1, null);
        if (response.statusCode != 200) return null;
        final json = jsonDecode(body);
        return json is Map<String, dynamic> ? parseLegPaths(json, points, mode) : null;
      } finally {
        client.close();
      }
    } catch (_) {
      return null;
    }
  }

  /// The legs of a Directions answer with steps (see [legPaths]), or null
  /// when the answer is unusable. Each leg runs door to door: from its
  /// point, along the steps, to the next point.
  static List<List<RoutePoint>?>? parseLegPaths(Map<String, dynamic> json, List<RoutePoint> points, TravelMode mode) {
    final count = points.length - 1;
    final code = json['code'];
    if (code == 'NoRoute' || code == 'NoSegment') return List.filled(count, null);
    if (code != 'Ok') return null;
    final routes = json['routes'];
    if (routes is! List || routes.isEmpty) return List.filled(count, null);
    final legs = (routes.first as Map<String, dynamic>)['legs'];
    if (legs is! List || legs.length != count) return null;
    return [
      for (var i = 0; i < count; i++) _leg(legs[i], points[i], points[i + 1], mode),
    ];
  }

  static List<RoutePoint>? _leg(Object? leg, RoutePoint from, RoutePoint to, TravelMode mode) {
    if (leg is! Map<String, dynamic>) return null;
    final meters = (leg['distance'] as num?)?.toDouble();
    if (meters != null && !mode.acceptsDetour(meters, distanceBetween(from, to))) return null;
    final path = <RoutePoint>[from];
    for (final step in leg['steps'] as List<dynamic>? ?? const []) {
      final coords = ((step as Map<String, dynamic>)['geometry'] as Map<String, dynamic>?)?['coordinates'] as List<dynamic>?;
      for (final c in coords ?? const []) {
        final point = RoutePoint(((c as List)[1] as num).toDouble(), (c[0] as num).toDouble());
        final last = path.last;
        // Each step starts where the one before ended.
        if (point.lat != last.lat || point.lng != last.lng) path.add(point);
      }
    }
    path.add(to);
    return path.length > 2 ? path : null;
  }

  static const straightLegMeters = 25.0;
  // 150 m: a shortcut drawn up to a big building often stops at its edge,
  // about 100 m from the place's pin in its middle; with 80 m, Mapbox sent
  // that last bit round by the road (400+ m) and the shortcut was dropped.
  static const shortLegMeters = 150.0;

  /// One Mapbox Directions request ([bias] for walking only).
  Future<_Answer> _request(RoutePoint from, RoutePoint to, TravelMode mode, double straight, WalkwayBias? bias) async {
    final found = <({TravelRoute route, WalkwayBias? bias})>[];
    var failed = false;
    try {
      final uri = Uri.https(
        'api.mapbox.com',
        '/directions/v5/${mode.profile}/${from.lng},${from.lat};${to.lng},${to.lat}',
        {
          'alternatives': 'true',
          'geometries': 'geojson',
          'overview': 'full',
          'walkway_bias': ?bias?.value,
          'access_token': directionsAccessToken,
        },
      );
      // 8-second connection timeout on Android/iOS (set in the client), and
      // 10 seconds for the response to start arriving.
      final client = createDirectionsClient();
      try {
        final response = await client.send(http.Request('GET', uri)).timeout(const Duration(seconds: 10));
        if (response.statusCode == 200) {
          final body = await response.stream.transform(utf8.decoder).join();
          final json = jsonDecode(body) as Map<String, dynamic>;
          for (final item in json['routes'] as List<dynamic>? ?? const []) {
            final route = _parseRoute(item as Map<String, dynamic>, from, to, straight, mode);
            if (route != null) found.add((route: route, bias: bias));
          }
        } else {
          // 422 is Mapbox's "no route between these points": an answer, not
          // a failure. Anything else (401, 429, 5xx) is a failed request.
          failed = response.statusCode != 422;
          await response.stream.drain<void>();
        }
      } finally {
        // Same as before: closes the connection immediately.
        client.close();
      }
    } catch (_) {
      // Offline, timed out or an unreadable answer.
      failed = true;
    }
    return _Answer(found, failed);
  }

  /// A Mapbox route, or null when it's unusable or fails the mode's detour
  /// check (on the road distance, as always).
  static TravelRoute? _parseRoute(
    Map<String, dynamic> route,
    RoutePoint from,
    RoutePoint to,
    double straight,
    TravelMode mode,
  ) {
    final geometry = route['geometry'] as Map<String, dynamic>?;
    final coords = geometry?['coordinates'] as List<dynamic>?;
    if (coords == null) return null;
    final points = <RoutePoint>[
      from,
      for (final c in coords) RoutePoint((c[1] as num).toDouble(), (c[0] as num).toDouble()),
      to,
    ];
    // Door to door: Mapbox's distance is along the road only, but the route
    // also runs from the player to the road and from the road to the place
    // (the first and last stretch above). Counting them here keeps the cards
    // and labels in step with navigation's "distance left", which measures
    // the whole line. The time stays Mapbox's.
    final roadMeters = (route['distance'] as num?)?.toDouble();
    final duration = (route['duration'] as num?)?.toDouble();
    if (roadMeters != null && !mode.acceptsDetour(roadMeters, straight)) return null;
    final connectors = coords.isEmpty
        ? 0.0
        : distanceBetween(points.first, points[1]) + distanceBetween(points[points.length - 2], points.last);
    return TravelRoute(
      points: points,
      distanceMeters: roadMeters == null ? straight : roadMeters + connectors,
      durationSeconds: duration ?? straight / mode.fallbackSpeed,
      isStraightLine: false,
      mode: mode,
    );
  }

  /// Two routes are near-duplicates when their lengths are within 5% (at
  /// least 25 m) and nearly all of each runs within 20 m of the other.
  static bool nearlySameRoute(TravelRoute a, TravelRoute b) {
    final longer = math.max(a.distanceMeters, b.distanceMeters);
    if ((a.distanceMeters - b.distanceMeters).abs() > math.max(25.0, longer * 0.05)) return false;
    return _shareNear(a.points, b.points) >= 0.9 && _shareNear(b.points, a.points) >= 0.9;
  }

  /// The share of points along [path] (sampled about every 10 m, at most 60
  /// samples) that lie within 20 m of [other].
  static double _shareNear(List<RoutePoint> path, List<RoutePoint> other) {
    if (path.length < 2 || other.length < 2) return 0;
    var length = 0.0;
    for (var i = 0; i < path.length - 1; i++) {
      length += distanceBetween(path[i], path[i + 1]);
    }
    final step = math.max(10.0, length / 60);
    var near = 0;
    var total = 0;
    var walked = 0.0; // along the path, up to the current segment
    var nextSample = 0.0;
    for (var i = 0; i < path.length - 1; i++) {
      final a = path[i];
      final b = path[i + 1];
      final segment = distanceBetween(a, b);
      while (nextSample <= walked + segment) {
        final t = segment == 0 ? 0.0 : (nextSample - walked) / segment;
        final p = RoutePoint(a.lat + (b.lat - a.lat) * t, a.lng + (b.lng - a.lng) * t);
        total++;
        if (_distanceToPath(p, other) <= 20) near++;
        nextSample += step;
      }
      walked += segment;
    }
    return total == 0 ? 0 : near / total;
  }

  /// Shortest distance from [p] to the polyline [path], in metres.
  static double _distanceToPath(RoutePoint p, List<RoutePoint> path) {
    final k = math.cos(p.lat * math.pi / 180) * _metersPerDegree;
    var best = double.infinity;
    for (var i = 0; i < path.length - 1; i++) {
      final ax = (path[i].lng - p.lng) * k;
      final ay = (path[i].lat - p.lat) * _metersPerDegree;
      final vx = (path[i + 1].lng - p.lng) * k - ax;
      final vy = (path[i + 1].lat - p.lat) * _metersPerDegree - ay;
      final len2 = vx * vx + vy * vy;
      final t = len2 == 0 ? 0.0 : (-(ax * vx + ay * vy) / len2).clamp(0.0, 1.0).toDouble();
      final d = math.sqrt(math.pow(ax + t * vx, 2) + math.pow(ay + t * vy, 2));
      if (d < best) best = d;
    }
    return best;
  }

  // ------------------------------------------------------------- geometry

  static const _metersPerDegree = 111320.0;

  /// Distance in metres (accurate enough at campus scale).
  static double distanceBetween(RoutePoint a, RoutePoint b) {
    final k = math.cos(a.lat * math.pi / 180) * _metersPerDegree;
    final dx = (b.lng - a.lng) * k;
    final dy = (b.lat - a.lat) * _metersPerDegree;
    return math.sqrt(dx * dx + dy * dy);
  }

  /// Compass bearing from [a] to [b], 0..360 (0 = north).
  static double bearingBetween(RoutePoint a, RoutePoint b) {
    final k = math.cos(a.lat * math.pi / 180);
    final dx = (b.lng - a.lng) * k;
    final dy = b.lat - a.lat;
    final degrees = math.atan2(dx, dy) * 180 / math.pi;
    return (degrees + 360) % 360;
  }

  /// Snaps the player onto the route and measures what's left.
  static RouteProgress progress(TravelRoute route, RoutePoint player) {
    final pts = route.points;
    final k = math.cos(player.lat * math.pi / 180) * _metersPerDegree;
    double x(RoutePoint p) => (p.lng - player.lng) * k;
    double y(RoutePoint p) => (p.lat - player.lat) * _metersPerDegree;

    var bestSegment = 0;
    var bestT = 0.0;
    var bestDistance = double.infinity;
    for (var i = 0; i < pts.length - 1; i++) {
      final ax = x(pts[i]);
      final ay = y(pts[i]);
      final bx = x(pts[i + 1]);
      final by = y(pts[i + 1]);
      final vx = bx - ax;
      final vy = by - ay;
      final len2 = vx * vx + vy * vy;
      final t = len2 == 0 ? 0.0 : (-(ax * vx + ay * vy) / len2).clamp(0.0, 1.0).toDouble();
      final px = ax + t * vx;
      final py = ay + t * vy;
      final d = math.sqrt(px * px + py * py);
      if (d < bestDistance) {
        bestDistance = d;
        bestSegment = i;
        bestT = t;
      }
    }

    if (pts.length < 2) {
      return RouteProgress(
        remainingMeters: 0,
        offRouteMeters: 0,
        next: pts.isEmpty ? player : pts.first,
        remainingPath: pts,
        nextIndex: pts.length,
      );
    }

    var remaining = (1 - bestT) * distanceBetween(pts[bestSegment], pts[bestSegment + 1]);
    for (var i = bestSegment + 1; i < pts.length - 1; i++) {
      remaining += distanceBetween(pts[i], pts[i + 1]);
    }

    // The next point at least 8 m ahead, so the arrow doesn't flick around
    // when the player stands right on a corner.
    var next = pts[bestSegment + 1];
    for (var i = bestSegment + 1; i < pts.length; i++) {
      next = pts[i];
      if (distanceBetween(player, pts[i]) > 8) break;
    }

    final a = pts[bestSegment];
    final b = pts[bestSegment + 1];
    final snapped = RoutePoint(a.lat + (b.lat - a.lat) * bestT, a.lng + (b.lng - a.lng) * bestT);

    return RouteProgress(
      remainingMeters: remaining + bestDistance,
      offRouteMeters: bestDistance,
      next: next,
      remainingPath: [snapped, ...pts.sublist(bestSegment + 1)],
      nextIndex: bestSegment + 1,
    );
  }
}

/// What one Directions request gave.
class _Answer {
  const _Answer(this.routes, this.failed);
  final List<({TravelRoute route, WalkwayBias? bias})> routes;
  final bool failed;
}

/// "350 m" or "1.2 km".
String formatDistance(double meters) {
  if (meters < 10) return '${meters.round()} m';
  if (meters < 1000) return '${(meters / 10).round() * 10} m';
  return '${(meters / 1000).toStringAsFixed(1)} km';
}

/// "5 min" (at least 1 min), for any travel mode: pass the route's speed.
String formatTravelTime(double meters, double metersPerSecond) {
  final minutes = (meters / metersPerSecond / 60).ceil();
  return '${math.max(1, minutes)} min';
}

/// Older name for [formatTravelTime], still used by the map screens.
String formatWalkTime(double meters, double metersPerSecond) => formatTravelTime(meters, metersPerSecond);
