import 'dart:math' as math;

import '../models/campus_location.dart';
import '../models/localized_text.dart';
import 'directions_service.dart';
import 'opening_hours.dart';
import 'travel_matrix.dart';

// ---------------------------------------------------------------------------
// Campus Tours: builds a personal tour from where the player is, how much
// time they have and what they like. Admins only choose which places are
// tour-worthy (portal: touristHighlight, tourPriority, visitMinutes,
// isEntryPoint, interests); the order is worked out here.
//
//   1. Candidates: the tour's stops (or every tour highlight), matching the
//      player's interests, minus places that are closed right now.
//   2. Travel times: ONE Mapbox Matrix request for the travel mode, with
//      straight-line estimates when offline (see TravelMatrixService).
//   3. Choose: must-see first, then recommended, then optional, each time
//      the place that adds the most per extra minute, while it fits.
//   4. Order: exact (Held-Karp) up to [TourPlanner.exactLimit] stops,
//      nearest neighbour + 2-opt above that; round trip or fixed end.
//   5. Far from every stop: start at the nearest entry point.
// Everything after the matrix request is instant, so removing a stop from
// the preview re-plans without asking Mapbox again ([TourPlanner.plan]).
// ---------------------------------------------------------------------------

/// How long the player has.
enum TourBudget {
  min30(30, '30 min', '30 min'),
  hour1(60, '1 h', '1 jam'),
  hour2(120, '2 h', '2 jam'),
  halfDay(240, 'Half day', 'Separuh hari');

  const TourBudget(this.minutes, this.labelEn, this.labelMs);
  final int minutes;
  final String labelEn;
  final String labelMs;
  String get label => tr(labelEn, labelMs);
  Duration get duration => Duration(minutes: minutes);
}

/// The portal's tourPriority.
enum TourPriority {
  mustSee('must_see'),
  recommended('recommended'),
  optional('optional');

  const TourPriority(this.key);
  final String key;
  static TourPriority of(String key) => values.firstWhere((p) => p.key == key, orElse: () => recommended);
}

/// A place as the planner sees it.
class TourPlace {
  const TourPlace({
    required this.id,
    required this.point,
    this.priority = TourPriority.recommended,
    this.visitMinutes = 15,
    this.interests = const {},
    this.isEntryPoint = false,
    this.openingHours = '',
    this.extraHours = const [],
    this.closedForNow = false,
    this.reopensAt,
    this.location,
  });

  factory TourPlace.fromLocation(CampusLocation l) => TourPlace(
        id: l.id,
        point: RoutePoint(l.latitude, l.longitude),
        priority: TourPriority.of(l.tourPriority),
        visitMinutes: l.visitMinutes,
        interests: l.interests.toSet(),
        isEntryPoint: l.isEntryPoint,
        openingHours: l.openingHoursEn,
        extraHours: [for (final h in l.extraHoursEn) h.hours],
        closedForNow: l.temporarilyClosed,
        reopensAt: l.reopensAt,
        location: l,
      );

  final String id;
  final RoutePoint point;
  final TourPriority priority;
  final int visitMinutes;
  final Set<String> interests;
  final bool isEntryPoint;

  /// English opening hours, as typed in the portal.
  final String openingHours;

  /// English hours at other times of the year (semester break...).
  final List<String> extraHours;

  /// Closed for now (set in the portal): closed whatever its hours, until
  /// [reopensAt] when it has one.
  final bool closedForNow;
  final DateTime? reopensAt;

  /// The location it came from (null in tests).
  final CampusLocation? location;

  double get visitSeconds => visitMinutes * 60.0;

  OpenState stateAt(DateTime instant) =>
      closedForNow && (reopensAt == null || instant.isBefore(reopensAt!))
          ? OpenState.closed
          : OpeningHours.stateOfAll([openingHours, ...extraHours], instant);

  @override
  String toString() => 'TourPlace($id)';
}

/// What the player asked for.
class TourRequest {
  const TourRequest({
    required this.origin,
    required this.budget,
    required this.places,
    required this.now,
    this.mode = TravelMode.walking,
    this.interests = const {},
    this.roundTrip = false,
    this.entryPoints = const [],
    this.startAt,
    this.endAt,
    this.curated = false,
  }) : assert(mode != TravelMode.driving, 'Tours are walked or cycled');

  /// Where the player is.
  final RoutePoint origin;

  /// Time for the tour itself (getting to its start isn't counted).
  final Duration budget;

  /// The stops to choose from: a curated tour's stops, or every tour highlight.
  final List<TourPlace> places;

  final DateTime now;
  final TravelMode mode;

