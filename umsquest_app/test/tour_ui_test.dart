// Stage 4 display checks: every Campus Tours surface at 320 px with text at
// 1.3x and at 390 px with normal text, in light and dark mode, in English
// and Bahasa Melayu, with and without reduce motion.
//
// A layout that overflows fails the test (Flutter reports it as an error).
// With reduce motion on, nothing may still be animating once the surface
// has settled.
//
// Screenshots for a person to look at (real Roboto text; icons are drawn
// from their outlines by AppIcon):
//   flutter test test/tour_ui_test.dart --update-goldens --dart-define=TOUR_SHOTS=<folder>

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:umsquest_app/map/web_nav_target.dart';
import 'package:umsquest_app/models/campus_location.dart';
import 'package:umsquest_app/models/campus_quest.dart';
import 'package:umsquest_app/models/campus_tour.dart';
import 'package:umsquest_app/models/localized_text.dart';
import 'package:umsquest_app/screens/tours_screen.dart';
import 'package:umsquest_app/services/directions_service.dart';
import 'package:umsquest_app/services/theme_service.dart';
import 'package:umsquest_app/services/tour_planner.dart';
import 'package:umsquest_app/services/travel_matrix.dart';
import 'package:umsquest_app/theme/app_colors.dart';
import 'package:umsquest_app/widgets/game_nav_tile.dart';
import 'package:umsquest_app/map/map_pin_rules.dart';
import 'package:umsquest_app/widgets/closed_place_note.dart';
import 'package:umsquest_app/widgets/location_info_card.dart';
import 'package:umsquest_app/widgets/map_marker_art.dart';
import 'package:umsquest_app/widgets/quest_info_card.dart';
import 'package:umsquest_app/widgets/navigation_overlays.dart';
import 'package:umsquest_app/widgets/tour_builder_sheet.dart';
import 'package:umsquest_app/widgets/tour_preview_panel.dart';
import 'package:umsquest_app/widgets/tour_run_overlays.dart';
import 'package:umsquest_app/widgets/travel_mode_look.dart';

const shotsDir = String.fromEnvironment('TOUR_SHOTS');

// ---------------------------------------------------------------------------
// Fixtures
// ---------------------------------------------------------------------------

CampusLocation place(String id, String name, double lat, double lng,
        {String priority = 'recommended', int minutes = 15, List<String> interests = const [], String hours = '', bool entry = false, bool highlight = true}) =>
    CampusLocation(
      id: id,
      name: name,
      description: 'A place on campus worth the stop.',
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
      ms: {'name': '$name (BM)'},
    );

final locations = [
  place('gate', 'Main Gate', 6.0300, 116.1150, entry: true, highlight: false),
  place('mosque', 'Universiti Malaysia Sabah Mosque', 6.0367, 116.1196, priority: 'mustSee', interests: ['heritage']),
  place('library', 'Tun Mustapha Library', 6.0355, 116.1230, hours: 'Daily, 8:00 AM – 5:00 PM'),
  place('canselori', 'Canselori Building', 6.0340, 116.1215, priority: 'mustSee', minutes: 10),
  place('aquarium', 'Borneo Marine Aquarium and Museum', 6.0410, 116.1180, minutes: 25, hours: 'Mon – Fri, 9:00 AM – 4:30 PM'),
  place('beach', 'Sunset Beach', 6.0420, 116.1150, minutes: 20, hours: 'Sometimes, ask the guard'),
  place('museum', 'Heritage Gallery', 6.0375, 116.1255, hours: 'Sat, Sun: Closed'),
];

