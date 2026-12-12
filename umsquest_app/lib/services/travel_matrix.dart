import 'dart:async';
import 'dart:convert';

import 'directions_service.dart';

import '../platform/directions_client_io.dart'
    if (dart.library.js_interop) '../platform/directions_client_web.dart';

/// Travel times and distances between every pair of points, for planning a
/// tour. Row i, column j is the trip from point i to point j.
class TravelMatrix {
  TravelMatrix({required this.seconds, required this.meters, required this.estimated, this.requestFailed = false});

  final List<List<double>> seconds;
  final List<List<double>> meters;

  /// True where the value is the straight-line estimate, not a real route.
  final List<List<bool>> estimated;

  /// Mapbox couldn't be reached or refused the request (offline, timeout,
  /// bad token), so everything is estimated.
  final bool requestFailed;

  int get length => seconds.length;

  /// Straight-line estimates for every pair: the distance × [detour] at the
  /// mode's own speed. Used offline, and for points beyond Mapbox's limit.
  static TravelMatrix estimate(List<RoutePoint> points, TravelMode mode, {bool requestFailed = false}) {
    final n = points.length;
    final meters = List.generate(n, (i) => List.generate(n, (j) => i == j ? 0.0 : estimateMeters(points[i], points[j])));
    return TravelMatrix(
      seconds: [for (final row in meters) [for (final m in row) m / mode.fallbackSpeed]],
      meters: meters,
      estimated: List.generate(n, (i) => List.generate(n, (j) => i != j)),
      requestFailed: requestFailed,
    );
  }

  /// Paths aren't straight: the straight line × 1.3 is the estimated distance.
  static const detour = 1.3;

  static double estimateMeters(RoutePoint a, RoutePoint b) => DirectionsService.distanceBetween(a, b) * detour;
}

/// Gets a [TravelMatrix] with ONE Mapbox Matrix API request
/// (https://docs.mapbox.com/api/navigation/matrix/).
class TravelMatrixService {
  /// Mapbox's limit for mapbox/walking and mapbox/cycling (December 2026):
  /// 25 coordinates per request (625 pairs). Points after the first 25 get
  /// straight-line estimates, so callers put the important points first.
  static const maxCoordinates = 25;

  /// [points] in order of importance. Walking and cycling only (tours don't
  /// drive). Never throws: anything that goes wrong gives estimates.
  Future<TravelMatrix> fetch(List<RoutePoint> points, TravelMode mode) async {
    final fallback = TravelMatrix.estimate(points, mode, requestFailed: true);
    if (points.length < 2) return TravelMatrix.estimate(points, mode);
    final asked = points.take(maxCoordinates).toList();
    try {
      final coordinates = asked.map((p) => '${p.lng},${p.lat}').join(';');
      final uri = Uri.https('api.mapbox.com', '/directions-matrix/v1/${mode.profile}/$coordinates', {
        'annotations': 'duration,distance',
        'access_token': directionsAccessToken,
      });
      final client = createDirectionsClient();
      try {
        final response = await client.get(uri).timeout(const Duration(seconds: 10));
        if (response.statusCode != 200) return fallback;
        final json = jsonDecode(response.body);
        if (json is! Map<String, dynamic>) return fallback;
        return applyResponse(json, points, mode) ?? fallback;
      } finally {
        client.close();
      }
    } catch (_) {
      return fallback;
    }
  }

  /// The matrix for [points] from a Matrix API answer about the first
  /// [maxCoordinates] of them, or null when the answer is unusable. A pair
  /// with no route (null), or one that fails the mode's detour check (Mapbox
  /// went the long way round a campus path it doesn't know), keeps the
  /// estimate, as navigation does.
  static TravelMatrix? applyResponse(Map<String, dynamic> json, List<RoutePoint> points, TravelMode mode) {
    final code = json['code'];
    if (code != 'Ok' && code != null) return null;
    final durations = json['durations'];
    final distances = json['distances'];
    if (durations is! List || distances is! List) return null;
    final asked = points.length < maxCoordinates ? points.length : maxCoordinates;
    if (durations.length != asked || distances.length != asked) return null;

    final out = TravelMatrix.estimate(points, mode);
    for (var i = 0; i < asked; i++) {
      final dRow = durations[i];
      final mRow = distances[i];
      if (dRow is! List || mRow is! List || dRow.length != asked || mRow.length != asked) return null;
      for (var j = 0; j < asked; j++) {
        if (i == j) continue;
        final meters = (mRow[j] as num?)?.toDouble();
        final duration = (dRow[j] as num?)?.toDouble();
        if (meters == null) continue;
        final straight = DirectionsService.distanceBetween(points[i], points[j]);
        if (!mode.acceptsDetour(meters, straight)) continue;
        out.meters[i][j] = meters;
        out.seconds[i][j] = _seconds(meters, duration, mode);
        out.estimated[i][j] = false;
      }
    }
    return out;
  }

  /// Seconds the way navigation shows them: the distance at the route's own
  /// speed, kept within the mode's limits (see TravelRoute.travelSeconds).
  static double _seconds(double meters, double? duration, TravelMode mode) {
    if (meters <= 0) return 0;
    if (duration == null || duration <= 0) return meters / mode.fallbackSpeed;
    final speed = (meters / duration).clamp(mode.minSpeed, mode.maxSpeed).toDouble();
    return meters / speed;
  }
}

/// Fetches a matrix; replaced in tests.
typedef MatrixFetcher = Future<TravelMatrix> Function(List<RoutePoint> points, TravelMode mode);
