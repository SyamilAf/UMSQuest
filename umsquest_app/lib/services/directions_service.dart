import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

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

/// A route from the player to a place.
class TravelRoute {
  const TravelRoute({
    required this.points,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.isStraightLine,
    this.mode = TravelMode.walking,
  });

  final List<RoutePoint> points;
  final double distanceMeters;
  final double durationSeconds;
  final TravelMode mode;

  /// True when Mapbox had no route (for example a path inside campus it
  /// doesn't know), so the app falls back to a straight line. Never true for
  /// driving.
  final bool isStraightLine;

  /// Travel speed implied by the route, used to turn the remaining
  /// distance into minutes.
  double get metersPerSecond {
    if (durationSeconds <= 0 || distanceMeters <= 0) return mode.fallbackSpeed;
    return (distanceMeters / durationSeconds).clamp(mode.minSpeed, mode.maxSpeed).toDouble();
  }
}

/// Where the player is along a route.
class RouteProgress {
  const RouteProgress({
    required this.remainingMeters,
    required this.offRouteMeters,
    required this.next,
    required this.remainingPath,
  });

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

  /// A route for [mode]. Walking and cycling always return a route (a
  /// straight "direct line" when Mapbox has none). Driving returns null when
  /// there's no usable car route (none found, too long a detour, offline),
  /// so the UI can offer walking instead.
  Future<TravelRoute?> route(RoutePoint from, RoutePoint to, TravelMode mode) async {
    final straight = distanceBetween(from, to);
    try {
      final uri = Uri.https(
        'api.mapbox.com',
        '/directions/v5/${mode.profile}/${from.lng},${from.lat};${to.lng},${to.lat}',
        {
          'geometries': 'geojson',
          'overview': 'full',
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
          final routes = json['routes'] as List<dynamic>? ?? const [];
          if (routes.isNotEmpty) {
            final route = routes.first as Map<String, dynamic>;
            final coords = (route['geometry'] as Map<String, dynamic>)['coordinates'] as List<dynamic>;
            final points = <RoutePoint>[
              from,
              for (final c in coords) RoutePoint((c[1] as num).toDouble(), (c[0] as num).toDouble()),
              to,
            ];
            final distance = (route['distance'] as num?)?.toDouble() ?? straight;
            final duration = (route['duration'] as num?)?.toDouble() ?? straight / mode.fallbackSpeed;
            if (points.length >= 2 && mode.acceptsDetour(distance, straight)) {
              return TravelRoute(
                points: points,
                distanceMeters: distance,
                durationSeconds: duration,
                isStraightLine: false,
                mode: mode,
              );
            }
          }
        } else {
          await response.stream.drain<void>();
        }
      } finally {
        // Same as before: closes the connection immediately.
        client.close();
      }
    } catch (_) {
      // Offline or the API refused: fall through.
    }
    if (!mode.allowsStraightLine) return null;
    return TravelRoute(
      points: [from, to],
      distanceMeters: straight,
      durationSeconds: straight / mode.fallbackSpeed,
      isStraightLine: true,
      mode: mode,
    );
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
    );
  }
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