/// Hours that change through the year, as the portal saves them.
final hoursPlace = CampusLocation.fromFirestore('hours', {
  'name': 'Tun Mustapha Library',
  'description': 'The university library, open to visitors.',
  'latitude': 6.0355,
  'longitude': 116.1230,
  'category': 'academic',
  'status': 'active',
  'isActive': true,
  'touristHighlight': true,
  'address': 'Jalan UMS',
  'openingHours': 'Daily, 8:00 AM – 10:00 PM',
  'openingHoursLabel': 'Semester',
  'extraHours': [
    {'id': 'h1', 'label': 'Semester break', 'hours': 'Mon – Fri, 9:00 AM – 4:00 PM'},
    {'id': 'h2', 'label': 'Public holidays', 'hours': 'Closed'},
  ],
  'translations': {
    'ms': {
      'openingHoursLabel': 'Semester',
      'openingHours': 'Setiap hari, 8:00 pagi – 10:00 malam',
      'extraHours': [
        {'id': 'h1', 'label': 'Cuti semester', 'hours': 'Isnin – Jumaat, 9:00 pagi – 4:00 petang'},
        {'id': 'h2', 'label': 'Cuti umum'},
      ],
    },
  },
});

/// Closed until further notice, with a reason in both languages.
final closedPlace = CampusLocation.fromFirestore('closed', {
  'name': 'Chancellor Hall',
  'description': 'A gong-inspired hall used for convocation.',
  'latitude': 6.0365,
  'longitude': 116.1186,
  'category': 'landmark',
  'status': 'active',
  'isActive': true,
  'touristHighlight': true,
  'openingHours': 'Daily, 8:00 AM – 5:00 PM',
  'temporarilyClosed': true,
  'closureNote': 'Roof repairs until March 2027.',
  'translations': {'ms': {'closureNote': 'Kerja membaiki bumbung hingga Mac 2027.'}},
});

/// Closed, with a reopening day far ahead (so the test keeps working).
final closedWithDate = CampusLocation.fromFirestore('closed2', {
  'name': 'Universiti Malaysia Sabah Mosque',
  'description': 'The pink mosque.',
  'latitude': 6.0367,
  'longitude': 116.1196,
  'category': 'cultural',
  'status': 'active',
  'isActive': true,
  'temporarilyClosed': true,
  'reopensOn': '2099-03-01',
});

final quests = [
  CampusQuest.fromFirestore('q1', {
    'name': 'Photo at the dome',
    'description': 'Take a photo of the blue dome.',
    'locationId': 'mosque',
    'mode': 'photo',
    'xpReward': 50,
    'points': 20,
    'isActive': true,
    'status': 'active',
  }),
  CampusQuest.fromFirestore('q2', {
    'name': 'Mosque quiz',
    'description': 'Three questions.',
    'locationId': 'mosque',
    'mode': 'quiz',
    'xpReward': 40,
    'points': 10,
    'isActive': true,
    'status': 'active',
  }),
];

const origin = RoutePoint(6.0358, 116.1225);

/// Sunday 13 December 2026, 10:00 campus time: the gallery is closed.
final sunday10 = DateTime.utc(2026, 12, 13, 2);

class FakeDirections extends DirectionsService {
  FakeDirections({this.fail = false});
  final bool fail;

  @override
  Future<List<List<RoutePoint>?>?> legPaths(List<RoutePoint> points, TravelMode mode) async =>
      fail ? null : [for (var i = 0; i < points.length - 1; i++) [points[i], points[i + 1]]];
}

TourPreview makePreview(TourSetup setup, {bool offline = false, List<CampusLocation>? only}) => TourPreview(
      setup: setup,
      origin: origin,
      locations: only ?? locations,
      quests: quests,
      planner: TourPlanner(fetchMatrix: (points, mode) async => TravelMatrix.estimate(points, mode, requestFailed: offline)),
      directions: FakeDirections(fail: offline),
      now: sunday10,
    );

TourRun makeRun({bool atStop = false, int skip = 0, String? userId = 'u'}) {
  final targets = [
    for (final l in locations.skip(1).take(5)) TourTarget(kind: TourTargetKind.stop, locationId: l.id, lat: l.latitude, lng: l.longitude),
    TourTarget(kind: TourTargetKind.end, lat: origin.lat, lng: origin.lng),
  ];
  final run = TourRun(
    id: 'r',
    userId: userId,
    tourId: TourRun.customTourId,
    mode: TravelMode.walking,
    targets: targets,
    startedAt: DateTime(2026, 12, 13, 10),
    distanceMeters: 1840,
    activeSeconds: 47 * 60,
  );
  run.arrived();
  run.next();
  for (var i = 0; i < skip; i++) {
    run.skip();
  }
  if (atStop) run.arrived();
  return run;
}