  /// Interest codes; empty = anything. Ignored for a curated tour.
  final Set<String> interests;

  /// End where the tour started. Ignored when [endAt] is set.
  final bool roundTrip;

  /// Places marked "good place to start", used when the player is far away.
  final List<TourPlace> entryPoints;

  /// A curated tour's own start / end. A start or end that is also one of
  /// [places] is visited there (first or last stop).
  final TourPlace? startAt;
  final TourPlace? endAt;

  /// A curated tour: every stop belongs, whatever the interests.
  final bool curated;
}

/// One leg of travel.
class TourLeg {
  const TourLeg({required this.seconds, required this.meters, required this.estimated});
  final double seconds;
  final double meters;

  /// A straight-line estimate, not a real route.
  final bool estimated;
}

/// A stop in the planned order.
class PlannedStop {
  const PlannedStop({required this.place, required this.legIn, required this.arrival, required this.departure});
  final TourPlace place;

  /// The travel to get here from the previous stop (or the tour's start).
  final TourLeg legIn;
  final DateTime arrival;
  final DateTime departure;
}

/// What the player should be told about a plan.
class TourNotes {
  const TourNotes({
    this.missedMustSee = const [],
    this.closedNow = const [],
    this.hoursUnclear = const [],
    this.closedOnArrival = const [],
    this.estimatedTimes = false,
    this.offline = false,
    this.interestsWidened = false,
    this.overBudget = false,
  });

  /// Must-see places that didn't fit ("Not enough time for all highlights").
  final List<TourPlace> missedMustSee;

  /// Left out: closed right now.
  final List<TourPlace> closedNow;

  /// Kept, but their opening hours couldn't be read.
  final List<TourPlace> hoursUnclear;

  /// In the plan, but will have closed by the time the player gets there.
  final List<TourPlace> closedOnArrival;

  /// At least one leg is a straight-line estimate.
  final bool estimatedTimes;

  /// Mapbox couldn't be reached: every time is an estimate.
  final bool offline;

  /// No place matched the interests, so every highlight was considered.
  final bool interestsWidened;

  /// A curated tour's fixed start/end stops alone take longer than the budget.
  final bool overBudget;

  bool get notEnoughTimeForHighlights => missedMustSee.isNotEmpty;
}

/// A planned tour.
class TourPlan {
  const TourPlan({
    required this.start,
    required this.startPoint,
    required this.approach,
    required this.stops,
    required this.finish,
    required this.end,
    required this.startTime,
    required this.notes,
  });

  /// Where the tour begins: an entry point or the curated start (the player
  /// is navigated there first), or null when it starts where the player is.
  final TourPlace? start;
  final RoutePoint startPoint;

  /// Getting from the player to [start] (not counted in the budget).
  final TourLeg? approach;

  /// The stops in order (a start or end that is a stop is included).
  final List<PlannedStop> stops;

  /// The last leg, to [end] (a round trip returns to the start), or null
  /// when the tour simply ends at its last stop.
  final TourLeg? finish;
  final RoutePoint? end;

  /// When the tour itself starts (after the approach).
  final DateTime startTime;
  final TourNotes notes;

  List<TourLeg> get legs => [for (final s in stops) s.legIn, ?finish];

  double get travelSeconds => legs.fold(0, (sum, l) => sum + l.seconds);
  double get visitSeconds => stops.fold(0, (sum, s) => sum + s.place.visitSeconds);

  /// The tour itself: travel between stops plus time at them.
  double get totalSeconds => travelSeconds + visitSeconds;
  double get totalMeters => legs.fold(0, (sum, l) => sum + l.meters);
  DateTime get finishTime => startTime.add(Duration(seconds: totalSeconds.round()));
  bool get isEmpty => stops.isEmpty;
}

/// The candidates and their travel matrix, ready for [TourPlanner.plan].
/// Keep it to re-plan instantly (e.g. after removing a stop).
class PreparedTour {
  PreparedTour._({
    required this.request,
    required this.points,
    required this.matrix,
    required this.candidates,
    required this.startNode,
    required this.start,
    required this.endNode,
    required this.endIsStop,
    required this.startIsStop,
    required this.closedNow,
    required this.hoursUnclear,
    required this.interestsWidened,
  });

  final TourRequest request;
  final List<RoutePoint> points;
  final TravelMatrix matrix;

  /// Node index of each candidate stop.
  final Map<int, TourPlace> candidates;

  /// Node where the tour starts (0 = the player's position).
  final int startNode;
  final TourPlace? start;

  /// Node where the tour must end, or null for "anywhere".
  final int? endNode;
  final bool startIsStop;
  final bool endIsStop;
  final List<TourPlace> closedNow;
  final List<TourPlace> hoursUnclear;
  final bool interestsWidened;
}

