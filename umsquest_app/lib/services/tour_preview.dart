import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../map/map_pin_rules.dart';
import '../models/campus_location.dart';
import '../models/campus_quest.dart';
import '../models/campus_tour.dart';
import '../models/localized_text.dart';
import 'directions_service.dart';
import 'tour_planner.dart';

/// What the player asked for in the Tours screen: their own tour (time,
/// interests, Walk or Bike, round trip), or a curated tour.
class TourSetup {
  const TourSetup.custom({
    required TourBudget this.budget,
    this.interests = const {},
    this.mode = TravelMode.walking,
    this.roundTrip = false,
  })  : tour = null,
        resume = false;

  /// Carry on with the paused tour (from the Tours screen).
  const TourSetup.resume()
      : budget = null,
        interests = const {},
        mode = TravelMode.walking,
        roundTrip = false,
        tour = null,
        resume = true;

  TourSetup.curated(CampusTour this.tour)
      : budget = null,
        interests = const {},
        mode = tour.travelMode,
        roundTrip = false,
        resume = false;

  final TourBudget? budget;

  /// TourInterest keys; empty = anything.
  final Set<String> interests;
  final TravelMode mode;
  final bool roundTrip;
  final CampusTour? tour;
  final bool resume;

  bool get isCurated => tour != null;

  /// The preview's heading.
  String get title => tour?.name ?? tr('Your tour', 'Lawatan anda');
}

enum TourMarkerKind { stop, start, end }

/// A numbered stop, or the tour's own start or end, on the preview map.
class TourMarker {
  const TourMarker({required this.kind, required this.at, required this.name, this.number});
  final TourMarkerKind kind;
  final RoutePoint at;
  final String name;

  /// 1, 2, 3... for stops.
  final int? number;

  /// What the map pin shows.
  String get label => number?.toString() ?? '';
}

/// The tour preview on the map, shared by the phone map and both web maps:
/// plans the tour once (one Matrix request), then re-plans instantly when
/// the player removes a stop, and finds the path to draw with one
/// Directions request (legs already known are kept).
class TourPreview extends ChangeNotifier {
  TourPreview({
    required this.setup,
    required this.origin,
    required this.locations,
    required this.quests,
    TourPlanner? planner,
    DirectionsService? directions,
    DateTime? now,
  })  : _planner = planner ?? TourPlanner(),
        _directions = directions ?? DirectionsService(),
        now = now ?? DateTime.now();

  /// A curated tour shows every stop it can (only closed places drop out).
  static const curatedBudget = Duration(hours: 12);

  final TourSetup setup;

  /// Where the player is.
  final RoutePoint origin;
  final DateTime now;

  /// The map's places and quests.
  final List<CampusLocation> locations;
  final List<CampusQuest> quests;
  final TourPlanner _planner;
  final DirectionsService _directions;

  PreparedTour? _prep;
  TourPlan? _plan;
  bool _loading = true;
  bool _disposed = false;
  final Set<String> _excluded = {};
  int _fitVersion = 0;

  /// Path of each leg already known, keyed by its ends ([_legKey]).
  final Map<String, List<RoutePoint>> _legPaths = {};
  Timer? _pathTimer;
  bool _pathsFailed = false;

  bool get loading => _loading;
  TourPlan? get plan => _plan;
  TravelMode get mode => setup.mode;

  /// Bumped when the map should frame the tour again (the first plan, a
  /// stop put back), not on every removal.
  int get fitVersion => _fitVersion;

  /// How many stops the player took out.
  int get removedCount => _excluded.length;

  /// No stop to show (see [emptyReason]).
  bool get isEmpty => !_loading && (_plan?.isEmpty ?? true);

  /// The Directions request for the path failed: legs are drawn straight.
  bool get pathsOffline => _pathsFailed;

  /// Places the tour could use at all (before time and opening hours).
  int get candidateCount => (_prep?.candidates.length ?? 0) + (_prep?.closedNow.length ?? 0);