// ---------------------------------------------------------------------------
// Harness
// ---------------------------------------------------------------------------

Future<void> loadRoboto() async {
  // flutter_tester sits in <flutter>/bin/cache/artifacts/engine/<platform>/.
  final artifacts = File(Platform.resolvedExecutable).parent.parent.parent;
  final dir = Directory('${artifacts.path}/material_fonts');
  final loader = FontLoader('Roboto');
  for (final name in ['roboto-regular', 'roboto-medium', 'roboto-bold', 'roboto-black']) {
    final file = File('${dir.path}/$name.ttf');
    if (file.existsSync()) loader.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
  }
  await loader.load();
}

class Variant {
  const Variant(this.width, this.scale, this.dark, this.lang, this.reduce);
  final double width;
  final double scale;
  final bool dark;
  final String lang;
  final bool reduce;

  String get name => '${width.toInt()}px@${scale}x ${dark ? 'dark' : 'light'} $lang${reduce ? ' reduce-motion' : ''}';
  String get file => '${width.toInt()}_${dark ? 'dark' : 'light'}_$lang';
}

final variants = [
  for (final size in const [(320.0, 1.3), (390.0, 1.0)])
    for (final dark in const [false, true])
      for (final lang in const ['en', 'ms'])
        for (final reduce in const [true, false]) Variant(size.$1, size.$2, dark, lang, reduce),
];

/// The map stand-in behind map overlays: a plain campus-green field.
Widget mapBackdrop(Widget child) => Builder(
      builder: (context) => ColoredBox(
        color: AppColors.of(context).isDark ? const Color(0xFF1E2B26) : const Color(0xFFDDEBDD),
        child: child,
      ),
    );

/// One surface: [build] makes the widget (or a launcher button, then
/// [open] taps it to show a sheet or moment).
class Surface {
  const Surface(this.id, this.build, {this.open = false, this.height = 640, this.keepsAnimating = false});
  final String id;
  final Future<Widget> Function(WidgetTester tester) build;
  final bool open;
  final double height;

  /// A spinner or progress that animates by design (never with reduce motion here).
  final bool keepsAnimating;
}

Widget launcher(Future<void> Function(BuildContext context) onTap) => Builder(
      builder: (context) => Center(
        child: TextButton(key: const Key('open'), onPressed: () => onTap(context), child: const Text('open')),
      ),
    );

