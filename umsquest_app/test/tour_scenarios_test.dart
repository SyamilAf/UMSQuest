// Stage 4 checks: the whole chain (TourPreview -> TourRun -> playing it to
// the end) on a simulated UMS campus, for every mix of starting point, time,
// interests, travel mode and round trip; then the situations one by one:
// a closed place, offline, skip + re-plan, pause + resume, a guest.

import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:umsquest_app/models/campus_location.dart';
import 'package:umsquest_app/models/campus_tour.dart';
import 'package:umsquest_app/services/directions_service.dart';
import 'package:umsquest_app/services/opening_hours.dart';
import 'package:umsquest_app/services/tour_planner.dart';
import 'package:umsquest_app/services/tour_preview.dart';
import 'package:umsquest_app/services/tour_run.dart';
import 'package:umsquest_app/services/travel_matrix.dart';

CampusLocation place(
  String id,
  double lat,
  double lng, {
  bool highlight = true,
  String priority = 'recommended',
  int minutes = 15,
  List<String> interests = const [],
  String hours = '',
  bool entry = false,
  String status = 'active',
}) =>
    CampusLocation(
      id: id,
      name: id,
      description: '',
      latitude: lat,
      longitude: lng,
      type: 'landmark',
      category: 'landmark',
      openingHours: hours,
      touristHighlight: highlight,
      tourPriority: priority,
      visitMinutes: minutes,
      interests: interests,
      isEntryPoint: entry,
      status: status,
    );

/// A made-up but campus-sized UMS (about 1.5 km across).
final campus = [
  place('main-gate', 6.0300, 116.1150, highlight: false, entry: true),
  place('mosque', 6.0367, 116.1196, priority: 'mustSee', interests: ['heritage', 'architecture']),
  place('library', 6.0355, 116.1230, interests: ['learning', 'architecture'], hours: 'Mon – Fri, 8:00 AM – 5:00 PM'),
  place('canselori', 6.0340, 116.1215, priority: 'mustSee', minutes: 10, interests: ['architecture', 'views']),
  place('aquarium', 6.0410, 116.1180, interests: ['nature', 'learning'], hours: 'Daily, 9:00 AM – 4:30 PM', minutes: 25),
  place('sunset-beach', 6.0420, 116.1150, interests: ['nature', 'views'], minutes: 20),
  place('forest-trail', 6.0330, 116.1270, priority: 'optional', interests: ['nature'], minutes: 30),
  place('cafe', 6.0362, 116.1240, priority: 'optional', interests: ['food'], hours: 'Daily, 7:00 AM – 10:00 PM', minutes: 20),
  place('museum', 6.0375, 116.1255, interests: ['heritage', 'learning'], hours: 'Mon – Thu 8am – 1pm, 2pm – 5pm; Fri 8am – 12pm; Sat, Sun: Closed'),
  place('hill-view', 6.0395, 116.1265, priority: 'optional', interests: ['views'], minutes: 10),
  place('draft-hall', 6.0350, 116.1200, interests: ['architecture'], status: 'draft'),
];

/// Monday 7 December 2026, 10:00 campus time (UTC+8).
final monday10 = DateTime.utc(2026, 12, 7, 2);

/// Sunday 13 December 2026, 10:00 campus time.
final sunday10 = DateTime.utc(2026, 12, 13, 2);

final planner = TourPlanner(fetchMatrix: (points, mode) async => TravelMatrix.estimate(points, mode));

class FakeDirections extends DirectionsService {
  FakeDirections({this.fail = false});
  final bool fail;

  @override
  Future<List<List<RoutePoint>?>?> legPaths(List<RoutePoint> points, TravelMode mode) async =>
      fail ? null : [for (var i = 0; i < points.length - 1; i++) [points[i], points[i + 1]]];
}

TourPreview preview(TourSetup setup, RoutePoint origin, {DateTime? now, TourPlanner? using, DirectionsService? directions}) => TourPreview(
      setup: setup,
      origin: origin,
      locations: campus,
      quests: const [],
      planner: using ?? planner,
      directions: directions ?? FakeDirections(),
      now: now ?? monday10,
    );

const starts = {
  'main gate': RoutePoint(6.0302, 116.1152),
  'campus centre': RoutePoint(6.0358, 116.1225),
  'at the mosque': RoutePoint(6.0367, 116.1196),
  'Kota Kinabalu city (10 km)': RoutePoint(5.9804, 116.0735),
};

/// Mixes where nothing fits (listed at the end, for the report).
final emptyPlans = <String>[];

