import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:umsquest_app/services/directions_service.dart';
import 'package:umsquest_app/services/opening_hours.dart';
import 'package:umsquest_app/services/tour_planner.dart';
import 'package:umsquest_app/services/travel_matrix.dart';

// Small fixed campus examples on a metre grid around the campus centre.
// Times come from the straight-line estimate (× 1.3 at 1.25 m/s walking),
// so the answers are known in advance.

const _lat0 = 6.0353;
const _lng0 = 116.1199;
const _mPerDegLat = 111320.0;
final _mPerDegLng = 111320.0 * math.cos(_lat0 * math.pi / 180);

RoutePoint p(double eastM, double northM) => RoutePoint(_lat0 + northM / _mPerDegLat, _lng0 + eastM / _mPerDegLng);

TourPlace place(
  String id,
  double east,
  double north, {
  TourPriority priority = TourPriority.recommended,
  int minutes = 10,
  Set<String> interests = const {},
  String hours = '',
  List<String> extraHours = const [],
  bool entry = false,
}) =>
    TourPlace(
      id: id,
      point: p(east, north),
      priority: priority,
      visitMinutes: minutes,
      interests: interests,
      openingHours: hours,
      extraHours: extraHours,
      isEntryPoint: entry,
    );

/// Monday 7 December 2026, 10:00 campus time.
final monday10 = DateTime.utc(2026, 12, 7, 2);

/// Saturday 12 December 2026, 10:00 campus time.
final saturday10 = DateTime.utc(2026, 12, 12, 2);

var fetches = 0;
Future<TravelMatrix> estimated(List<RoutePoint> points, TravelMode mode) async {
  fetches++;
  return TravelMatrix.estimate(points, mode);
}

final planner = TourPlanner(fetchMatrix: estimated);

List<String> ids(TourPlan plan) => [for (final s in plan.stops) s.place.id];

TourRequest request({
  required RoutePoint origin,
  required List<TourPlace> places,
  TourBudget budget = TourBudget.halfDay,
  Set<String> interests = const {},
  bool roundTrip = false,
  List<TourPlace> entryPoints = const [],
  TourPlace? startAt,
  TourPlace? endAt,
  DateTime? now,
  TravelMode mode = TravelMode.walking,
}) =>
    TourRequest(
      origin: origin,
      budget: budget.duration,
      places: places,
      now: now ?? monday10,
      interests: interests,
      roundTrip: roundTrip,
      entryPoints: entryPoints,
      startAt: startAt,
      endAt: endAt,
      mode: mode,
    );