final surfaces = <Surface>[
  Surface('dashboard_tile', (_) async => Builder(
        builder: (context) => Scaffold(
          backgroundColor: AppColors.of(context).scaffoldBackground,
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              GameNavTile(
                icon: Icons.route_rounded,
                tone: AppColors.brandGreen,
                title: tr('Campus Tours', 'Lawatan Kampus'),
                subtitle: tr('A walk or ride past the best of UMS, planned around your time.', 'Berjalan atau berbasikal melalui yang terbaik di UMS, dirancang mengikut masa anda.'),
                onTap: () {},
              ),
            ]),
          ),
        ),
      ), height: 300),
  Surface('tours_screen', (_) async => ToursScreen(
        debugData: (
          tours: [
            CampusTour.fromFirestore('t1', {
              'name': 'Heritage and faith walk',
              'description': 'The mosque, the gallery and the Canselori, with the stories behind them.',
              'theme': 'heritage',
              'stopIds': ['mosque', 'museum', 'canselori'],
              'translations': {'ms': {'name': 'Jalan warisan dan iman', 'description': 'Masjid, galeri dan Canselori, dengan kisah di sebaliknya.'}},
            }),
            CampusTour.fromFirestore('t2', {'name': 'Sea and sunset ride', 'theme': 'views', 'travelMode': 'cycling', 'stopIds': ['beach', 'aquarium']}),
          ],
          locations: locations,
          saved: makeRun()..pause(),
        ),
      )),
  Surface('builder_sheet', (_) async => launcher((context) => showTourBuilderSheet(context)), open: true, height: 800),
  Surface('preview_custom', (tester) async {
    final preview = makePreview(const TourSetup.custom(budget: TourBudget.hour2, interests: {'heritage'}, roundTrip: true));
    await preview.start();
    return mapBackdrop(Stack(children: [Positioned(left: 0, right: 0, bottom: 0, child: TourPreviewPanel(preview: preview, onStart: () {}, onCancel: () {}))]));
  }, height: 760),
  Surface('preview_hours', (tester) async {
    final preview = makePreview(const TourSetup.custom(budget: TourBudget.hour2), only: [hoursPlace, locations[3]]);
    await preview.start();
    return mapBackdrop(Stack(children: [Positioned(left: 0, right: 0, bottom: 0, child: TourPreviewPanel(preview: preview, onStart: () {}, onCancel: () {}))]));
  }, height: 760),
  Surface('location_card_hours', (_) async => mapBackdrop(Align(
        alignment: Alignment.bottomCenter,
        child: LocationInfoCard(location: hoursPlace, onNavigate: () {}),
      )), height: 700),
  Surface('location_card_closed', (_) async => mapBackdrop(Align(
        alignment: Alignment.bottomCenter,
        child: LocationInfoCard(location: closedPlace, onNavigate: () {}),
      )), height: 700),
  Surface('location_card_closed_until', (_) async => mapBackdrop(Align(
        alignment: Alignment.bottomCenter,
        child: LocationInfoCard(location: closedWithDate, onNavigate: () {}),
      )), height: 700),
  Surface('quest_card_closed', (_) async => mapBackdrop(Align(
        alignment: Alignment.bottomCenter,
        child: QuestInfoCard(quest: quests[0], onNavigate: () {}, closedPlace: closedPlace),
      )), height: 700),
  Surface('preview_closed_left_out', (tester) async {
    final preview = makePreview(const TourSetup.custom(budget: TourBudget.hour2), only: [closedPlace, locations[3]]);
    await preview.start();
    expect(preview.plan!.stops.map((s) => s.place.id), ['canselori']);
    expect(preview.plan!.notes.closedNow.map((p) => p.id), ['closed']);
    return mapBackdrop(Stack(children: [Positioned(left: 0, right: 0, bottom: 0, child: TourPreviewPanel(preview: preview, onStart: () {}, onCancel: () {}))]));
  }, height: 760),
  Surface('preview_offline_removed', (tester) async {
    final preview = makePreview(const TourSetup.custom(budget: TourBudget.halfDay, mode: TravelMode.cycling), offline: true);
    await preview.start();
    final first = preview.plan!.stops.firstWhere(preview.canRemove);
    preview.remove(first.place.id);
    return mapBackdrop(Stack(children: [Positioned(left: 0, right: 0, bottom: 0, child: TourPreviewPanel(preview: preview, onStart: () {}, onCancel: () {}))]));
  }, height: 760),
  Surface('preview_empty', (tester) async {
    final preview = makePreview(const TourSetup.custom(budget: TourBudget.min30, interests: {'nature'}), only: [locations[4]]);
    await preview.start();
    return mapBackdrop(Stack(children: [Positioned(left: 0, right: 0, bottom: 0, child: TourPreviewPanel(preview: preview, onStart: () {}, onCancel: () {}))]));
  }),
  Surface('navigating_tour_bar', (_) async {
    final run = makeRun();
    return mapBackdrop(SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            NavigationBanner(title: tr('Head to ${locations[2].name}', 'Menuju ke ${locations[2].name}'), subtitle: '450 m • 6 min', modeIcon: TravelMode.walking.icon, onClose: () {}),
            const SizedBox(height: 8),
            TourBar(run: run, locations: locations, onSkip: () {}, onPause: () {}),
          ],
        ),
      ),
    ));
  }, height: 400),
  Surface('stop_card', (_) async {
    final run = makeRun(atStop: true);
    return mapBackdrop(Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: TourStopCard(run: run, locations: locations, quests: const [], onDoQuest: () {}, onNext: () {}, onPause: () {}),
      ),
    ));
  }),
  Surface('stop_card_quests_last', (_) async {
    final run = makeRun(skip: 3)..arrived();
    final mosqueRun = run;
    return mapBackdrop(Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: TourStopCard(run: mosqueRun, locations: locations, quests: quests, onDoQuest: () {}, onNext: () {}, onPause: () {}),
      ),
    ));
  }),
  Surface('resume_button', (_) async => mapBackdrop(SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Align(alignment: Alignment.topLeft, child: MapResumeTourButton(run: makeRun()..pause(), onPressed: () {})),
        ),
      )), height: 300),
  Surface('paused_sheet', (_) async => launcher((context) => showTourPausedSheet(context, makeRun()..pause(), locations)), open: true),
  Surface('reorder_sheet', (_) async => launcher((context) => askTourReorder(context, names: [for (final l in locations.skip(1).take(4)) l.name], savedMinutes: 7)), open: true),
  Surface('discovery_tour_stop', (_) async {
    final run = makeRun(atStop: true);
    final target = WebNavTarget.forLocation(locations[2], const []);
    return buildWebDiscoveryOverlay(WebDiscovery(target, true), onPrimary: () {}, onContinue: () {}, tourRun: run, onDoQuest: () {});
  }),
  Surface('finish_moment', (_) async {
    final run = makeRun(userId: null, skip: 1);
    while (!run.ended) {
      run.arrived();
      if (run.atStop) run.next();
    }
    return launcher((context) => celebrateTourEnd(context, run, isStudent: false));
  }, open: true),
];