  /// Asks for the travel times and makes the first plan.
  Future<void> start() async {
    final prep = await _planner.prepare(request());
    if (_disposed) return;
    _prep = prep;
    _loading = false;
    _fitVersion++;
    _replan();
  }

  /// Takes a stop out; the rest is re-planned straight away.
  void remove(String placeId) {
    if (_prep == null || !_excluded.add(placeId)) return;
    _replan();
  }

  /// Puts back every stop the player removed.
  void putBack() {
    if (_prep == null || _excluded.isEmpty) return;
    _excluded.clear();
    _fitVersion++;
    _replan();
  }

  /// A curated tour's fixed start or end stop stays (the planner keeps it).
  bool canRemove(PlannedStop stop) {
    final prep = _prep;
    if (prep == null) return false;
    if (prep.startIsStop && stop.place.id == prep.start?.id) return false;
    if (prep.endIsStop && stop.place.id == prep.request.endAt?.id) return false;
    return true;
  }

  void _replan() {
    final prep = _prep;
    if (prep == null || _disposed) return;
    _plan = _planner.plan(prep, excluded: _excluded);
    notifyListeners();
    _requestPaths();
  }

  /// The planner's input for [setup].
  TourRequest request() {
    final entryPoints = TourPlanner.entryPointsFrom(locations);
    final tour = setup.tour;
    if (tour != null) {
      final byId = {for (final l in locations) l.id: l};
      TourPlace? fixed(String? id) {
        final location = byId[id];
        return location == null || !location.isVisibleToPlayers ? null : TourPlace.fromLocation(location);
      }

      return TourRequest(
        origin: origin,
        budget: curatedBudget,
        places: TourPlanner.candidatesFrom(locations, stopIds: tour.stopIds),
        now: now,
        mode: tour.travelMode,
        entryPoints: entryPoints,
        startAt: fixed(tour.startLocationId),
        endAt: fixed(tour.endLocationId),
        curated: true,
      );
    }
    return TourRequest(
      origin: origin,
      budget: setup.budget!.duration,
      places: TourPlanner.candidatesFrom(locations),
      now: now,
      mode: setup.mode,
      interests: setup.interests,
      roundTrip: setup.roundTrip,
      entryPoints: entryPoints,
    );
  }

  /// Why there's nothing to show.
  String get emptyReason {
    if (_excluded.isNotEmpty && candidateCount > 0) {
      return tr('You removed every stop.', 'Anda telah membuang semua hentian.');
    }
    if (candidateCount == 0) {
      return tr('No places have been picked for tours yet.', 'Belum ada tempat yang dipilih untuk lawatan.');
    }
    if ((_plan?.notes.closedNow.length ?? 0) >= candidateCount) {
      return tr('Every tour stop is closed right now. Try again later.', 'Semua hentian lawatan ditutup sekarang. Cuba lagi nanti.');
    }
    // Interests narrowed the places (none were widened): say so, since
    // other interests may fit.
    if (setup.interests.isNotEmpty && !(_prep?.interestsWidened ?? true)) {
      return tr('No place you picked fits in this time. Try a longer tour or other interests.', 'Tiada tempat pilihan anda yang muat dalam masa ini. Cuba lawatan lebih panjang atau minat lain.');
    }
    return tr('No stop fits in this time. Try a longer tour.', 'Tiada hentian yang muat dalam masa ini. Cuba lawatan yang lebih panjang.');
  }

  /// The quests at a stop (from the map's quests, so student-only quests
  /// stay hidden from visitors).
  List<CampusQuest> questsAt(TourPlace place) {
    final location = place.location;
    return location == null ? const [] : questsAtLocation(location, quests);
  }

  /// The location the player heads to first: the tour's start, or its
  /// first stop.
  CampusLocation? get firstDestination {
    final plan = _plan;
    if (plan == null) return null;
    return plan.start?.location ?? (plan.stops.isEmpty ? null : plan.stops.first.place.location);
  }

