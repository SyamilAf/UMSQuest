import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../platform/directions_client_io.dart'
    if (dart.library.js_interop) '../platform/directions_client_web.dart';
import 'campus_paths_service.dart';
import 'directions_service.dart';
import 'vector_tile_paths.dart';
import '../models/localized_text.dart';

/// Stairs in Mapbox's own map data, and walking routes through them.
///
/// Mapbox knows most campus stairs, but its walking routes go round them:
/// steps weigh heavily in its routing (even where its own time estimate says
/// they're quicker), and some campus stairs aren't linked to the paths at
/// their top or bottom in the map data, so it can't use them at all. So for
/// walking the app also tries the stairs near the trip itself, like an
/// admin-drawn stairs shortcut: walk to one end, up or down the stairs as
/// the map draws them, and on from the other end. The best is offered as
/// "Via stairs" next to the usual ways, and the player chooses.
class MapStairs {
  MapStairs({DirectionsService? directions}) : _directions = directions ?? DirectionsService();

  final DirectionsService _directions;

  /// Mapbox Streets tiles already read, kept for the session (the map
  /// data doesn't change while the app runs). Zoom 16 is the most detailed
  /// (a tile is about 600 m across), so a trip needs one to four of them.
  static final _tiles = <String, Future<List<MapStairsSpot>>>{};
  static const _zoom = 16;

  /// Only stairs this close to the straight line between start and
  /// destination are looked at.
  static const _corridorMeters = 110.0;

  /// Stairs are tried only when going through them adds less than this to
  /// the straight line (meters, or that share of the straight line if more).
  static const _maxDetourMeters = 120.0;
  static const _maxDetourShare = 0.35;

  /// A gap the route may cross in a straight line between stairs and the
  /// rest of the map (a landing or path the map doesn't link up). Longer
  /// gaps aren't guessed: Mapbox's way is used, or the stairs are skipped.
  static const gapMeters = 40.0;

  /// Stairs shorter than this are a few steps at a door or landing, not a
  /// way up or down worth a route of its own.
  static const minStairsMeters = 10.0;

  /// Stairs count only when walking them brings the player at least this
  /// share of their length nearer the destination (not stairs that lead
  /// away, which the route would only climb to come back).
  static const minProgress = 0.5;

  /// Routes requested per destination.
  static const maxTries = 3;

  /// Trips shorter or longer than these aren't worth it.
  static const _minStraight = 60.0;
  static const _maxStraight = 3000.0;

  /// The best routes through nearby stairs, each through different stairs,
  /// shortest first (none when there are no stairs near the trip).
  Future<List<TravelRoute>> routes(RoutePoint from, RoutePoint to) async {
    final straight = DirectionsService.distanceBetween(from, to);
    if (straight < _minStraight || straight > _maxStraight) return const [];
    final stairs = await near(from, to);
    final limit = math.max(_maxDetourMeters, straight * _maxDetourShare);
    final tries = [
      for (final s in stairs)
        (spot: s, detour: DirectionsService.distanceBetween(from, s.at) + DirectionsService.distanceBetween(s.at, to) - straight),
    ].where((t) => t.detour < limit).toList()
      ..sort((a, b) => a.detour.compareTo(b.detour));
    final found = await Future.wait([
      for (final t in tries.take(maxTries)) _through(from, t.spot, to),
    ]);
    final routes = [for (final r in found) ?r]..sort((a, b) => a.distanceMeters.compareTo(b.distanceMeters));
    final kept = <TravelRoute>[];
    for (final r in routes) {
      if (!kept.any((k) => DirectionsService.nearlySameRoute(k, r))) kept.add(r);
    }
    return kept;
  }

  /// To the nearer end of [stairs], along them, and on to [to]: one route,
  /// or null when there's no way to an end, or the route would only walk
  /// onto the stairs and back (it reaches an end from the stairs' own side).
  Future<TravelRoute?> _through(RoutePoint from, MapStairsSpot stairs, RoutePoint to) async {
    final line = stairs.points;
    double cost(List<RoutePoint> l) => DirectionsService.distanceBetween(from, l.first) + DirectionsService.distanceBetween(l.last, to);
    final steps = cost(line) <= cost(line.reversed.toList()) ? line : line.reversed.toList();
    var meters = 0.0;
    for (var i = 1; i < steps.length; i++) {
      meters += DirectionsService.distanceBetween(steps[i - 1], steps[i]);
    }
    if (meters < minStairsMeters) return null;
    final progress = DirectionsService.distanceBetween(steps.first, to) - DirectionsService.distanceBetween(steps.last, to);
    if (progress < meters * minProgress) return null;
    final legs = await Future.wait([
      _directions.walkingLeg(from, steps.first, shortMeters: gapMeters),
      _directions.walkingLeg(steps.last, to, shortMeters: gapMeters),
    ]);
    final toStairs = legs[0], fromStairs = legs[1];
    if (toStairs == null || fromStairs == null) return null;
    // Legs end and start exactly on the stairs' ends: each point once.
    final points = <RoutePoint>[...toStairs.points, ...steps.skip(1), ...fromStairs.points.skip(1)];
    final start = toStairs.points.length - 1;
    final end = start + steps.length - 1;
    if (doublesBack(points, start) || doublesBack(points, end)) return null;
    return TravelRoute(
      points: List.unmodifiable(points),
      distanceMeters: toStairs.distanceMeters + meters + fromStairs.distanceMeters,
      durationSeconds: toStairs.durationSeconds + meters / ShortcutType.stairs.metersPerSecond + fromStairs.durationSeconds,
      isStraightLine: false,
      via: tr('Via stairs', 'Melalui tangga'),
      shortcutParts: [
        RouteShortcutPart(
          shortcutId: RouteShortcutPart.mapStairs,
          name: tr('Stairs', 'Tangga'),
          typeKey: 'stairs',
          startIndex: start,
          endIndex: end,
        ),
      ],
    );
  }

