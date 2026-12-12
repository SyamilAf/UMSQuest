import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:umsquest_app/models/campus_location.dart';
import 'package:umsquest_app/models/campus_tour.dart';
import 'package:umsquest_app/services/directions_service.dart';
import 'package:umsquest_app/services/tour_planner.dart';
import 'package:umsquest_app/services/tour_preview.dart';
import 'package:umsquest_app/services/travel_matrix.dart';

// Places on a metre grid around the campus centre, as in tour_planner_test.
const _lat0 = 6.0353;
const _lng0 = 116.1199;
const _mPerDegLat = 111320.0;
final _mPerDegLng = 111320.0 * math.cos(_lat0 * math.pi / 180);

RoutePoint p(double eastM, double northM) => RoutePoint(_lat0 + northM / _mPerDegLat, _lng0 + eastM / _mPerDegLng);

CampusLocation location(
  String id,
  double east,
  double north, {
  bool highlight = true,
  String status = 'active',
}) {
  final at = p(east, north);
  return CampusLocation(
    id: id,
    name: 'Place $id',
    description: '',
    latitude: at.lat,
    longitude: at.lng,
    type: 'landmark',
    category: 'landmark',
    status: status,
    touristHighlight: highlight,
    visitMinutes: 10,
  );
}

/// Monday 7 December 2026, 10:00 campus time.
final monday10 = DateTime.utc(2026, 12, 7, 2);

final planner = TourPlanner(fetchMatrix: (points, mode) async => TravelMatrix.estimate(points, mode));

/// Answers every leg with a path through a point 10 m north of its middle,
/// or fails (null) like a Directions request without internet.
class FakeDirections extends DirectionsService {
  FakeDirections({this.fail = false});
  final bool fail;
  int requests = 0;

  @override
  Future<List<List<RoutePoint>?>?> legPaths(List<RoutePoint> points, TravelMode mode) async {
    requests++;
    if (fail) return null;
    return [
      for (var i = 0; i < points.length - 1; i++)
        [
          points[i],
          RoutePoint((points[i].lat + points[i + 1].lat) / 2 + 10 / _mPerDegLat, (points[i].lng + points[i + 1].lng) / 2),
          points[i + 1],
        ],
    ];
  }
}

final places = [
  location('a', 100, 0),
  location('b', 200, 0),
  location('c', 300, 0),
  location('hidden', 150, 0, status: 'draft'),
  location('plain', 250, 0, highlight: false),
];

TourPreview preview({TourSetup? setup, FakeDirections? directions, List<CampusLocation>? locations}) => TourPreview(
      setup: setup ?? const TourSetup.custom(budget: TourBudget.hour2),
      origin: p(0, 0),
      locations: locations ?? places,
      quests: const [],
      planner: planner,
      directions: directions ?? FakeDirections(),
      now: monday10,
    );

List<String> stopIds(TourPreview t) => [for (final s in t.plan!.stops) s.place.id];

Future<void> pathsArrive() => Future<void>.delayed(const Duration(milliseconds: 320));