void main() {
  late ThemeService themeService;

  testWidgets('a closed place\'s pin is drawn (grey, construction badge)', (tester) async {
    final bytes = await tester.runAsync(() => createPinImage(icon: Icons.mosque, style: PinStyle.closed, pixelRatio: 3));
    expect(bytes, isNotNull);
    expect(bytes!.length, greaterThan(1000));
    if (shotsDir.isNotEmpty) File('$shotsDir/pin_closed.png').writeAsBytesSync(bytes);
    final open = await tester.runAsync(() => createPinImage(icon: Icons.mosque, style: PinStyle.explore, pixelRatio: 3));
    if (shotsDir.isNotEmpty) File('$shotsDir/pin_open.png').writeAsBytesSync(open!);
  });

  test('opening hours: every line, in the app\'s language, English where there is no Malay', () {
    List<String> lines(CampusLocation l) => [for (final h in l.hoursLines) h.label.isEmpty ? h.hours : '${h.label}: ${h.hours}'];
    AppLanguage.apply('en');
    expect(lines(hoursPlace), ['Semester: Daily, 8:00 AM – 10:00 PM', 'Semester break: Mon – Fri, 9:00 AM – 4:00 PM', 'Public holidays: Closed']);
    expect(lines(locations[2]), ['Daily, 8:00 AM – 5:00 PM']);
    expect(lines(locations[3]), isEmpty);
    AppLanguage.apply('ms');
    expect(lines(hoursPlace), ['Semester: Setiap hari, 8:00 pagi – 10:00 malam', 'Cuti semester: Isnin – Jumaat, 9:00 pagi – 4:00 petang', 'Cuti umum: Closed']);
    AppLanguage.apply('en');
    expect(closedPlace.temporarilyClosed && !locations[2].temporarilyClosed, isTrue);
    expect(closedPlace.closureNote, 'Roof repairs until March 2027.');
    AppLanguage.apply('ms');
    expect(closedPlace.closureNote, 'Kerja membaiki bumbung hingga Mac 2027.');
    AppLanguage.apply('en');
    // A reopening day: closed until midnight starting it, campus time (UTC+8).
    final dated = CampusLocation.fromFirestore('d', {'name': 'Hall', 'temporarilyClosed': true, 'reopensOn': '2027-03-01'});
    expect(dated.reopensAt, DateTime.utc(2027, 2, 28, 16));
    expect(dated.isClosedAt(DateTime.utc(2027, 2, 28, 15, 59)), isTrue);
    expect(dated.isClosedAt(DateTime.utc(2027, 2, 28, 16)), isFalse);
    expect(CampusLocation.fromFirestore('x', {'temporarilyClosed': true, 'reopensOn': 'soon'}).reopensOn, isNull);
    expect(CampusLocation.fromFirestore('x', {'temporarilyClosed': false, 'reopensOn': '2099-01-01'}).isClosedNow, isFalse);
    // The notice.
    expect(closedPlaceText(closedPlace), 'Closed for now: Roof repairs until March 2027.');
    expect(closedPlaceText(closedWithDate), 'Closed for now. Reopens 1 March 2099.');
    expect(closedPlaceText(CampusLocation.fromFirestore('n', {'name': 'Hall', 'temporarilyClosed': true})), 'Closed for now, until further notice.');
    expect(closedPlaceText(closedPlace, named: true), 'Chancellor Hall is closed for now: Roof repairs until March 2027.');
    AppLanguage.apply('ms');
    expect(closedPlaceText(closedWithDate), 'Ditutup buat sementara. Dibuka semula 1 Mac 2099.');
    AppLanguage.apply('en');
    // Pins and quest cards.
    expect(pinStyleForPlace(closedPlace, quests), PinStyle.closed);
    expect(pinStyleForPlace(locations[1], quests), PinStyle.quest);
    expect(closedPlaceFor(quests[0], [locations[1], closedPlace]), isNull); // the mosque is open
    final closedMosque = CampusLocation.fromFirestore('mosque', {'name': 'UMS Mosque', 'temporarilyClosed': true});
    expect(closedPlaceFor(quests[0], [locations[2], closedMosque]), closedMosque); // linked by locationId
    // Damaged data is skipped, not a crash.
    expect(LocationHours.listFrom('x'), isEmpty);
    expect(LocationHours.listFrom([null, 3, {'label': 'No hours'}]), isEmpty);
  });

  setUpAll(() async {
    TourRunStore.disabled = true;
    SharedPreferences.setMockInitialValues({});
    await loadRoboto();
  });

  for (final surface in surfaces) {
    group(surface.id, () {
      for (final v in variants) {
        testWidgets(v.name, (tester) async {
          AppLanguage.apply(v.lang);
          SharedPreferences.setMockInitialValues({'dark_mode_enabled': v.dark});
          themeService = ThemeService();
          await themeService.setDarkMode(v.dark);
          tester.view.physicalSize = Size(v.width, surface.height) * 2;
          tester.view.devicePixelRatio = 2;
          addTearDown(tester.view.reset);

          final child = await surface.build(tester);
          await tester.pumpWidget(
            ChangeNotifierProvider<ThemeService>.value(
              value: themeService,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: ThemeData(colorSchemeSeed: AppColors.brandGreen, brightness: Brightness.light, scaffoldBackgroundColor: const Color(0xFFF1FAF5), useMaterial3: true),
                darkTheme: ThemeData(colorSchemeSeed: AppColors.brandGreen, brightness: Brightness.dark, scaffoldBackgroundColor: const Color(0xFF10201A), useMaterial3: true),
                themeMode: v.dark ? ThemeMode.dark : ThemeMode.light,
                builder: (context, app) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(v.scale), disableAnimations: v.reduce),
                  child: app!,
                ),
                home: Scaffold(body: child),
              ),
            ),
          );
          // Paths and pills arrive after a short wait.
          await tester.pump(const Duration(milliseconds: 400));
          if (surface.open) {
            await tester.tap(find.byKey(const Key('open')));
          }
          for (var i = 0; i < 30; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }

          if (v.reduce && !surface.keepsAnimating) {
            expect(tester.binding.hasScheduledFrame, isFalse, reason: 'still animating with reduce motion on');
          }

          if (shotsDir.isNotEmpty && v.reduce) {
            await expectLater(
              find.byType(MaterialApp),
              matchesGoldenFile(Uri.file('$shotsDir/${surface.id}_${v.file}.png')),
            );
          }

          // Let anything still running (confetti, the one-off shine) finish.
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 5));
        });
      }
    });
  }
}