void main() {
  group('ordering', () {
    final line = [place('c', 300, 0), place('a', 100, 0), place('b', 200, 0)];

    test('stops are visited outward from the player', () async {
      final plan = await planner.build(request(origin: p(0, 0), places: line));
      expect(ids(plan), ['a', 'b', 'c']);
    });

    test('the order changes with where the player starts', () async {
      final plan = await planner.build(request(origin: p(400, 0), places: line));
      expect(ids(plan), ['c', 'b', 'a']);
    });

    test('a fixed end comes last and shapes the order', () async {
      final plan = await planner.build(request(
        origin: p(0, 0),
        places: [place('south', 0, -100), place('north', 0, 100)],
        endAt: place('gate', 0, -300),
      ));
      expect(ids(plan), ['north', 'south']);
      expect(plan.finish, isNotNull);
      expect(plan.end!.lat, closeTo(p(0, -300).lat, 1e-9));
    });

    test('a round trip returns to the start', () async {
      final square = [place('ne', 200, 200), place('n', 0, 200), place('e', 200, 0)];
      final plan = await planner.build(request(origin: p(0, 0), places: square, roundTrip: true));
      expect(ids(plan).toSet(), {'ne', 'n', 'e'});
      expect(ids(plan)[1], 'ne'); // round the square, not across it
      expect(plan.finish!.meters, greaterThan(0));
      expect(plan.end!.lat, closeTo(p(0, 0).lat, 1e-9));
    });

    test('Held-Karp finds the best order (brute force check, one-way costs)', () {
      final rnd = math.Random(7);
      for (var round = 0; round < 20; round++) {
        const n = 7;
        final t = List.generate(n + 2, (_) => List.generate(n + 2, (_) => rnd.nextDouble() * 500 + 10));
        final nodes = List.generate(n, (i) => i + 1);
        for (final end in [null, n + 1]) {
          final got = TourPlanner.orderStops(t, 0, nodes, end);
          expect(got.toSet(), nodes.toSet());
          expect(TourPlanner.pathSeconds(t, 0, got, end), closeTo(_bruteForce(t, 0, nodes, end), 1e-6));
        }
      }
    });

    test('above 10 stops, nearest neighbour + 2-opt goes round a ring in order', () {
      const n = 14;
      final pts = [p(0, 0), for (var i = 0; i < n; i++) p(500 * math.cos(2 * math.pi * i / n), 500 * math.sin(2 * math.pi * i / n))];
      final t = TravelMatrix.estimate(pts, TravelMode.walking).seconds;
      final order = TourPlanner.orderStops(t, 0, List.generate(n, (i) => i + 1), 0);
      expect(order.length, n);
      for (var i = 1; i < n; i++) {
        final step = (order[i] - order[i - 1]) % n;
        expect(step == 1 || step == n - 1, isTrue, reason: 'neighbours on the ring: $order');
      }
    });
  });

  group('choosing places', () {
    test('30 minutes vs half a day', () async {
      final spread = [for (var i = 1; i <= 6; i++) place('s$i', i * 150.0, 0, minutes: 15)];
      final short = await planner.build(request(origin: p(0, 0), places: spread, budget: TourBudget.min30));
      final long = await planner.build(request(origin: p(0, 0), places: spread, budget: TourBudget.halfDay));
      expect(short.stops.length, 1);
      expect(short.totalSeconds, lessThanOrEqualTo(30 * 60));
      expect(long.stops.length, 6);
      expect(long.totalSeconds, lessThanOrEqualTo(240 * 60));
    });

    test('must-see comes first, even when a recommended place is nearer', () async {
      final plan = await planner.build(request(
        origin: p(0, 0),
        places: [
          place('near', 50, 0, minutes: 15),
          place('highlight', 400, 0, minutes: 15, priority: TourPriority.mustSee),
        ],
        budget: TourBudget.min30,
      ));
      expect(ids(plan), ['highlight']);
      expect(plan.notes.notEnoughTimeForHighlights, isFalse);
    });

    test('not enough time for every must-see: keep what fits and say so', () async {
      final plan = await planner.build(request(
        origin: p(0, 0),
        places: [
          place('m1', 100, 0, minutes: 20, priority: TourPriority.mustSee),
          place('m2', -100, 0, minutes: 20, priority: TourPriority.mustSee),
        ],
        budget: TourBudget.min30,
      ));
      expect(plan.stops.length, 1);
      expect(plan.notes.notEnoughTimeForHighlights, isTrue);
      expect(plan.notes.missedMustSee.length, 1);
    });

    test('optional places only fill time left after recommended ones', () async {
      final plan = await planner.build(request(
        origin: p(0, 0),
        // Room for one 20-minute visit only: the recommended one wins, though farther.
        places: [place('opt', 30, 0, minutes: 20, priority: TourPriority.optional), place('rec', 300, 0, minutes: 20)],
        budget: TourBudget.min30,
      ));
      expect(ids(plan), ['rec']);
    });

    test('optional places join when there is time left', () async {
      final plan = await planner.build(request(
        origin: p(0, 0),
        places: [place('opt', 30, 0, minutes: 10, priority: TourPriority.optional), place('rec', 300, 0, minutes: 10)],
        budget: TourBudget.min30,
      ));
      expect(ids(plan), ['opt', 'rec']);
    });

    test('more matching interests = more value per extra minute', () async {
      final plan = await planner.build(request(
        origin: p(0, 0),
        places: [
          place('one', 200, 0, minutes: 20, interests: {'views'}),
          place('both', -200, 0, minutes: 20, interests: {'views', 'nature'}),
        ],
        interests: {'views', 'nature'},
        budget: TourBudget.min30,
      ));
      expect(ids(plan), ['both']);
    });

    test('interests filter the candidates, and widen when nothing matches', () async {
      final places = [place('food', 100, 0, interests: {'food'}), place('green', 200, 0, interests: {'nature'})];
      final filtered = await planner.build(request(origin: p(0, 0), places: places, interests: {'nature'}));
      expect(ids(filtered), ['green']);
      final widened = await planner.build(request(origin: p(0, 0), places: places, interests: {'architecture'}));
      expect(ids(widened).toSet(), {'food', 'green'});
      expect(widened.notes.interestsWidened, isTrue);
    });
  });

  group('opening hours', () {
    test('a closed place is left out; unreadable hours are kept and flagged', () async {
      final plan = await planner.build(request(
        origin: p(0, 0),
        now: saturday10,
        places: [
          place('office', 100, 0, hours: 'Mon – Fri, 8:00 AM – 5:00 PM'),
          place('tower', 200, 0),
          place('cafe', 300, 0, hours: 'Ask at the counter'),
        ],
      ));
      expect(ids(plan), ['tower', 'cafe']);
      expect(plan.notes.closedNow.map((x) => x.id), ['office']);
      expect(plan.notes.hoursUnclear.map((x) => x.id), ['cafe']);
    });

    test('hours that differ through the year: kept unless all of them are closed', () async {
      final plan = await planner.build(request(
        origin: p(0, 0),
        now: saturday10,
        places: [
          place('library', 100, 0, hours: 'Mon – Sat, 8:00 AM – 10:00 PM', extraHours: ['Mon – Fri, 9:00 AM – 4:00 PM']),
          place('gym', 200, 0, hours: 'Mon – Fri, 8:00 AM – 5:00 PM', extraHours: ['Daily, 8:00 AM – 5:00 PM']),
          place('office', 300, 0, hours: 'Mon – Fri, 8:00 AM – 5:00 PM', extraHours: ['Closed']),
          place('tower', 400, 0, hours: 'Daily, 8:00 AM – 5:00 PM', extraHours: ['Daily, 9:00 AM – 5:00 PM']),
        ],
      ));
      expect(ids(plan), ['library', 'gym', 'tower']);
      expect(plan.notes.closedNow.map((x) => x.id), ['office']);
    });

    test('a place closed for now is left out, whatever its hours', () async {
      final plan = await planner.build(request(
        origin: p(0, 0),
        places: [
          place('tower', 100, 0),
          TourPlace(id: 'hall', point: p(200, 0), openingHours: 'Open 24 hours', closedForNow: true),
        ],
      ));
      expect(ids(plan), ['tower']);
      expect(plan.notes.closedNow.map((x) => x.id), ['hall']);
    });

    test('a place closed for now is used again from its reopening day', () async {
      final reopens = monday10.add(const Duration(hours: 1));
      final hall = TourPlace(id: 'hall', point: p(200, 0), closedForNow: true, reopensAt: reopens);
      expect(hall.stateAt(monday10), OpenState.closed);
      expect(hall.stateAt(reopens), OpenState.noHours);
      final later = await planner.build(request(origin: p(0, 0), now: reopens, places: [place('tower', 100, 0), hall]));
      expect(ids(later), containsAll(['tower', 'hall']));
    });

    test('a stop that closes before the player gets there is flagged', () async {
      // Open until 10:05, but 10 minutes away at the end of a long tour.
      final plan = await planner.build(request(
        origin: p(0, 0),
        places: [place('first', 50, 0, minutes: 30), place('shop', 60, 0, hours: 'Daily 8:00 AM - 10:05 AM')],
      ));
      expect(plan.notes.closedOnArrival.map((x) => x.id), contains('shop'));
    });
  });

  group('start, matrix and re-planning', () {
    test('far from every stop: start at the nearest entry point', () async {
      final gate = place('gate', 0, -200, entry: true);
      final plan = await planner.build(request(
        origin: p(0, -3000),
        places: [place('a', 0, 0), place('b', 100, 0)],
        entryPoints: [gate, place('back_gate', 0, 900, entry: true)],
        budget: TourBudget.min30,
      ));
      expect(plan.start?.id, 'gate');
      expect(plan.approach!.meters, greaterThan(2000));
      // Getting there isn't counted in the 30 minutes.
      expect(plan.stops, isNotEmpty);
      expect(plan.totalSeconds, lessThanOrEqualTo(30 * 60));
      expect(plan.startTime.isAfter(monday10), isTrue);
    });

    test('a curated start that is a stop is visited first', () async {
      final tower = place('tower', 300, 0);
      final plan = await planner.build(request(origin: p(0, 0), places: [place('a', 100, 0), tower], startAt: tower));
      expect(ids(plan), ['tower', 'a']);
    });

    test('offline: estimated times and a note', () async {
      final offlinePlanner = TourPlanner(fetchMatrix: (pts, mode) async => TravelMatrix.estimate(pts, mode, requestFailed: true));
      final plan = await offlinePlanner.build(request(origin: p(0, 0), places: [place('a', 100, 0)]));
      expect(ids(plan), ['a']);
      expect(plan.notes.offline, isTrue);
      expect(plan.notes.estimatedTimes, isTrue);
      // 100 m × 1.3 at 1.25 m/s.
      expect(plan.stops.single.legIn.seconds, closeTo(104, 1));
    });

    test('removing a stop re-plans without a new request', () async {
      fetches = 0;
      final prep = await planner.prepare(request(origin: p(0, 0), places: [place('a', 100, 0), place('b', 200, 0)]));
      expect(ids(planner.plan(prep)), ['a', 'b']);
      expect(ids(planner.plan(prep, excluded: {'a'})), ['b']);
      expect(fetches, 1);
    });

    test('cycling uses the cycling speed', () async {
      final walk = await planner.build(request(origin: p(0, 0), places: [place('a', 1000, 0)]));
      final bike = await planner.build(request(origin: p(0, 0), places: [place('a', 1000, 0)], mode: TravelMode.cycling));
      expect(bike.travelSeconds, lessThan(walk.travelSeconds / 3));
    });
  });

  group('Mapbox Matrix answer', () {
    final pts = [for (var i = 0; i < 30; i++) p(i * 100.0, 0)];

    test('real times where Mapbox answered, estimates for the rest', () {
      // Mapbox answers for the first 25 points only (its coordinate limit).
      const n = TravelMatrixService.maxCoordinates;
      final durations = List.generate(n, (i) => List<num?>.generate(n, (j) => (i - j).abs() * 90));
      final distances = List.generate(n, (i) => List<num?>.generate(n, (j) => (i - j).abs() * 110));
      durations[1][2] = null; // no route
      distances[1][2] = null;
      distances[3][4] = 50000; // a huge detour: rejected like in navigation
      final m = TravelMatrixService.applyResponse(
        {'code': 'Ok', 'durations': durations, 'distances': distances},
        pts,
        TravelMode.walking,
      )!;
      expect(m.length, 30);
      expect(m.estimated[0][5], isFalse);
      expect(m.meters[0][5], 550);
      expect(m.estimated[1][2], isTrue);
      expect(m.estimated[3][4], isTrue);
      expect(m.estimated[26][0], isTrue);
      expect(m.estimated[0][27], isTrue);
    });

    test('an error answer is unusable (the caller estimates)', () {
      expect(TravelMatrixService.applyResponse({'code': 'InvalidInput'}, pts, TravelMode.walking), isNull);
    });

    test('the request asks for the most important points first', () async {
      List<RoutePoint>? asked;
      final spy = TourPlanner(fetchMatrix: (points, mode) async {
        asked = points;
        return TravelMatrix.estimate(points, mode);
      });
      await spy.build(request(
        origin: p(0, 0),
        places: [place('far_rec', 900, 0), place('must', 800, 0, priority: TourPriority.mustSee), place('near_rec', 100, 0)],
      ));
      // The player, then must-see, then recommended by distance.
      expect(asked!.map((x) => x.lng.toStringAsFixed(6)).toList(), [
        p(0, 0).lng.toStringAsFixed(6),
        p(800, 0).lng.toStringAsFixed(6),
        p(100, 0).lng.toStringAsFixed(6),
        p(900, 0).lng.toStringAsFixed(6),
      ]);
    });
  });
}

double _bruteForce(List<List<double>> t, int start, List<int> nodes, int? end) {
  var best = double.infinity;
  void permute(List<int> rest, List<int> chosen) {
    if (rest.isEmpty) {
      best = math.min(best, TourPlanner.pathSeconds(t, start, chosen, end));
      return;
    }
    for (var i = 0; i < rest.length; i++) {
      permute([...rest]..removeAt(i), [...chosen, rest[i]]);
    }
  }

  permute(nodes, []);
  return best;
}
