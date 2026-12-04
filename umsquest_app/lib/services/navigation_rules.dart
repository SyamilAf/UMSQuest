import 'directions_service.dart';

/// What navigation should do at the player's current position. The same
/// rules on the phone map and the web maps.
class NavigationCheck {
  const NavigationCheck({
    required this.nearby,
    required this.arrived,
    required this.parkAndWalk,
    required this.offRoute,
  });

  /// Close enough for the nearby card.
  final bool nearby;

  /// The place is reached: the discovery celebration.
  final bool arrived;

  /// Driving only: close, so park and walk the rest of the way.
  final bool parkAndWalk;

  /// Far enough off a real route to ask for a new one.
  final bool offRoute;

  /// [directMeters] is the straight-line distance to the place.
  factory NavigationCheck.at(TravelRoute route, RouteProgress progress, double directMeters) {
    final mode = route.mode;
    final driving = mode == TravelMode.driving;
    // A car doesn't "arrive": the player parks and walks, and the place
    // counts as reached at the walking distance, as on foot.
    final arrived = directMeters <= (driving ? TravelMode.walking.arriveMeters : mode.arriveMeters);
    final parkAndWalk = driving &&
        !arrived &&
        (directMeters <= mode.arriveMeters || roadMetersLeft(route, progress) <= mode.arriveMeters);
    return NavigationCheck(
      nearby: directMeters <= mode.nearbyMeters,
      arrived: arrived,
      parkAndWalk: parkAndWalk,
      offRoute: !route.isStraightLine && progress.offRouteMeters > mode.rerouteMeters,
    );
  }

  /// How much of a Mapbox route is left before its last stretch, the
  /// straight line the app adds from the end of the road to the place. A
  /// building far from any road is "close" once the road runs out.
  static double roadMetersLeft(TravelRoute route, RouteProgress progress) {
    final points = route.points;
    if (route.isStraightLine || points.length < 3) return progress.remainingMeters;
    final lastStretch = DirectionsService.distanceBetween(points[points.length - 2], points.last);
    final left = progress.remainingMeters - lastStretch;
    return left > 0 ? left : 0;
  }
}