class TourPlanner {
  TourPlanner({MatrixFetcher? fetchMatrix}) : _fetch = fetchMatrix ?? TravelMatrixService().fetch;

  final MatrixFetcher _fetch;

  /// Farther than this from every stop, the tour starts at an entry point.
  static const farMeters = 1500.0;

  /// Up to this many stops are ordered exactly (Held-Karp).
  static const exactLimit = 10;

  /// Plans a tour (one Matrix request).
  Future<TourPlan> build(TourRequest request) async => plan(await prepare(request));

  /// Picks the candidates and fetches their travel times.
  Future<PreparedTour> prepare(TourRequest request) async {
    // 1. Candidates.
    var pool = {for (final p in request.places) p.id: p}.values.toList();
    var widened = false;
    if (!request.curated && request.interests.isNotEmpty) {
      final matching = pool.where((p) => p.interests.any(request.interests.contains)).toList();
      if (matching.isEmpty) {
        widened = pool.isNotEmpty;
      } else {
        pool = matching;
      }
    }
    final closedNow = <TourPlace>[];
    final unclear = <TourPlace>[];
    final open = <TourPlace>[];
    for (final p in pool) {
      switch (p.stateAt(request.now)) {
        case OpenState.closed:
          closedNow.add(p);
        case OpenState.unknown:
          unclear.add(p);
          open.add(p);
        case OpenState.open || OpenState.noHours || OpenState.varies:
          open.add(p);
      }
    }

    // 5. Far from every stop: start at the nearest entry point.
    var start = request.startAt;
    if (start == null && open.isNotEmpty && request.entryPoints.isNotEmpty) {
      final nearestStop = open.map((p) => DirectionsService.distanceBetween(request.origin, p.point)).reduce(math.min);
      if (nearestStop > farMeters) {
        start = request.entryPoints.reduce((a, b) =>
            DirectionsService.distanceBetween(request.origin, a.point) <= DirectionsService.distanceBetween(request.origin, b.point)
                ? a
                : b);
      }
    }
    final end = request.endAt;

    // 2. Matrix nodes, most important first (Mapbox answers for 25 at most):
    // the player, the start, the end, then the stops by priority and distance.
    final from = start?.point ?? request.origin;
    final ordered = [...open]..sort((a, b) {
        final byPriority = a.priority.index.compareTo(b.priority.index);
        if (byPriority != 0) return byPriority;
        return DirectionsService.distanceBetween(from, a.point).compareTo(DirectionsService.distanceBetween(from, b.point));
      });
    final points = <RoutePoint>[request.origin];
    final nodeOf = <String, int>{};
    int add(TourPlace p) => nodeOf.putIfAbsent(p.id, () {
          points.add(p.point);
          return points.length - 1;
        });
    final startNode = start == null ? 0 : add(start);
    final endNode = end == null ? (request.roundTrip ? startNode : null) : add(end);
    final candidates = <int, TourPlace>{};
    for (final p in ordered) {
      candidates[add(p)] = p;
    }
    final startIsStop = start != null && candidates.containsKey(startNode);
    final endIsStop = end != null && candidates.containsKey(endNode) && endNode != startNode;

    final matrix = await _fetch(points, request.mode);
    return PreparedTour._(
      request: request,
      points: points,
      matrix: matrix,
      candidates: candidates,
      startNode: startNode,
      start: start,
      endNode: endNode,
      startIsStop: startIsStop,
      endIsStop: endIsStop,
      closedNow: closedNow,
      hoursUnclear: unclear,
      interestsWidened: widened,
    );
  }