  /// Stairs near the straight line from [from] to [to].
  Future<List<MapStairsSpot>> near(RoutePoint from, RoutePoint to) async {
    // The tiles under the corridor's box.
    const m = 111320.0;
    final padLat = _corridorMeters / m, padLng = _corridorMeters / (m * math.cos(from.lat * math.pi / 180));
    final (x0, y0) = VectorTilePaths.tileOf(RoutePoint(math.max(from.lat, to.lat) + padLat, math.min(from.lng, to.lng) - padLng), _zoom);
    final (x1, y1) = VectorTilePaths.tileOf(RoutePoint(math.min(from.lat, to.lat) - padLat, math.max(from.lng, to.lng) + padLng), _zoom);
    if ((x1 - x0 + 1) * (y1 - y0 + 1) > 9) return const [];
    final lists = await Future.wait([
      for (var x = x0; x <= x1; x++)
        for (var y = y0; y <= y1; y++) _tiles.putIfAbsent('$x/$y', () => _read(x, y)),
    ]);
    // The same stairs can be cut at a tile edge: one spot each.
    final all = <MapStairsSpot>[];
    for (final s in lists.expand((l) => l)) {
      if (_distanceToSegment(s.at, from, to) > _corridorMeters) continue;
      if (all.any((a) => (s.id != null && a.id == s.id) || DirectionsService.distanceBetween(a.at, s.at) < 20)) continue;
      all.add(s);
    }
    return all;
  }

  /// One Mapbox Streets tile: the middle of each set of stairs in it.
  Future<List<MapStairsSpot>> _read(int x, int y) async {
    final client = createDirectionsClient();
    try {
      final uri = Uri.https('api.mapbox.com', '/v4/mapbox.mapbox-streets-v8/$_zoom/$x/$y.vector.pbf', {
        'access_token': directionsAccessToken,
      });
      final response = await client.send(http.Request('GET', uri)).timeout(const Duration(seconds: 10));
      final bytes = await response.stream.toBytes();
      if (response.statusCode != 200) throw StateError('tile ${response.statusCode}');
      return [
        for (final path in VectorTilePaths.decode(bytes, _zoom, x, y))
          if (path.isSteps) MapStairsSpot(path.id?.toString(), _middle(path.points), path.points),
      ];
    } catch (error) {
      // Try this tile again next time.
      debugPrint('Map stairs lookup failed: $error');
      unawaited(Future<void>(() => _tiles.remove('$x/$y')));
      return const [];
    } finally {
      client.close();
    }
  }

  /// The point halfway along [line].
  static RoutePoint _middle(List<RoutePoint> line) {
    var total = 0.0;
    for (var i = 1; i < line.length; i++) {
      total += DirectionsService.distanceBetween(line[i - 1], line[i]);
    }
    var left = total / 2;
    for (var i = 1; i < line.length; i++) {
      final step = DirectionsService.distanceBetween(line[i - 1], line[i]);
      if (step >= left && step > 0) {
        final t = left / step;
        return RoutePoint(line[i - 1].lat + (line[i].lat - line[i - 1].lat) * t, line[i - 1].lng + (line[i].lng - line[i - 1].lng) * t);
      }
      left -= step;
    }
    return line.first;
  }

  static int closestIndex(List<RoutePoint> points, RoutePoint at) {
    var k = 0;
    for (var i = 1; i < points.length; i++) {
      if (DirectionsService.distanceBetween(points[i], at) < DirectionsService.distanceBetween(points[k], at)) k = i;
    }
    return k;
  }

  /// True when the route walks to point [k] and back the same way (a dead
  /// end, not a way through): the points 25 m before and after it meet.
  static bool doublesBack(List<RoutePoint> points, int k) {
    RoutePoint along(int dir) {
      var i = k;
      var left = 25.0;
      while (i + dir >= 0 && i + dir < points.length) {
        final step = DirectionsService.distanceBetween(points[i], points[i + dir]);
        if (step >= left) return points[i + dir];
        left -= step;
        i += dir;
      }
      return points[i];
    }

    return DirectionsService.distanceBetween(along(-1), along(1)) < 8;
  }

  /// Meters from [p] to the segment [a]-[b] (flat, fine at campus scale).
  static double _distanceToSegment(RoutePoint p, RoutePoint a, RoutePoint b) {
    const m = 111320.0;
    final k = math.cos(a.lat * math.pi / 180);
    final bx = (b.lng - a.lng) * m * k, by = (b.lat - a.lat) * m;
    final px = (p.lng - a.lng) * m * k, py = (p.lat - a.lat) * m;
    final len = bx * bx + by * by;
    final t = len == 0 ? 0.0 : ((px * bx + py * by) / len).clamp(0.0, 1.0);
    final dx = px - bx * t, dy = py - by * t;
    return math.sqrt(dx * dx + dy * dy);
  }
}

/// One set of stairs in Mapbox's map data.
class MapStairsSpot {
  const MapStairsSpot(this.id, this.at, this.points);

  final String? id;

  /// The middle of the stairs.
  final RoutePoint at;

  /// The stairs as the map draws them, end to end.
  final List<RoutePoint> points;
}
