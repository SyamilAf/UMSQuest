import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:umsquest_app/models/campus_location.dart';
import 'package:umsquest_app/models/campus_tour.dart';
import 'package:umsquest_app/services/directions_service.dart';
import 'package:umsquest_app/services/tour_planner.dart';
import 'package:umsquest_app/services/tour_preview.dart';
import 'package:umsquest_app/services/tour_run.dart';
import 'package:umsquest_app/services/travel_matrix.dart';

const _lat0 = 6.0353;
const _lng0 = 116.1199;
const _mPerDegLat = 111320.0;
final _mPerDegLng = 111320.0 * math.cos(_lat0 * math.pi / 180);

RoutePoint p(double eastM, double northM) => RoutePoint(_lat0 + northM / _mPerDegLat, _lng0 + eastM / _mPerDegLng);

TourTarget stop(String id, double east, double north) {
  final at = p(east, north);
  return TourTarget(kind: TourTargetKind.stop, locationId: id, lat: at.lat, lng: at.lng);
}

TourRun run(List<TourTarget> targets, {bool lastStopFixed = false}) => TourRun(
      id: 'r1',
      userId: 'u1',
      tourId: TourRun.customTourId,
      mode: TravelMode.walking,
      targets: targets,
      startedAt: DateTime(2026, 12, 8, 10),
      lastStopFixed: lastStopFixed,
    );

CampusLocation location(String id, double east, double north) {
  final at = p(east, north);
  return CampusLocation(
    id: id,
    name: 'Place $id',
    description: '',
    latitude: at.lat,
    longitude: at.lng,
    type: 'landmark',
    category: 'landmark',
    touristHighlight: true,
    visitMinutes: 10,
  );
}

List<String?> ids(TourRun r) => [for (final t in r.targets) t.locationId];