  /// Chooses and orders the stops (instant). [excluded]: place IDs the
  /// player removed from the preview.
  TourPlan plan(PreparedTour prep, {Set<String> excluded = const {}}) {
    final t = prep.matrix.seconds;
    final s = prep.startNode;
    final e = prep.endNode;
    final budget = prep.request.budget.inSeconds.toDouble();

    // Fixed stops: a start or end that is itself a stop.
    var fixedSeconds = 0.0;
    if (prep.startIsStop) fixedSeconds += prep.candidates[s]!.visitSeconds;
    if (prep.endIsStop) fixedSeconds += prep.candidates[e]!.visitSeconds;

    final pool = <int>[
      for (final entry in prep.candidates.entries)
        if (entry.key != s && entry.key != e && !excluded.contains(entry.value.id)) entry.key,
    ];
    final value = <int, double>{
      for (final n in pool) n: _value(prep.candidates[n]!, prep.request),
    };

    var route = <int>[];
    double used() => pathSeconds(t, s, route, e) + fixedSeconds + route.fold(0.0, (sum, n) => sum + prep.candidates[n]!.visitSeconds);

    // 3. Choose: each priority in turn, repeating while anything was added
    // (re-ordering can free time for a place that didn't fit before).
    var changed = true;
    while (changed) {
      changed = false;
      for (final tier in TourPriority.values) {
        while (true) {
          final current = used();
          ({int node, int at, double extra})? best;
          var bestScore = double.negativeInfinity;
          for (final n in pool) {
            if (route.contains(n) || prep.candidates[n]!.priority != tier) continue;
            final ins = _cheapestInsertion(t, s, route, e, n);
            final extra = ins.extra + prep.candidates[n]!.visitSeconds;
            if (current + extra > budget + 0.5) continue;
            // Must-see: the cheapest first (to fit as many as possible).
            // Others: the most value per extra minute.
            final score = tier == TourPriority.mustSee ? -extra : value[n]! / math.max(extra, 1);
            if (score > bestScore) {
              bestScore = score;
              best = (node: n, at: ins.at, extra: extra);
            }
          }
          if (best == null) break;
          route.insert(best.at, best.node);
          changed = true;
        }
        route = orderStops(t, s, route, e);
      }
    }

    // Build the plan.
    final request = prep.request;
    final startTimeOffset = s == 0 ? 0.0 : prep.matrix.seconds[0][s];
    final startTime = request.now.add(Duration(seconds: startTimeOffset.round()));
    var clock = startTime;
    final stops = <PlannedStop>[];
    TourLeg leg(int a, int b) =>
        TourLeg(seconds: prep.matrix.seconds[a][b], meters: prep.matrix.meters[a][b], estimated: prep.matrix.estimated[a][b]);
    void visit(int node, TourLeg legIn) {
      final place = prep.candidates[node]!;
      final arrival = clock.add(Duration(seconds: legIn.seconds.round()));
      final departure = arrival.add(Duration(seconds: place.visitSeconds.round()));
      stops.add(PlannedStop(place: place, legIn: legIn, arrival: arrival, departure: departure));
      clock = departure;
    }

    if (prep.startIsStop) visit(s, const TourLeg(seconds: 0, meters: 0, estimated: false));
    var at = s;
    for (final n in route) {
      visit(n, leg(at, n));
      at = n;
    }
    TourLeg? finish;
    if (e != null && prep.endIsStop) {
      visit(e, leg(at, e));
    } else if (e != null && (e != at || stops.isEmpty)) {
      finish = leg(at, e);
    }

    final allLegs = [for (final st in stops) st.legIn, ?finish];
    final missed = [
      for (final n in pool)
        if (!route.contains(n) && prep.candidates[n]!.priority == TourPriority.mustSee) prep.candidates[n]!,
    ];
    final closedOnArrival = [
      for (final st in stops)
        if (st.place.stateAt(st.arrival) == OpenState.closed) st.place,
    ];
    final notes = TourNotes(
      missedMustSee: missed,
      closedNow: prep.closedNow,
      hoursUnclear: [for (final p in prep.hoursUnclear) if (stops.any((st) => st.place.id == p.id)) p],
      closedOnArrival: closedOnArrival,
      estimatedTimes: allLegs.any((l) => l.estimated && l.meters > 0),
      offline: prep.matrix.requestFailed,
      interestsWidened: prep.interestsWidened,
      overBudget: fixedSeconds + pathSeconds(t, s, const [], e) > budget,
    );
    return TourPlan(
      start: prep.start,
      startPoint: prep.points[s],
      approach: s == 0 ? null : leg(0, s),
      stops: stops,
      finish: finish,
      end: e == null ? null : prep.points[e],
      startTime: startTime,
      notes: notes,
    );
  }

  /// A place's worth: 1, or the number of the player's interests it matches.
  static double _value(TourPlace p, TourRequest r) {
    if (r.curated || r.interests.isEmpty) return 1;
    return math.max(1, p.interests.where(r.interests.contains).length).toDouble();
  }

  /// Seconds to travel start → route → end ([end] null: stop at the last).
  static double pathSeconds(List<List<double>> t, int start, List<int> route, int? end) {
    var sum = 0.0;
    var at = start;
    for (final n in route) {
      sum += t[at][n];
      at = n;
    }
    if (end != null) sum += t[at][end];
    return sum;
  }