void main() {
  group('TourPreview', () {
    test('plans published highlights only, numbered in order', () async {
      final t = preview();
      expect(t.loading, isTrue);
      await t.start();
      expect(t.loading, isFalse);
      expect(stopIds(t), ['a', 'b', 'c']);
      expect([for (final m in t.markers) m.label], ['1', '2', '3']);
      expect(t.firstDestination?.id, 'a');
      t.dispose();
    });

    test('removing a stop re-plans at once; Put back restores it and reframes', () async {
      final t = preview();
      await t.start();
      final fit = t.fitVersion;
      t.remove('b');
      expect(stopIds(t), ['a', 'c']);
      expect(t.removedCount, 1);
      expect(t.fitVersion, fit, reason: 'a removal keeps the camera where it is');
      t.putBack();
      expect(stopIds(t), ['a', 'b', 'c']);
      expect(t.removedCount, 0);
      expect(t.fitVersion, fit + 1);
      t.dispose();
    });

    test('removing every stop says so', () async {
      final t = preview();
      await t.start();
      for (final id in ['a', 'b', 'c']) {
        t.remove(id);
      }
      expect(t.isEmpty, isTrue);
      expect(t.emptyReason, 'You removed every stop.');
      expect(t.firstDestination, isNull);
      t.dispose();
    });

    test('no highlights: nothing to plan, and why', () async {
      final t = preview(locations: [location('plain', 100, 0, highlight: false)]);
      await t.start();
      expect(t.isEmpty, isTrue);
      expect(t.emptyReason, 'No places have been picked for tours yet.');
      t.dispose();
    });

    test('the path is straight at first, then follows the legs from one request', () async {
      final directions = FakeDirections();
      final t = preview(directions: directions);
      await t.start();
      // Player, a, b, c: three legs, drawn straight until the paths arrive.
      expect(t.waypoints.length, 4);
      expect(t.path.length, 4);
      await pathsArrive();
      expect(directions.requests, 1);
      expect(t.path.length, 7, reason: 'each leg gains its middle point');
      expect(t.pathsOffline, isFalse);

      // Removing b keeps a's known leg and asks only for a > c.
      t.remove('b');
      expect(t.path.length, 4, reason: 'a > c is straight until it arrives');
      await pathsArrive();
      expect(directions.requests, 2);
      expect(t.path.length, 5);
      t.dispose();
    });

    test('without internet the legs stay straight and the panel can say so', () async {
      final directions = FakeDirections(fail: true);
      final t = preview(directions: directions);
      await t.start();
      await pathsArrive();
      expect(t.pathsOffline, isTrue);
      expect(t.path.length, 4);
      // No new request after a failure.
      t.remove('b');
      await pathsArrive();
      expect(directions.requests, 1);
      t.dispose();
    });

    test('bounds hold the player and every stop', () async {
      final t = preview();
      await t.start();
      final (sw, ne) = t.bounds;
      for (final point in [p(0, 0), for (final m in t.markers) m.at]) {
        expect(point.lat, inInclusiveRange(sw.lat, ne.lat));
        expect(point.lng, inInclusiveRange(sw.lng, ne.lng));
      }
      t.dispose();
    });

    test('a curated tour keeps its listed, published stops and its fixed start', () async {
      const tour = CampusTour(
        id: 't',
        nameEn: 'Seaside',
        descriptionEn: '',
        stopIds: ['c', 'a', 'hidden', 'plain'],
        startLocationId: 'c',
      );
      final t = preview(setup: TourSetup.curated(tour));
      await t.start();
      expect(stopIds(t).toSet(), {'a', 'c'});
      expect(t.firstDestination?.id, 'c');
      final start = t.plan!.stops.firstWhere((s) => s.place.id == 'c');
      final other = t.plan!.stops.firstWhere((s) => s.place.id == 'a');
      expect(t.canRemove(start), isFalse);
      expect(t.canRemove(other), isTrue);
      t.dispose();
    });

    test('a round trip ends back at the player', () async {
      final t = preview(setup: const TourSetup.custom(budget: TourBudget.hour2, roundTrip: true));
      await t.start();
      final points = t.waypoints;
      expect(DirectionsService.distanceBetween(points.last, p(0, 0)), lessThan(1));
      t.dispose();
    });
  });

  group('DirectionsService.parseLegPaths', () {
    final a = p(0, 0), b = p(200, 0), c = p(200, 200);
    Map<String, dynamic> step(List<RoutePoint> pts) => {
          'geometry': {
            'coordinates': [
              for (final q in pts) [q.lng, q.lat],
            ],
          },
        };

    test('each leg runs door to door along its steps', () {
      final mid = p(100, 5), mid2 = p(205, 100);
      final legs = DirectionsService.parseLegPaths({
        'code': 'Ok',
        'routes': [
          {
            'legs': [
              {
                'distance': 210,
                'steps': [
                  step([p(0, 2), mid]),
                  step([mid, p(198, 2)]),
                ],
              },
              {
                'distance': 210,
                'steps': [
                  step([p(198, 2), mid2, p(200, 198)]),
                ],
              },
            ],
          },
        ],
      }, [a, b, c], TravelMode.walking)!;
      expect(legs.length, 2);
      expect(legs[0]!.first, same(a));
      expect(legs[0]!.last, same(b));
      expect(legs[0]!.length, 5, reason: 'the shared step point appears once');
      expect(legs[1]!.first, same(b));
      expect(legs[1]!.last, same(c));
    });

    test('a leg with a long detour is drawn straight (null)', () {
      final legs = DirectionsService.parseLegPaths({
        'code': 'Ok',
        'routes': [
          {
            'legs': [
              {
                'distance': 3000,
                'steps': [
                  step([p(0, 2), p(100, 900), p(198, 2)]),
                ],
              },
            ],
          },
        ],
      }, [a, b], TravelMode.walking)!;
      expect(legs, [null]);
    });

    test('no route: every leg straight; a broken answer: unusable', () {
      expect(DirectionsService.parseLegPaths({'code': 'NoRoute'}, [a, b, c], TravelMode.walking), [null, null]);
      expect(DirectionsService.parseLegPaths({'code': 'InvalidInput'}, [a, b, c], TravelMode.walking), isNull);
      expect(
        DirectionsService.parseLegPaths({
          'code': 'Ok',
          'routes': [
            {'legs': <Object>[]},
          ],
        }, [a, b, c], TravelMode.walking),
        isNull,
      );
    });
  });

  group('CampusTour.fromFirestore', () {
    test('reads the portal document with safe defaults', () {
      final tour = CampusTour.fromFirestore('t1', {
        'name': '  ',
        'stopIds': ['a', 'b', 'a', '', 7],
        'theme': 'nonsense',
        'travelMode': 'cycling',
        'startLocationId': '',
        'endLocationId': 'b',
        'displayOrder': 2,
      });
      expect(tour.nameEn, 'Campus tour');
      expect(tour.stopIds, ['a', 'b']);
      expect(tour.theme, 'highlights');
      expect(tour.travelMode, TravelMode.cycling);
      expect(tour.startLocationId, isNull);
      expect(tour.endLocationId, 'b');
      expect(tour.displayOrder, 2);
    });

    test('keeps a known interest theme and walking by default', () {
      final tour = CampusTour.fromFirestore('t2', {'name': 'Green', 'theme': 'nature', 'stopIds': ['a']});
      expect(tour.theme, 'nature');
      expect(tour.interest, TourInterest.nature);
      expect(tour.travelMode, TravelMode.walking);
    });
  });
}