void main() {
  setUpAll(() => TourRunStore.disabled = true);

  group('steps', () {
    test('visit, next, skip and finish', () {
      final r = run([stop('a', 100, 0), stop('b', 200, 0), stop('c', 300, 0)])..resume();
      expect(r.stopNumber, 1);
      expect(r.stopCount, 3);
      r.arrived();
      expect(r.atStop, isTrue);
      expect(r.visited, {'a'});
      r.next();
      expect(r.stopNumber, 2);
      r.skip();
      expect(r.skipped, {'b'});
      expect(r.stopNumber, 3);
      expect(r.onLastStop, isTrue);
      expect(r.stopsDone, 2);
      r.arrived();
      r.next();
      expect(r.ended, isTrue);
      expect(r.finished, isTrue);
      expect(r.completedAt, isNotNull);
    });

    test('every stop skipped: ended, not finished (no badge)', () {
      final r = run([stop('a', 100, 0), stop('b', 200, 0)])..resume();
      r.skip();
      r.skip();
      expect(r.ended, isTrue);
      expect(r.finished, isFalse);
      expect(r.status, 'abandoned');
    });

    test('the tour start passes on; the end finishes', () {
      final start = p(0, 500);
      final end = p(0, 0);
      final r = run([
        TourTarget(kind: TourTargetKind.start, locationId: 'gate', lat: start.lat, lng: start.lng),
        stop('a', 100, 0),
        TourTarget(kind: TourTargetKind.end, lat: end.lat, lng: end.lng),
      ])..resume();
      r.arrived();
      expect(r.current?.locationId, 'a');
      expect(r.atStop, isFalse);
      r.arrived();
      expect(r.onLastStop, isTrue);
      expect(r.hasEnd, isTrue);
      r.next();
      expect(r.current?.kind, TourTargetKind.end);
      expect(r.ended, isFalse);
      r.arrived();
      expect(r.finished, isTrue);
    });

    test('distance counts real steps, not standing still or GPS jumps', () {
      final r = run([stop('a', 100, 0)])..resume();
      r.addPosition(p(0, 0));
      r.addPosition(p(1, 0)); // under 3 m: nothing
      r.addPosition(p(50, 0));
      r.addPosition(p(1000, 0)); // a jump: starts afresh
      r.addPosition(p(1100, 0));
      expect(r.distanceMeters, closeTo(150, 2));
      r.pause();
      r.addPosition(p(1300, 0));
      expect(r.distanceMeters, closeTo(150, 2), reason: 'nothing counts while paused');
    });
  });

  group('re-ordering', () {
    test('movesAtMostOne', () {
      expect(TourRun.movesAtMostOne(['a', 'b', 'c'], ['a', 'b', 'c']), isTrue);
      expect(TourRun.movesAtMostOne(['a', 'b', 'c'], ['b', 'a', 'c']), isTrue);
      expect(TourRun.movesAtMostOne(['a', 'b', 'c', 'd'], ['b', 'c', 'd', 'a']), isTrue);
      expect(TourRun.movesAtMostOne(['a', 'b', 'c', 'd'], ['b', 'a', 'd', 'c']), isFalse);
    });

    test('a quicker order from where the player is, applied to the stops ahead', () {
      // Planned a > b > c > d along a line, but the player is now past d.
      final r = run([stop('a', 100, 0), stop('b', 200, 0), stop('c', 300, 0), stop('d', 400, 0)])..resume();
      final better = r.betterOrder(p(450, 0));
      expect(better, isNotNull);
      expect([for (final t in better!.order) t.locationId], ['d', 'c', 'b', 'a']);
      expect(better.savedMinutes, greaterThan(0));
      expect(TourRun.movesAtMostOne(r.orderOfAhead(), [for (final t in better.order) t.locationId]), isFalse);
      r.applyOrder(better.order);
      expect(ids(r), ['d', 'c', 'b', 'a']);
    });

    test('nothing to change when the order is already the quickest', () {
      final r = run([stop('a', 100, 0), stop('b', 200, 0), stop('c', 300, 0)])..resume();
      expect(r.betterOrder(p(0, 0)), isNull);
    });

    test('at a stop, only the stops after it move; a fixed last stop stays last', () {
      final r = run([stop('a', 100, 0), stop('b', 200, 0), stop('c', 300, 0), stop('d', 400, 0), stop('e', 0, 0)], lastStopFixed: true)
        ..resume()
        ..arrived();
      final better = r.betterOrder(p(450, 0));
      expect(better, isNotNull);
      r.applyOrder(better!.order);
      expect(ids(r).first, 'a');
      expect(ids(r).last, 'e');
      expect(ids(r).sublist(1, 4), ['d', 'c', 'b']);
    });
  });

  group('saving', () {
    test('round-trips through JSON, coming back paused', () {
      final r = run([stop('a', 100, 0), stop('b', 200, 0)])
        ..resume()
        ..arrived()
        ..distanceMeters = 321;
      final back = TourRun.fromJson(Map<String, Object?>.from(jsonDecode(jsonEncode(r.toJson())) as Map))!;
      expect(back.id, 'r1');
      expect(back.userId, 'u1');
      expect(ids(back), ['a', 'b']);
      expect(back.visited, {'a'});
      expect(back.atStop, isTrue);
      expect(back.paused, isTrue);
      expect(back.distanceMeters, 321);
      expect(back.startedAt, r.startedAt);
    });

    test('broken data is ignored', () {
      expect(TourRun.fromJson({'id': 'x'}), isNull);
      expect(TourRun.fromJson({'id': 'x', 'targets': 'nope', 'startedAt': 1}), isNull);
    });
  });

  group('from a preview', () {
    final planner = TourPlanner(fetchMatrix: (points, mode) async => TravelMatrix.estimate(points, mode));
    final locations = [location('a', 100, 0), location('b', 200, 0), location('c', 300, 0)];

    test('a round trip ends back where the player was', () async {
      final preview = TourPreview(
        setup: const TourSetup.custom(budget: TourBudget.hour2, roundTrip: true),
        origin: p(0, 0),
        locations: locations,
        quests: const [],
        planner: planner,
        now: DateTime.utc(2026, 12, 7, 2),
      );
      await preview.start();
      final r = TourRun.fromPreview(preview, id: 'x', userId: 'u');
      expect(r.tourId, TourRun.customTourId);
      expect(r.stops.map((t) => t.locationId), ['a', 'b', 'c']);
      expect(r.targets.last.kind, TourTargetKind.end);
      expect(r.targets.last.locationId, isNull);
      preview.dispose();
    });

    test('a curated tour keeps its id and a fixed last stop', () async {
      const tour = CampusTour(id: 'seaside', nameEn: 'Seaside', descriptionEn: '', stopIds: ['a', 'b', 'c'], endLocationId: 'a');
      final preview = TourPreview(
        setup: TourSetup.curated(tour),
        origin: p(0, 0),
        locations: locations,
        quests: const [],
        planner: planner,
        now: DateTime.utc(2026, 12, 7, 2),
      );
      await preview.start();
      final r = TourRun.fromPreview(preview, id: 'x', userId: 'u');
      expect(r.tourId, 'seaside');
      expect(r.title, 'Seaside');
      expect(r.stops.last.locationId, 'a');
      expect(r.lastStopFixed, isTrue);
      expect(r.hasEnd, isFalse);
      preview.dispose();
    });
  });
}