  static ({int at, double extra}) _cheapestInsertion(List<List<double>> t, int start, List<int> route, int? end, int node) {
    var bestAt = 0;
    var bestExtra = double.infinity;
    for (var i = 0; i <= route.length; i++) {
      final prev = i == 0 ? start : route[i - 1];
      final next = i == route.length ? end : route[i];
      final extra = next == null ? t[prev][node] : t[prev][node] + t[node][next] - t[prev][next];
      if (extra < bestExtra) {
        bestExtra = extra;
        bestAt = i;
      }
    }
    return (at: bestAt, extra: bestExtra);
  }

  /// The fastest order for [route] from [start] (to [end] when set): exact
  /// up to [exactLimit] stops, nearest neighbour + 2-opt above that.
  static List<int> orderStops(List<List<double>> t, int start, List<int> route, int? end) {
    if (route.length < 2) return [...route];
    if (route.length <= exactLimit) return _heldKarp(t, start, route, end);
    // Improve both the nearest-neighbour order and the current one (which
    // already fits the budget), and keep the faster: never worse than before.
    final fromNearest = _twoOpt(t, start, _nearestNeighbour(t, start, route), end);
    final fromCurrent = _twoOpt(t, start, route, end);
    return pathSeconds(t, start, fromNearest, end) <= pathSeconds(t, start, fromCurrent, end) ? fromNearest : fromCurrent;
  }

  static List<int> _heldKarp(List<List<double>> t, int start, List<int> nodes, int? end) {
    final n = nodes.length;
    final full = (1 << n) - 1;
    final cost = List.generate(1 << n, (_) => List.filled(n, double.infinity));
    final parent = List.generate(1 << n, (_) => List.filled(n, -1));
    for (var j = 0; j < n; j++) {
      cost[1 << j][j] = t[start][nodes[j]];
    }
    for (var mask = 1; mask <= full; mask++) {
      for (var j = 0; j < n; j++) {
        final c = cost[mask][j];
        if ((mask & (1 << j)) == 0 || c == double.infinity) continue;
        for (var k = 0; k < n; k++) {
          if ((mask & (1 << k)) != 0) continue;
          final next = mask | (1 << k);
          final value = c + t[nodes[j]][nodes[k]];
          if (value < cost[next][k]) {
            cost[next][k] = value;
            parent[next][k] = j;
          }
        }
      }
    }
    var last = 0;
    var best = double.infinity;
    for (var j = 0; j < n; j++) {
      final value = cost[full][j] + (end == null ? 0 : t[nodes[j]][end]);
      if (value < best) {
        best = value;
        last = j;
      }
    }
    final order = <int>[];
    var mask = full;
    var j = last;
    while (j != -1) {
      order.add(nodes[j]);
      final p = parent[mask][j];
      mask &= ~(1 << j);
      j = p;
    }
    return order.reversed.toList();
  }

  static List<int> _nearestNeighbour(List<List<double>> t, int start, List<int> nodes) {
    final left = [...nodes];
    final order = <int>[];
    var at = start;
    while (left.isNotEmpty) {
      var bestI = 0;
      for (var i = 1; i < left.length; i++) {
        if (t[at][left[i]] < t[at][left[bestI]]) bestI = i;
      }
      at = left.removeAt(bestI);
      order.add(at);
    }
    return order;
  }

  /// Reverses stretches of the route while that makes it faster (the whole
  /// path is re-measured, so one-way roads are handled).
  static List<int> _twoOpt(List<List<double>> t, int start, List<int> route, int? end) {
    var best = [...route];
    var bestCost = pathSeconds(t, start, best, end);
    var improved = true;
    while (improved) {
      improved = false;
      for (var i = 0; i < best.length - 1; i++) {
        for (var k = i + 1; k < best.length; k++) {
          final candidate = [...best.sublist(0, i), ...best.sublist(i, k + 1).reversed, ...best.sublist(k + 1)];
          final c = pathSeconds(t, start, candidate, end);
          if (c < bestCost - 1e-6) {
            best = candidate;
            bestCost = c;
            improved = true;
          }
        }
      }
    }
    return best;
  }

  /// The places a tour may use: published tour highlights, or a curated
  /// tour's stops among them (stops the admin turned off are skipped).
  static List<TourPlace> candidatesFrom(List<CampusLocation> locations, {Iterable<String>? stopIds}) {
    final wanted = stopIds?.toSet();
    return [
      for (final l in locations)
        if (l.isVisibleToPlayers && l.touristHighlight && (wanted == null || wanted.contains(l.id))) TourPlace.fromLocation(l),
    ];
  }

  /// Published entry points ("good place to start a tour").
  static List<TourPlace> entryPointsFrom(List<CampusLocation> locations) => [
        for (final l in locations)
          if (l.isVisibleToPlayers && l.isEntryPoint) TourPlace.fromLocation(l),
      ];
}