  /// The numbered stops, plus the tour's own start and end where they
  /// aren't stops (an entry point, a curated end).
  List<TourMarker> get markers {
    final plan = _plan;
    final prep = _prep;
    if (plan == null || prep == null) return const [];
    final endAt = prep.request.endAt;
    return [
      if (plan.start case final start? when !prep.startIsStop)
        TourMarker(kind: TourMarkerKind.start, at: start.point, name: start.location?.name ?? ''),
      for (var i = 0; i < plan.stops.length; i++)
        TourMarker(
          kind: TourMarkerKind.stop,
          at: plan.stops[i].place.point,
          name: plan.stops[i].place.location?.name ?? '',
          number: i + 1,
        ),
      if (endAt != null && !prep.endIsStop && plan.finish != null)
        TourMarker(kind: TourMarkerKind.end, at: endAt.point, name: endAt.location?.name ?? ''),
    ];
  }

  /// The points the tour passes in order: the player, the tour's start
  /// (when it's elsewhere), each stop, and the end.
  List<RoutePoint> get waypoints {
    final plan = _plan;
    if (plan == null || plan.isEmpty) return const [];
    final out = <RoutePoint>[origin];
    void add(RoutePoint p) {
      if (DirectionsService.distanceBetween(out.last, p) > 1) out.add(p);
    }

    if (plan.start != null) add(plan.startPoint);
    for (final stop in plan.stops) {
      add(stop.place.point);
    }
    final end = plan.end;
    if (plan.finish != null && end != null) add(end);
    return out;
  }

  /// The whole way to draw: each leg's real path where it's known, a
  /// straight line until then (or when there's none).
  List<RoutePoint> get path {
    final points = waypoints;
    if (points.length < 2) return const [];
    final out = <RoutePoint>[points.first];
    for (var i = 0; i < points.length - 1; i++) {
      final leg = _legPaths[_legKey(points[i], points[i + 1])] ?? [points[i], points[i + 1]];
      out.addAll(leg.skip(1));
    }
    return out;
  }

  /// South-west and north-east corners around the player, the markers and
  /// the path, for framing the map.
  (RoutePoint, RoutePoint) get bounds {
    final all = [origin, for (final m in markers) m.at, ...path];
    var south = origin.lat, north = origin.lat, west = origin.lng, east = origin.lng;
    for (final p in all) {
      south = math.min(south, p.lat);
      north = math.max(north, p.lat);
      west = math.min(west, p.lng);
      east = math.max(east, p.lng);
    }
    return (RoutePoint(south, west), RoutePoint(north, east));
  }

  String _legKey(RoutePoint a, RoutePoint b) =>
      '${a.lat.toStringAsFixed(6)},${a.lng.toStringAsFixed(6)}>${b.lat.toStringAsFixed(6)},${b.lng.toStringAsFixed(6)}';

  /// Asks for the legs not known yet (one request, shortly after the last
  /// change, so quick removals ask once). Not again after a failed request:
  /// the straight lines stay.
  void _requestPaths() {
    final points = waypoints;
    var missing = false;
    for (var i = 0; i < points.length - 1; i++) {
      final key = _legKey(points[i], points[i + 1]);
      if (_legPaths.containsKey(key)) continue;
      // Next door: nothing to route.
      if (DirectionsService.distanceBetween(points[i], points[i + 1]) < DirectionsService.straightLegMeters) {
        _legPaths[key] = [points[i], points[i + 1]];
      } else {
        missing = true;
      }
    }
    if (!missing || _pathsFailed) return;
    _pathTimer?.cancel();
    _pathTimer = Timer(const Duration(milliseconds: 250), () => _fetchPaths(points));
  }

  Future<void> _fetchPaths(List<RoutePoint> points) async {
    final legs = await _directions.legPaths(points, setup.mode);
    if (_disposed) return;
    if (legs == null) {
      _pathsFailed = true;
    } else {
      for (var i = 0; i < legs.length && i < points.length - 1; i++) {
        _legPaths[_legKey(points[i], points[i + 1])] = legs[i] ?? [points[i], points[i + 1]];
      }
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _pathTimer?.cancel();
    super.dispose();
  }
}
