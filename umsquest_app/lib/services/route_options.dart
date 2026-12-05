import 'directions_service.dart';
import 'shortcut_routes.dart';

/// The walking, cycling and driving route options to one destination,
/// requested in parallel for the route preview and kept while they still
/// fit (same place, the player hasn't moved far, not too old), so switching
/// modes or routes never asks Mapbox again. Walking includes the routes over
/// campus shortcuts (see ShortcutRouter), so those are kept too.
class RouteOptions {
  RouteOptions.load(DirectionsService directions, this.destinationId, this.from, this.to) : created = DateTime.now() {
    final shortcuts = ShortcutRouter(directions);
    for (final mode in TravelMode.values) {
      _futures[mode] = (mode == TravelMode.walking
              ? shortcuts.walkingRoutes(from, to)
              : directions.routes(from, to, mode))
          // routes() handles its own errors; this is only a safety net.
          .catchError((_) => RouteAlternatives(mode: mode, routes: const [], requestFailed: true))
          .then((alternatives) {
        _results[mode] = alternatives;
        return alternatives;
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
  final Map<TravelMode, Future<RouteAlternatives>> _futures = {};
  final Map<TravelMode, RouteAlternatives> _results = {};

  /// Every option for [mode] once loaded, fastest first (null while loading).
  RouteAlternatives? alternativesFor(TravelMode mode) => _results[mode];

  /// The best (fastest) route for [mode] once it has loaded (null while
  /// loading, and for driving also when there's no car route: check
  /// [isLoaded]).
  TravelRoute? routeFor(TravelMode mode) => _results[mode]?.best;
  bool isLoaded(TravelMode mode) => _results.containsKey(mode);
  Future<RouteAlternatives> whenLoaded(TravelMode mode) => _futures[mode]!;

  bool fits(String id, RoutePoint here) =>
      id == destinationId &&
      DateTime.now().difference(created) < reuseFor &&
      DirectionsService.distanceBetween(from, here) < reuseWithinMeters;
}
