import 'directions_service.dart';

/// The walking, cycling and driving routes to one destination, requested in
/// parallel for the route preview and kept while they still fit (same
/// place, the player hasn't moved far, not too old).
class RouteOptions {
  RouteOptions.load(DirectionsService directions, this.destinationId, this.from, this.to) : created = DateTime.now() {
    for (final mode in TravelMode.values) {
      _futures[mode] = directions.route(from, to, mode).catchError((_) => null).then((route) {
        _results[mode] = route;
        return route;
      });
    }
  }

  /// Reused when the player moved less than this since the routes were made.
  static const reuseWithinMeters = 30.0;
  static const reuseFor = Duration(minutes: 3);

  final String destinationId;
  final RoutePoint from;
  final RoutePoint to;
  final DateTime created;
  final Map<TravelMode, Future<TravelRoute?>> _futures = {};
  final Map<TravelMode, TravelRoute?> _results = {};

  /// The route for [mode] once it has loaded (null while loading, and for
  /// driving also when there's no car route: check [isLoaded]).
  TravelRoute? routeFor(TravelMode mode) => _results[mode];
  bool isLoaded(TravelMode mode) => _results.containsKey(mode);
  Future<TravelRoute?> whenLoaded(TravelMode mode) => _futures[mode]!;

  bool fits(String id, RoutePoint here) =>
      id == destinationId &&
      DateTime.now().difference(created) < reuseFor &&
      DirectionsService.distanceBetween(from, here) < reuseWithinMeters;
}
