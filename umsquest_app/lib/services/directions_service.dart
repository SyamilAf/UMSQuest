import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import '../config/mapbox_config.dart';
import '../platform/directions_client_io.dart'
    if (dart.library.js_interop) '../platform/directions_client_web.dart';

/// A point on a walking route.
class RoutePoint {
  const RoutePoint(this.lat, this.lng);
  final double lat;
  final double lng;
}

/// A walking route from the player to a place.
class WalkingRoute {
  const WalkingRoute({
    required this.points,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.isStraightLine,
  });

  final List<RoutePoint> points;
  final double distanceMeters;
  final double durationSeconds;

  /// True when Mapbox had no walking route (for example a path inside campus
  /// it doesn't know), so the app falls back to a straight line.
  final bool isStraightLine;

  /// Walking speed implied by the route, used to turn the remaining
  /// distance into minutes.
  double get metersPerSecond {
    if (durationSeconds <= 0 || distanceMeters <= 0) return DirectionsService.walkingSpeed;
    return (distanceMeters / durationSeconds).clamp(0.8, 2.0).toDouble();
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
  /// (so the trail on the map shrinks as they walk).
  final List<RoutePoint> remainingPath;

  /// Walking distance still to go along the route.
  final double remainingMeters;

  /// How far the player is from the route line.
  final double offRouteMeters;

  /// The next turn/point ahead, used for the banner arrow and the camera.
  final RoutePoint next;
}

/// Walking directions from the Mapbox Directions API (the same Mapbox
/// account and public token as the map), with a straight-line fallback.
class DirectionsService {
  static const walkingSpeed = 1.25; // m/s, a relaxed campus walk

  Future<WalkingRoute> walkingRoute(RoutePoint from, RoutePoint to) async {
    final straight = distanceBetween(from, to);
    try {
      final uri = Uri.https(
        'api.mapbox.com',
        '/directions/v5/mapbox/walking/${from.lng},${from.lat};${to.lng},${to.lat}',
        {
          'geometries': 'geojson',
          'overview': 'full',
          'access_token': MapboxConfig.accessToken,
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
            final duration = (route['duration'] as num?)?.toDouble() ?? straight / walkingSpeed;
            // A route many times longer than the straight line usually means
            // Mapbox detoured around a campus path it doesn't know.
            if (points.length >= 2 && distance < straight * 4 + 300) {
              return WalkingRoute(
                points: points,
                distanceMeters: distance,
                durationSeconds: duration,
                isStraightLine: false,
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
      // Offline or the API refused: fall through to a straight line.
    }
    return WalkingRoute(
      points: [from, to],
      distanceMeters: straight,
      durationSeconds: straight / walkingSpeed,
      isStraightLine: true,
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
  static RouteProgress progress(WalkingRoute route, RoutePoint player) {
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

/// "5 min" (at least 1 min).
String formatWalkTime(double meters, double metersPerSecond) {
  final minutes = (meters / metersPerSecond / 60).ceil();
  return '${math.max(1, minutes)} min';
}