void main() {
  setUpAll(() => TourRunStore.disabled = true);
  tearDownAll(() {
    // ignore: avoid_print
    print('Empty plans (${emptyPlans.length}): ${emptyPlans.join(' | ')}');
  });

  group('every mix plays through', () {
    for (final start in starts.entries) {
      for (final budget in TourBudget.values) {
        for (final interests in const <Set<String>>[{}, {'nature'}, {'heritage', 'food'}]) {
          for (final mode in const [TravelMode.walking, TravelMode.cycling]) {
            for (final roundTrip in const [false, true]) {
              final name = '${start.key}, ${budget.labelEn}, ${interests.isEmpty ? 'any' : interests.join('+')}, ${mode.name}${roundTrip ? ', round trip' : ''}';
              test(name, () async {
                final setup = TourSetup.custom(budget: budget, interests: interests, mode: mode, roundTrip: roundTrip);
                final t = preview(setup, start.value);
                await t.start();
                final plan = t.plan!;
                final ids = [for (final s in plan.stops) s.place.id];

                // Nothing fits: it says so, and truly no single stop would have.
                if (ids.isEmpty) {
                  expect(t.emptyReason, interests.isEmpty || plan.notes.interestsWidened ? startsWith('No stop fits') : startsWith('No place you picked fits'));
                  emptyPlans.add(name);
                  final pool = TourPlanner.candidatesFrom(campus).where((p) => p.stateAt(monday10) != OpenState.closed);
                  final matching = pool.where((p) => p.interests.any(interests.contains));
                  for (final p in (interests.isEmpty || matching.isEmpty ? pool : matching)) {
                    final m = TravelMatrix.estimate([plan.startPoint, p.point], mode).seconds;
                    final alone = m[0][1] + p.visitSeconds + (roundTrip ? m[1][0] : 0);
                    expect(alone, greaterThan(budget.duration.inSeconds), reason: '${p.id} alone would fit');
                  }
                  t.dispose();
                  return;
                }

                // Within the time asked for.
                expect(plan.totalSeconds, lessThanOrEqualTo(budget.duration.inSeconds + 1));
                // Never a draft, a non-highlight, a place closed now, or a stop twice.
                expect(ids.toSet().length, ids.length);
                expect(ids, isNot(contains('main-gate')));
                expect(ids, isNot(contains('draft-hall')));
                for (final s in plan.stops) {
                  expect(s.place.stateAt(monday10), isNot(OpenState.closed), reason: '${s.place.id} is closed now');
                }
                // Times only go forward.
                for (var i = 1; i < plan.stops.length; i++) {
                  expect(plan.stops[i].arrival.isBefore(plan.stops[i - 1].departure), isFalse);
                }
                // Far away: the tour starts at the main gate, not at the player.
                if (start.key.startsWith('Kota')) expect(plan.start?.id, 'main-gate');
                // A round trip comes back to where the tour starts.
                if (roundTrip) {
                  expect(plan.finish, isNotNull);
                  expect(DirectionsService.distanceBetween(t.waypoints.last, plan.startPoint), lessThan(1));
                }
                // Interests matched where possible.
                if (interests.isNotEmpty && !plan.notes.interestsWidened) {
                  for (final s in plan.stops) {
                    expect(s.place.interests.any(interests.contains), isTrue, reason: '${s.place.id} matches none of $interests');
                  }
                }

                // Play it: arrive everywhere, Next after each stop.
                final run = TourRun.fromPreview(t, id: 'x', userId: 'u');
                expect(run.stopCount, ids.length);
                run.resume();
                var guard = 0;
                while (!run.ended && guard++ < 50) {
                  final target = run.current!;
                  run.addPosition(target.point);
                  run.arrived();
                  if (run.atStop) run.next();
                }
                expect(run.finished, isTrue);
                expect(run.visited, ids.toSet());
                expect(run.skipped, isEmpty);
                expect(run.toFirestore()['status'], 'completed');
                t.dispose();
              });
            }
          }
        }
      }
    }
  });

  group('situations', () {
    test('a closed place: on Sunday the museum and the library drop out, and the panel says so', () async {
      final t = preview(const TourSetup.custom(budget: TourBudget.halfDay), starts['campus centre']!, now: sunday10);
      await t.start();
      final ids = [for (final s in t.plan!.stops) s.place.id];
      expect(ids, isNot(contains('museum')));
      expect(ids, isNot(contains('library')));
      expect([for (final p in t.plan!.notes.closedNow) p.id], containsAll(['museum', 'library']));
      t.dispose();
    });

    test('a place closing before the player gets there is flagged', () async {
      // Monday 16:00: the aquarium closes at 16:30, too soon for a long tour.
      final t = preview(const TourSetup.custom(budget: TourBudget.halfDay), starts['main gate']!, now: DateTime.utc(2026, 12, 7, 8));
      await t.start();
      final plan = t.plan!;
      for (final s in plan.stops.where((s) => s.place.id == 'aquarium')) {
        final flagged = plan.notes.closedOnArrival.any((p) => p.id == 'aquarium');
        expect(flagged || s.arrival.isBefore(DateTime.utc(2026, 12, 7, 8, 30)), isTrue);
      }
      t.dispose();
    });

    test('offline: estimated times, straight paths, both said in the panel, and the tour still plays', () async {
      final offline = TourPlanner(fetchMatrix: (points, mode) async => TravelMatrix.estimate(points, mode, requestFailed: true));
      final t = preview(const TourSetup.custom(budget: TourBudget.hour1), starts['campus centre']!, using: offline, directions: FakeDirections(fail: true));
      await t.start();
      await Future<void>.delayed(const Duration(milliseconds: 320));
      expect(t.plan!.notes.offline, isTrue);
      expect(t.pathsOffline, isTrue);
      expect(t.path.length, t.waypoints.length, reason: 'straight legs');
      final run = TourRun.fromPreview(t, id: 'x', userId: 'u')..resume();
      expect(run.stopCount, greaterThan(0));
      // Re-ordering needs no network either.
      run.betterOrder(starts['main gate']!);
      t.dispose();
    });

    test('skip + re-plan: the stops ahead are re-ordered from where the player is', () async {
      final t = preview(const TourSetup.custom(budget: TourBudget.halfDay), starts['main gate']!);
      await t.start();
      final run = TourRun.fromPreview(t, id: 'x', userId: 'u')..resume();
      expect(run.stopCount, greaterThanOrEqualTo(4));
      final first = run.current!.locationId;
      run.skip();
      expect(run.skipped, {first});
      // The player wandered to the far side of campus meanwhile.
      final better = run.betterOrder(const RoutePoint(6.0395, 116.1265));
      if (better != null) {
        final before = run.orderOfAhead();
        run.applyOrder(better.order);
        expect(run.orderOfAhead().toSet(), before.toSet(), reason: 'the same stops, in another order');
        expect(better.savedMinutes, greaterThanOrEqualTo(1));
      }
      // The skipped stop stays behind.
      expect(run.orderOfAhead(), isNot(contains(first)));
      t.dispose();
    });

    test('pause + resume: saved mid-tour, restored paused, carries on to the end', () async {
      final t = preview(const TourSetup.custom(budget: TourBudget.hour2, roundTrip: true), starts['campus centre']!);
      await t.start();
      final run = TourRun.fromPreview(t, id: 'x', userId: 'u')..resume();
      run.arrived();
      run.addPosition(starts['campus centre']!);
      run.addPosition(const RoutePoint(6.0362, 116.1225));
      run.pause();
      expect(run.paused, isTrue);

      final saved = jsonDecode(jsonEncode(run.toJson())) as Map<String, Object?>;
      final back = TourRun.fromJson(saved)!;
      expect(back.paused, isTrue);
      expect(back.atStop, isTrue);
      expect(back.visited, run.visited);
      expect(back.distanceMeters, closeTo(run.distanceMeters, 1));
      back.resume();
      back.next();
      while (!back.ended) {
        back.arrived();
        if (back.atStop) back.next();
      }
      expect(back.finished, isTrue);
      expect(back.hasEnd, isTrue, reason: 'a round trip heads back to the start');
      t.dispose();
    });

    test('a guest: the record carries their (anonymous) id, in the fields the portal reads', () async {
      final t = preview(TourSetup.curated(const CampusTour(id: 'heritage-walk', nameEn: 'Heritage walk', descriptionEn: '', stopIds: ['mosque', 'museum', 'canselori'])), starts['campus centre']!);
      await t.start();
      final run = TourRun.fromPreview(t, id: 'rec1', userId: 'anon-guest-uid')..resume();
      run.arrived();
      run.next();
      run.skip();
      final doc = run.toFirestore();
      expect(doc['userId'], 'anon-guest-uid');
      expect(doc['tourId'], 'heritage-walk');
      expect(doc['plannedStopIds'], containsAll(['mosque', 'museum', 'canselori']));
      expect(doc['visitedStopIds'], hasLength(1));
      expect(doc['skippedStopIds'], hasLength(1));
      expect(doc['startedAt'], isA<Timestamp>());
      expect(doc['status'], 'in_progress');
      expect(doc['distanceMeters'], isA<int>());
      expect(doc.containsKey('id'), isFalse);
      // No account at all: nothing is loaded or written.
      expect(await TourRunStore.load(null), isNull);
      t.dispose();
    });

    test('a curated tour from far away is ordered from the entry point', () async {
      final t = preview(TourSetup.curated(const CampusTour(id: 'c', nameEn: 'C', descriptionEn: '', stopIds: ['sunset-beach', 'mosque', 'aquarium'])), starts['Kota Kinabalu city (10 km)']!);
      await t.start();
      expect(t.plan!.start?.id, 'main-gate');
      final run = TourRun.fromPreview(t, id: 'x', userId: 'u');
      expect(run.targets.first.kind, TourTargetKind.start);
      expect(run.stopCount, 3);
      t.dispose();
    });
  });
}
