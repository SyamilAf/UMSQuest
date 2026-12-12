import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart' as geo;
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../config/mapbox_config.dart';
import '../map/map_pin_rules.dart';
import '../map/mapbox_points.dart';
import '../models/campus_location.dart';
import '../models/campus_quest.dart';
import '../models/localized_text.dart';
import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../services/campus_paths_service.dart';
import '../services/locations_service.dart';
import '../services/navigation_rules.dart';
import '../services/quest_progress_service.dart';
import '../services/directions_service.dart';
import '../services/discovery_service.dart';
import '../services/language_service.dart';
import '../services/quests_service.dart';
import '../services/route_options.dart';
import '../services/shortcut_routes.dart';
import '../services/theme_service.dart';
import '../services/travel_mode_prefs.dart';
import '../theme/app_colors.dart';
import '../widgets/location_info_card.dart';
import '../widgets/map_marker_art.dart';
import '../widgets/map_overlays.dart';
import '../widgets/navigation_overlays.dart';
import '../widgets/quest_info_card.dart';
import '../widgets/quest_marker.dart';
import '../widgets/route_preview_sheet.dart';
import '../widgets/tour_preview_panel.dart';
import '../widgets/tour_run_overlays.dart';
import '../utils/friendly_error.dart';
import 'tours_screen.dart';
import '../widgets/app_icon.dart';

/// STAGE 1 through 6 of the UMSQuest campus map.
///
/// Stage 1 (done): real Mapbox map, centered on UMS, pan/zoom/rotate/tilt,
/// recenter button.
/// Stage 2 (done): custom UMSQuest visual style.
/// Stage 3 (done): building/landmark markers with tap-to-view info cards.
/// Stage 4 (done): quest markers -- 4 categories x 4 states, with a
/// quest-specific info card and a pulsing halo for "available" quests.
/// Stage 5 (done): a custom UMSQuest-style player marker (a green circle
/// with a directional wedge, replacing Mapbox's default blue puck),
/// continuously updated from a live GPS stream, plus a 2D/3D camera toggle.
/// Stage 6: landmarks and quests are now read live from
/// Firestore (separate `locations` and `quests` collections) via
/// LocationsService/QuestsService, instead of local hardcoded lists. This
/// screen is a pure consumer -- it never writes to either collection.
/// Content management (adding/editing/removing locations and quests) is
/// owned entirely by the admin web app planned for later, via the same
/// role-gated Firestore rules; nothing about that needs to change here when
/// that admin app is built.
///
/// Landmarks and quests use separate PointAnnotationManagers on purpose --
/// per the brief's layered map architecture, this makes it possible to
/// show/hide one type without touching the other in a later stage.
///
/// Location Management (admin portal): only published locations are shown,
/// each with a category icon, and the info card now carries the location's
/// photo, opening hours, tags and the quests that take place there.
///
/// Game-style markers (map_marker_art.dart): every place is a large map pin
/// with its category icon. A place with quests carries them on its own pin
/// (gold with "!" when one can be played, purple for special quests, a gold
/// check when all are done, a lock when all are locked) instead of a second
/// pin on top of it; tapping it opens the location card, where the player
/// can explore the place or open one of its challenges. Quests that aren't
/// at any listed place keep their own pin.
///
/// Navigation: "Navigate" on a place or quest card draws a walking route
/// (Mapbox walking directions, or a straight line where Mapbox has no path)
/// and switches to a tilted 2.5D follow view with the player as a game
/// piece. A banner shows the way, distance and time; near the place a card
/// offers its quests, and arriving plays a "Location Discovered!" scene.
/// Every other pin stays on the map throughout.
///
/// Still NOT in scope yet: spoken turn-by-turn directions, and campus
/// footpaths that Mapbox doesn't know (planned: admin-drawn paths).
class CampusMapScreen extends StatefulWidget {
  const CampusMapScreen({super.key, this.focusLocationId, this.tour});

  /// Opens with the map centred on this location and its info card shown
  /// (e.g. from a "New location" notification).
  final String? focusLocationId;

  /// Opens with this tour's preview (Campus Tours on the dashboard).
  final TourSetup? tour;

  @override
  State<CampusMapScreen> createState() => _CampusMapScreenState();
}

class _CampusMapScreenState extends State<CampusMapScreen>
    implements OnPointAnnotationClickListener {
  // Universiti Malaysia Sabah, Kota Kinabalu campus.
  static final Point _umsCenter = Point(
    coordinates: Position(116.1225, 6.0358),
  );
  static const double _initialZoom = 15.5;
  static const double _followZoom = 18.5;
  static const double _followPitch = 65;

  final LocationsService _locationsService = LocationsService();
  final QuestsService _questsService = QuestsService();
  final QuestProgressService _progressService = QuestProgressService();

  MapboxMap? _mapboxMap;

  PointAnnotationManager? _landmarkAnnotationManager;
  final Map<String, CampusLocation> _landmarkMarkers = {};

  PointAnnotationManager? _questAnnotationManager;
  final Map<String, CampusQuest> _questMarkers = {};

  /// Every quest with a place on the map, including those shown on a
  /// landmark's pin rather than their own.
  final List<CampusQuest> _mapQuests = [];

  /// Set in build; marker images are drawn at the phone's pixel density.
  double _pixelRatio = 3;
  bool _isDark = false;

  CircleAnnotationManager? _pulseCircleManager;
  final List<CircleAnnotation> _pulseCircles = [];
  Timer? _pulseTimer;
  double _pulsePhase = 0;
  bool _pulseBusy = false;

  // Stage 5: player marker + live tracking.
  PointAnnotationManager? _playerAnnotationManager;
  PointAnnotation? _playerAnnotation;
  Uint8List? _playerMarkerImage;
  StreamSubscription<geo.Position>? _positionSubscription;
  geo.Position? _lastKnownPosition;
  bool _is3DMode = false;

  // Navigation mode.
  final DirectionsService _directions = DirectionsService();
  final DiscoveryService _discoveries = DiscoveryService();
  // The glowing trail is drawn with map style layers (one source, several
  // layers), so the moving chevrons need a single update per frame.
  final Completer<void> _styleReady = Completer<void>();
  bool _trailReady = false;
  Timer? _trailTimer;
  bool _trailBusy = false;
  double _trailOffset = 0;
  int _trailTick = 0;
  static const _trailSource = 'umsquest-trail';
  static const _trailGlowLayer = 'umsquest-trail-glow';
  static const _trailArrowLayer = 'umsquest-trail-arrows';
  static const _trailChevronImage = 'umsquest-trail-chevron';
  static const _trailCoinImage = 'umsquest-trail-coin';
  static const double _trailSpacing = 46;
  static const _emptyGeoJson = '{"type":"FeatureCollection","features":[]}';
  final List<CircleAnnotation> _targetRings = [];
  _NavTarget? _nav;
  WalkingRoute? _route;
  RouteOptions? _routeOptions;

  /// How the player is travelling (walking outside navigation).
  TravelMode _travelMode = TravelMode.walking;

  /// Driving and close: "park and walk the rest of the way".
  bool _parkAndWalk = false;
  double _screenHeight = 700;

  /// Walking to a bike rental place first: where to cycle on to after.
  _NavTarget? _bikeTo;

  /// Bike is selected in the open route preview.
  bool _previewBike = false;

  /// The route-selection step: a flat overview with every route option,
  /// from "Navigate" until Start or Cancel.
  _RouteChoice? _choice;
  double _choicePanelHeight = 0;
  int _choiceFitted = -1;
  double _choiceFittedPanel = 0;
  /// The zoom the route overview was fitted at: where the labels go
  /// depends on how big they are next to the routes.
  double? _choiceLabelZoom;
  Timer? _choiceFitTimer;
  bool _choiceDrawBusy = false;
  bool _choiceDrawAgain = false;
  PointAnnotationManager? _routeLabelManager;

  /// Campus Tours: the planned tour as a flat overview (its path as the
  /// trail, numbered stops), from choosing a tour until Start or Cancel.
  TourPreview? _tour;
  double _tourPanelHeight = 0;
  int _tourFitted = -1;
  double _tourFittedPanel = 0;
  Timer? _tourFitTimer;
  CameraState? _tourCameraBefore;
  PointAnnotationManager? _tourStopManager;
  final Map<String, Uint8List> _tourStopImages = {};
  bool _tourDrawBusy = false;
  bool _tourDrawAgain = false;

  /// The tour being played (or paused), and the navigation it started: only
  /// arriving there counts as reaching the tour's stop.
  TourRun? _run;
  _NavTarget? _tourNav;
  bool _tourBusy = false;
  final Map<String, Uint8List> _routeLabelImages = {};
  bool _routeTapAdded = false;
  static const _altSource = 'umsquest-route-alts';
  static const _altHitLayer = 'umsquest-route-alts-hit';

  /// Campus shortcuts: every active one as a faint dashed line, and on the
  /// shown route a badge where each shortcut starts.
  static const _shortcutLineSource = 'umsquest-shortcuts';
  static const _shortcutStartSource = 'umsquest-shortcut-starts';
  static const _shortcutStartLayer = 'umsquest-shortcut-starts-layer';
  static const _shortcutStairsImage = 'umsquest-shortcut-stairs';
  static const _shortcutPathImage = 'umsquest-shortcut-path';
  String? _shortcutStartsKey;

  /// Bike rental pins, and whether their badge is the highlighted one.
  final List<_RentalPin> _rentalPins = [];

  // Every pin with its name, so the names can follow a language change
  // (Settings › Language Preference) without redrawing the pins.
  final List<_NamedPin> _namedPins = [];
  String _pinLanguage = AppLanguage.code;
  bool _pinNamesBusy = false;
  final Map<String, Uint8List> _pinImages = {};
  bool _bikeBadgeShown = false;
  bool _bikeBadgeBusy = false;
  RouteProgress? _progress;
  double? _directMeters;
  bool _routing = false;
  bool _nearby = false;
  bool _arrived = false;
  bool _followPaused = false;
  _Discovery? _discovery;
  DateTime _lastReroute = DateTime.fromMillisecondsSinceEpoch(0);
  double _cameraBearing = 0;

  /// The player is drawn as a game piece in the tilted view, an arrow in 2D.
  bool _explorerMode = false;
  bool _playerUpdating = false;
  Uint8List? _explorerImage;
  String? _nearPlace;

  bool _isLocating = false;
  String? _locationNotice;
  String? _contentLoadError;

  // Stage 7: exploration progress overlay -- computed from the real quest
  // data already loaded from Firestore (not a separate fabricated number).
  // Note: quest "completed" state currently lives on the quest document
  // itself (shared globally), not per-signed-in-user -- so today this
  // reflects overall campus progress, not personal progress. True per-user
  // tracking would need its own dedicated collection/feature later.
  int _totalQuests = 0;
  int _completedQuests = 0;
  int _earnedXp = 0;

  @override
  void initState() {
    super.initState();
    // Admin-drawn walking shortcuts, kept up to date for walking routes.
    CampusPathsService.instance.start();
    CampusPathsService.instance.graph.addListener(_drawShortcutNetwork);
  }

  Future<void> _onMapCreated(MapboxMap mapboxMap) async {
    _mapboxMap = mapboxMap;

    // Explicitly turn on the gestures an exploration-style map needs. Most
    // of these default to true already, but setting them here means the
    // behaviour is deliberate rather than left to whatever the SDK defaults
    // happen to be, and gives us one place to tune later.
    await mapboxMap.gestures.updateSettings(
      GesturesSettings(
        rotateEnabled: true,
        pitchEnabled: true,
        scrollEnabled: true,
        pinchToZoomEnabled: true,
        doubleTapToZoomInEnabled: true,
        doubleTouchToZoomOutEnabled: true,
        quickZoomEnabled: true,
      ),
    );

    // Compass appears only while the map is rotated away from north, and
    // fades out once it's facing north again -- exactly per the brief.
    await mapboxMap.compass.updateSettings(
      CompassSettings(enabled: true, fadeWhenFacingNorth: true),
    );

    // Markers first, so the player's own marker is drawn on top of the pins.
    await _addMapMarkers();
    await _startPlayerTracking();
    await _focusRequestedLocation();
    await _loadSavedTour();
    final tour = widget.tour;
    if (tour != null && mounted) await _openTourPreview(tour);
  }

  /// Centres on [CampusMapScreen.focusLocationId] and opens its card.
  Future<void> _focusRequestedLocation() async {
    final id = widget.focusLocationId;
    if (id == null || !mounted) return;
    CampusLocation? target;
    for (final location in _landmarkMarkers.values) {
      if (location.id == id) target = location;
    }
    final location = target;
    if (location == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('That location is no longer on the map.', 'Lokasi itu tiada lagi pada peta.'))),
        );
      }
      return;
    }
    await _mapboxMap?.flyTo(
      CameraOptions(center: location.point, zoom: 17.5),
      MapAnimationOptions(duration: 900),
    );
    if (mounted) _showLocationCard(location);
  }

  void _showLocationCard(CampusLocation landmark) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => LocationInfoCard(
        location: landmark,
        quests: _questsAtLocation(landmark),
        locationsService: _locationsService,
        onQuestTap: (quest) {
          // Swap the location card for that quest's own card.
          Navigator.of(sheetContext).pop();
          _showQuestCard(quest);
        },
        onNavigate: () {
          Navigator.of(sheetContext).pop();
          _previewNavigation(_NavTarget.forLocation(landmark, _questsAtLocation(landmark)));
        },
      ),
    );
  }

  @override
  void dispose() {
    CampusPathsService.instance.graph.removeListener(_drawShortcutNetwork);
    _pulseTimer?.cancel();
    _trailTimer?.cancel();
    _choiceFitTimer?.cancel();
    _choice?.selection.dispose();
    _tourFitTimer?.cancel();
    _tour?.dispose();
    // Leaving the map mid-tour pauses it (saved, to resume later).
    _run?.removeListener(_onRunChanged);
    _run?.pause();
    _positionSubscription?.cancel();
    super.dispose();
  }

  // ---------------------------------------------------------------------
  // Landmark and quest markers
  // ---------------------------------------------------------------------

  Future<void> _addMapMarkers() async {
    final mapboxMap = _mapboxMap;
    if (mapboxMap == null) return;

    // Read everything that needs the context before the first await.
    final auth = context.read<AuthService>();
    final userId = auth.currentUser?.uid;
    final isStudent = auth.userProfile?.userType == UserType.student;
    final pixelRatio = _pixelRatio;

    var locations = <CampusLocation>[];
    try {
      locations = await _locationsService.fetchAllLocations();
    } catch (error) {
      if (mounted) setState(() => _contentLoadError = tr('Could not load campus locations. ${friendlyError(error)}', 'Lokasi kampus tidak dapat dimuatkan. ${friendlyError(error)}'));
    }

    var quests = <CampusQuest>[];
    try {
      quests = await _questsService.fetchAllQuests();
      quests = await _progressService.questsForPlayer(userId, quests);
      // Student-only quests hidden from visitors, and quests with no place
      // left off (shared with the web map, see map_pin_rules.dart).
      quests = questsForMap(quests, isStudent: isStudent);
    } catch (error) {
      if (mounted) setState(() => _contentLoadError = tr('Could not load campus quests. ${friendlyError(error)}', 'Misi kampus tidak dapat dimuatkan. ${friendlyError(error)}'));
    }
    _mapQuests
      ..clear()
      ..addAll(quests);

    // The trail's layers go in first, so the pulsing rings and pins (added
    // after) are drawn on top of it.
    try {
      await _styleReady.future.timeout(const Duration(seconds: 8));
    } catch (_) {}
    await _setupTrail();

    _pulseCircleManager ??= await mapboxMap.annotations.createCircleAnnotationManager();
    _landmarkAnnotationManager ??= await mapboxMap.annotations.createPointAnnotationManager();
    _questAnnotationManager ??= await mapboxMap.annotations.createPointAnnotationManager();
    final circleManager = _pulseCircleManager!;
    final landmarkManager = _landmarkAnnotationManager!;
    final questManager = _questAnnotationManager!;
    await _raiseShortcutStarts();

    // Keep every pin visible; names that would collide are dropped instead.
    for (final manager in [landmarkManager, questManager]) {
      await manager.setIconAllowOverlap(true);
      await manager.setTextOptional(true);
    }

    // Each distinct pin is drawn once and reused.
    Future<Uint8List> pinImage(IconData icon, PinStyle style, [PinBikeBadge bike = PinBikeBadge.none]) =>
        _pinImage(icon, style, bike, pixelRatio);

    // Places: each pin carries the state of the quests that happen there.
    final shownOnLandmark = <String>{};
    for (final location in locations) {
      final here = _questsAtLocation(location);
      shownOnLandmark.addAll(here.map((q) => q.id));
      final style = pinStyleForPlace(location, here);

      // Bike rental places (tagged "Bike Rental") get a bike badge.
      final rental = isBikeRental(location);
      final annotation = await landmarkManager.create(
        _pinOptions(
          location.point,
          await pinImage(location.categoryInfo.icon, style, rental ? PinBikeBadge.small : PinBikeBadge.none),
          location.name,
        ),
      );
      _landmarkMarkers[annotation.id] = location;
      _namedPins.add(_NamedPin(landmarkManager, annotation, () => location.name));
      if (rental) _rentalPins.add(_RentalPin(annotation, location.categoryInfo.icon, style));
      await _addPulse(circleManager, location.point, style);
    }

    // Quests that aren't at any listed place keep their own pin.
    for (final quest in quests.where((q) => !shownOnLandmark.contains(q.id))) {
      final style = pinStyleForStates([quest.state]);
      final annotation = await questManager.create(
        _pinOptions(quest.point, await pinImage(questPinIcon(quest.mode), style), quest.name),
      );
      _questMarkers[annotation.id] = quest;
      _namedPins.add(_NamedPin(questManager, annotation, () => quest.name));
      await _addPulse(circleManager, quest.point, style);
    }

    landmarkManager.addOnPointAnnotationClickListener(this);
    questManager.addOnPointAnnotationClickListener(this);

    if (_pulseCircles.isNotEmpty) _startPulseAnimation();
    if (mounted) _updateExplorationProgress();
  }

  /// Each distinct pin is drawn once and reused.
  Future<Uint8List> _pinImage(IconData icon, PinStyle style, PinBikeBadge bike, double pixelRatio) async {
    final key = '${icon.codePoint}|${style.name}|${bike.name}';
    return _pinImages[key] ??= await createPinImage(icon: icon, style: style, pixelRatio: pixelRatio, bikeBadge: bike);
  }

  /// The bike badge stands out while Bike is selected in the route preview,
  /// while cycling, and while walking to a bike rental place first.
  bool get _bikeBadgeWanted => _previewBike || _travelMode == TravelMode.cycling || _bikeTo != null;

  /// Redraws the bike rental pins when the badge should change (one run at
  /// a time; it catches up with the latest state before stopping).
  Future<void> _refreshBikeBadges() async {
    final manager = _landmarkAnnotationManager;
    if (manager == null || _rentalPins.isEmpty || _bikeBadgeBusy) return;
    _bikeBadgeBusy = true;
    try {
      while (mounted && _bikeBadgeShown != _bikeBadgeWanted) {
        final wanted = _bikeBadgeWanted;
        final badge = wanted ? PinBikeBadge.highlighted : PinBikeBadge.small;
        for (final pin in _rentalPins) {
          pin.annotation.image = await _pinImage(pin.icon, pin.style, badge, _pixelRatio);
          try {
            await manager.update(pin.annotation);
          } catch (_) {}
        }
        _bikeBadgeShown = wanted;
      }
    } finally {
      _bikeBadgeBusy = false;
    }
  }

  /// Puts the names under the pins in the app's current language (one run
  /// at a time; it catches up if the language changed meanwhile).
  Future<void> _refreshPinNames() async {
    if (_pinNamesBusy) return;
    _pinNamesBusy = true;
    try {
      while (mounted && _pinLanguage != AppLanguage.code) {
        _pinLanguage = AppLanguage.code;
        for (final pin in _namedPins) {
          pin.annotation.textField = pin.name();
          try {
            await pin.manager.update(pin.annotation);
          } catch (_) {}
        }
      }
    } finally {
      _pinNamesBusy = false;
    }
  }

  /// A pin anchored at its tip, with the place's name underneath.
  PointAnnotationOptions _pinOptions(Point point, Uint8List image, String name) {
    return PointAnnotationOptions(
      geometry: point,
      image: image,
      iconSize: 1.0,
      iconAnchor: IconAnchor.BOTTOM,
      iconOffset: [0, pinAnchorOffset],
      textField: name,
      textSize: 12.5,
      textAnchor: TextAnchor.TOP,
      textOffset: [0, 0.5],
      textColor: (_isDark ? Colors.white : const Color(0xFF0F4D38)).toARGB32(),
      textHaloColor: (_isDark ? const Color(0xFF10201A) : Colors.white).toARGB32(),
      textHaloWidth: 2,
    );
  }

  /// A soft ring on the ground that pulses under pins with a playable quest.
  Future<void> _addPulse(CircleAnnotationManager manager, Point point, PinStyle style) async {
    final color = pinPulseColor(style);
    if (color == null) return;
    final circle = await manager.create(
      CircleAnnotationOptions(
        geometry: point,
        circleRadius: 20,
        circleColor: color.toARGB32(),
        circleOpacity: 0.3,
        circleStrokeWidth: 0,
      ),
    );
    _pulseCircles.add(circle);
  }

  void _updateExplorationProgress() {
    final completed = _mapQuests.where((quest) => quest.state == 'completed');
    setState(() {
      _totalQuests = _mapQuests.length;
      _completedQuests = completed.length;
      _earnedXp = completed.fold(0, (sum, quest) => sum + quest.xpReward);
    });
  }

  void _startPulseAnimation() {
    _pulseTimer?.cancel();
    // Each step sends one update per ring to the map. The next step waits
    // until the previous one has finished, so updates can never pile up
    // (on a slow phone or emulator they used to queue until the app ran
    // out of memory and closed).
    _pulseTimer = Timer.periodic(const Duration(milliseconds: 100), (timer) async {
      final circleManager = _pulseCircleManager;
      if (circleManager == null || !mounted) {
        timer.cancel();
        return;
      }
      if (_pulseBusy) return;
      _pulseBusy = true;

      _pulsePhase += 0.13;
      final scale = (math.sin(_pulsePhase) + 1) / 2; // oscillates 0..1
      final radius = 16 + scale * 12; // grows/shrinks between 16 and 28
      final opacity = 0.35 - scale * 0.2; // fades out as it grows, classic pulse look

      try {
        // A copy: navigation adds and removes destination rings meanwhile.
        for (final circle in List.of(_pulseCircles)) {
          if (!mounted) break;
          circle.circleRadius = radius;
          circle.circleOpacity = opacity;
          try {
            await circleManager.update(circle);
          } catch (_) {
            // That ring was just removed; skip it.
          }
        }
      } finally {
        _pulseBusy = false;
      }
    });
  }

  /// Quests that take place at a landmark (shared rule, see
  /// map_pin_rules.dart). Uses the quests already on the map, so
  /// student-only quests stay hidden from visitors.
  List<CampusQuest> _questsAtLocation(CampusLocation location) => questsAtLocation(location, _mapQuests);

  void _showQuestCard(CampusQuest quest) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => QuestInfoCard(
        quest: quest,
        closedPlace: closedPlaceFor(quest, _landmarkMarkers.values),
        onNavigate: quest.hasMapPosition
            ? () {
                Navigator.of(sheetContext).pop();
                _previewNavigation(_NavTarget.forQuest(quest));
              }
            : null,
      ),
    );
  }

  @override
  bool onPointAnnotationClick(PointAnnotation annotation) {
    // Choosing a route or a tour: the pins don't open cards.
    if (_choice != null || _tour != null) return true;
    final landmark = _landmarkMarkers[annotation.id];
    if (landmark != null) {
      _showLocationCard(landmark);
      return true;
    }

    final quest = _questMarkers[annotation.id];
    if (quest != null) {
      _showQuestCard(quest);
      return true;
    }

    return false;
  }

  // ---------------------------------------------------------------------
  // Stage 5: custom player marker + live position tracking
  // ---------------------------------------------------------------------

  Future<void> _startPlayerTracking() async {
    setState(() {
      _isLocating = true;
      _locationNotice = null;
    });

    try {
      final granted = await _ensureLocationPermission();

      if (!granted) {
        setState(() {
          _locationNotice = tr('Location permission was not granted. '
              'You can still explore the map, but your position won\'t be shown.', 'Kebenaran lokasi tidak diberikan. Anda masih boleh meneroka peta, tetapi kedudukan anda tidak akan dipaparkan.');
        });
        return;
      }

      final mapboxMap = _mapboxMap;
      if (mapboxMap == null) return;

      if (_playerAnnotationManager == null) {
        _playerAnnotationManager = await mapboxMap.annotations.createPointAnnotationManager();
        // The player is always drawn, even right on top of a pin.
        await _playerAnnotationManager!.setIconAllowOverlap(true);
      }
      _playerMarkerImage ??= await createPlayerImage(pixelRatio: _pixelRatio);

      // A one-off fast fix so the marker appears immediately, rather than
      // waiting for the first stream update (which can take a moment).
      try {
        final initialPosition = await geo.Geolocator.getCurrentPosition(
          desiredAccuracy: geo.LocationAccuracy.high,
        );
        await _handlePositionUpdate(initialPosition);
      } catch (_) {
        // The stream below will pick it up as soon as a fix is available.
      }

      _positionSubscription?.cancel();
      _positionSubscription = geo.Geolocator.getPositionStream(
        locationSettings: const geo.LocationSettings(
          accuracy: geo.LocationAccuracy.high,
          distanceFilter: 3, // metres -- avoids redundant updates while standing still
        ),
      ).listen(_handlePositionUpdate);
    } catch (error) {
      setState(() {
        _locationNotice = tr('Could not enable your location. ${friendlyError(error)}', 'Lokasi anda tidak dapat dihidupkan. ${friendlyError(error)}');
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLocating = false;
        });
      }
    }
  }

  Future<void> _handlePositionUpdate(geo.Position position) async {
    _lastKnownPosition = position;
    _updateNearPlace(position);
    if (_nav != null) _updateNavigation(position);
    if (_nav != null && identical(_nav, _tourNav)) _run?.addPosition(RoutePoint(position.latitude, position.longitude));

    final manager = _playerAnnotationManager;
    if (manager == null || _playerUpdating) return;
    _playerUpdating = true;

    final point = Point(coordinates: Position(position.longitude, position.latitude));
    // GPS-derived heading is only meaningful while actually moving; treat
    // NaN (stationary/unavailable) as "facing north" rather than jittering.
    final heading = position.heading.isNaN ? 0.0 : position.heading;
    final explorer = _explorerMode;

    try {
      if (_playerAnnotation == null) {
        final image = explorer
            ? (_explorerImage ??= await createExplorerImage(pixelRatio: _pixelRatio))
            : (_playerMarkerImage ??= await createPlayerImage(pixelRatio: _pixelRatio));
        _playerAnnotation = await manager.create(
          PointAnnotationOptions(
            geometry: point,
            image: image,
            iconSize: 1.0,
            // The game piece stands upright and the camera turns instead;
            // the 2D arrow turns to face the way the player walks.
            iconRotate: explorer ? 0 : heading,
            iconAnchor: explorer ? IconAnchor.BOTTOM : IconAnchor.CENTER,
            iconOffset: explorer ? [0.0, explorerAnchorOffset] : [0.0, 0.0],
          ),
        );
      } else {
        _playerAnnotation!.geometry = point;
        if (!explorer) _playerAnnotation!.iconRotate = heading;
        await manager.update(_playerAnnotation!);
      }
    } catch (_) {
      // The map was closed mid-update.
    } finally {
      _playerUpdating = false;
    }

    // In 3D mode, the camera actively chases the player -- Waze/Pokemon-GO
    // style -- rather than waiting for a manual recenter.
    if (_is3DMode && !_followPaused && mounted) {
      _cameraBearing = _followBearing(position);
      await _mapboxMap?.flyTo(_followCamera(position), MapAnimationOptions(duration: 600));
    }
  }

  /// The tilted follow camera. On a bike or in a car it's a little further
  /// out, with the player lower on the screen so more of the road ahead
  /// shows. Walking (and outside navigation): centred on the player, as before.
  CameraOptions _followCamera(geo.Position position, {double zoomOffset = 0}) {
    final mode = _travelMode;
    final zoom = _followZoom + mode.followZoomOffset + zoomOffset;
    var lat = position.latitude;
    var lng = position.longitude;
    if (mode.lookAheadShare > 0) {
      // Metres per screen point at this zoom, stretched by the tilt.
      final cosLat = math.cos(lat * math.pi / 180);
      final metersPerPoint = 78271.517 * cosLat / math.pow(2, zoom) / math.cos(_followPitch * math.pi / 180);
      final ahead = _screenHeight * mode.lookAheadShare * metersPerPoint;
      final radians = _cameraBearing * math.pi / 180;
      lat += ahead * math.cos(radians) / 111320;
      lng += ahead * math.sin(radians) / (111320 * cosLat);
    }
    return CameraOptions(
      center: Point(coordinates: Position(lng, lat)),
      zoom: zoom,
      pitch: _followPitch,
      bearing: _cameraBearing,
    );
  }

  /// Which way the follow camera faces: the walking direction while moving,
  /// otherwise towards the next part of the route (or unchanged).
  double _followBearing(geo.Position position) {
    if (!position.heading.isNaN && position.speed > 0.7) return position.heading;
    final next = _progress?.next;
    if (_nav != null && next != null) {
      return DirectionsService.bearingBetween(RoutePoint(position.latitude, position.longitude), next);
    }
    return _cameraBearing;
  }

  /// Swaps the player marker between the 2D arrow and the 2.5D game piece.
  Future<void> _setExplorerMode(bool on) async {
    if (_explorerMode == on) return;
    _explorerMode = on;
    final manager = _playerAnnotationManager;
    final old = _playerAnnotation;
    _playerAnnotation = null;
    if (manager != null && old != null) {
      try {
        await manager.delete(old);
      } catch (_) {}
    }
    final position = _lastKnownPosition;
    if (position != null) await _handlePositionUpdate(position);
  }

  /// "Near UMS Library" for the chip in the corner (within 150 m).
  void _updateNearPlace(geo.Position position) {
    final label = nearPlaceLabel(position.latitude, position.longitude, _landmarkMarkers.values);
    if (label != _nearPlace && mounted) setState(() => _nearPlace = label);
  }

  // ---------------------------------------------------------------------
  // Navigation mode
  // ---------------------------------------------------------------------

  /// "Navigate": the route preview with Walk / Bike / Car, then Start.
  Future<void> _previewNavigation(_NavTarget target) async {
    if (_mapboxMap == null) return;
    var position = _lastKnownPosition;
    if (position == null) {
      setState(() {
        _isLocating = true;
        _locationNotice = null;
      });
      final granted = await _ensureLocationPermission();
      if (granted) {
        try {
          position = await geo.Geolocator.getCurrentPosition(
            locationSettings: const geo.LocationSettings(accuracy: geo.LocationAccuracy.high),
          );
        } catch (_) {}
      }
      if (mounted) setState(() => _isLocating = false);
    }
    if (!mounted) return;
    if (position == null) {
      setState(() => _locationNotice = tr('Turn on location to get directions.', 'Hidupkan lokasi untuk mendapatkan arah.'));
      return;
    }

    final from = RoutePoint(position.latitude, position.longitude);
    final cached = _routeOptions;
    final options = cached != null && cached.fits(target.id, from)
        ? cached
        : RouteOptions.load(_directions, target.id, from, RoutePoint(target.lat, target.lng));
    _routeOptions = options;
    final prefs = await TravelModePrefs.load();
    if (!mounted) return;
    final startPosition = position;
    // A bike rental place: "Go there first" when it's on the way.
    final rental = BikeRentalSuggestion.find(
      _landmarkMarkers.values,
      here: from,
      destination: RoutePoint(target.lat, target.lng),
      destinationLocationId: target.location?.id,
    );
    final cameraBefore = await _mapboxMap?.getCameraState();
    if (!mounted) return;
    _openRouteChoice(
      _RouteChoice(
        target: target,
        position: startPosition,
        selection: RouteSelection(options, prefs.lastMode),
        showCarNote: !prefs.carNoteSeen,
        cameraBefore: cameraBefore,
        bikeRental: rental == null
            ? null
            : BikeRentalOffer(
                name: rental.location.name,
                metersFromYou: rental.metersFromYou,
                onGoThereFirst: !rental.goThereFirst
                    ? null
                    : () {
                        _closeRouteChoice();
                        _startNavigation(
                          _NavTarget.forLocation(rental.location, _questsAtLocation(rental.location)),
                          mode: TravelMode.walking,
                          position: startPosition,
                          thenBikeTo: target,
                        );
                      },
              ),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Route selection: a flat, north-up overview of every route option
  // ---------------------------------------------------------------------

  Future<void> _openRouteChoice(_RouteChoice choice) async {
    choice.selection.addListener(_onRouteChoiceChanged);
    setState(() {
      _choice = choice;
      _choiceFitted = -1;
      _choiceLabelZoom = null;
      _choicePanelHeight = 0;
      _is3DMode = false;
      _previewBike = choice.selection.mode == TravelMode.cycling;
    });
    await _setExplorerMode(false);
    _onRouteChoiceChanged();
  }

  /// Leaves the route selection. [cancelled]: back to the map as it was
  /// (otherwise navigation is about to start and takes over the camera).
  void _closeRouteChoice({bool cancelled = false}) {
    final choice = _choice;
    if (choice == null) return;
    choice.selection.removeListener(_onRouteChoiceChanged);
    choice.selection.dispose();
    _choiceFitTimer?.cancel();
    setState(() {
      _choice = null;
      _choicePanelHeight = 0;
      _previewBike = false;
    });
    // Clears the grey routes and the labels.
    _drawRouteChoice();
    if (cancelled) {
      _trailTimer?.cancel();
      _setTrailPath(null);
      _setShortcutStarts(null);
      final before = choice.cameraBefore;
      _mapboxMap?.flyTo(
        CameraOptions(center: before?.center, zoom: before?.zoom, pitch: 0, bearing: 0),
        MapAnimationOptions(duration: 700),
      );
    }
  }

  /// "Try again" after the routes couldn't be loaded.
  void _retryRouteChoice() {
    final choice = _choice;
    if (choice == null) return;
    final old = choice.selection.options;
    final fresh = RouteOptions.load(_directions, old.destinationId, old.from, old.to);
    _routeOptions = fresh;
    choice.selection.retry(fresh);
  }

  void _onRouteChoiceChanged() {
    final choice = _choice;
    if (choice == null || !mounted) return;
    final bike = choice.selection.mode == TravelMode.cycling;
    if (bike != _previewBike) setState(() => _previewBike = bike);
    _drawRouteChoice();
    _scheduleRouteChoiceFit();
  }

  /// Fits the routes again for another mode, new routes, or a panel that
  /// changed height (not when only another route of the same mode is picked).
  void _scheduleRouteChoiceFit() {
    final choice = _choice;
    if (choice == null || _choicePanelHeight == 0) return;
    if (choice.selection.fitVersion == _choiceFitted && (_choicePanelHeight - _choiceFittedPanel).abs() < 8) return;
    _choiceFitTimer?.cancel();
    _choiceFitTimer = Timer(const Duration(milliseconds: 120), _fitRouteChoice);
  }

  /// North up, no tilt, every route (or the player and the place while
  /// they load) between the top of the screen and the panel.
  Future<void> _fitRouteChoice() async {
    final choice = _choice;
    final map = _mapboxMap;
    if (choice == null || map == null || !mounted) return;
    final selection = choice.selection;
    _choiceFitted = selection.fitVersion;
    _choiceFittedPanel = _choicePanelHeight;
    final from = selection.options.from;
    final to = selection.options.to;
    final coordinates = <Point>[
      Point(coordinates: Position(from.lng, from.lat)),
      Point(coordinates: Position(to.lng, to.lat)),
      for (final route in selection.routes)
        for (var i = 0; i < route.points.length; i += math.max(1, route.points.length ~/ 80))
          Point(coordinates: Position(route.points[i].lng, route.points[i].lat)),
    ];
    // Room above for the labels, which stand on top of their routes.
    final top = MediaQuery.viewPaddingOf(context).top + 56;
    try {
      final camera = await map.cameraForCoordinatesPadding(
        coordinates,
        CameraOptions(pitch: 0, bearing: 0),
        MbxEdgeInsets(top: top, left: 40, bottom: _choicePanelHeight + 24, right: 40),
        18,
        null,
      );
      if (_choice != choice) return;
      // The labels again, placed for this zoom.
      _choiceLabelZoom = camera.zoom;
      _drawRouteChoice();
      await map.flyTo(
        CameraOptions(center: camera.center, zoom: camera.zoom, pitch: 0, bearing: 0),
        MapAnimationOptions(duration: 700),
      );
    } catch (_) {
      // The map was closed meanwhile.
    }
  }

  /// Draws the route options: the chosen one as the glowing trail, the
  /// others as grey lines under it, and a label on each. One update at a
  /// time; a change meanwhile draws again with the latest state.
  Future<void> _drawRouteChoice() async {
    if (_choiceDrawBusy) {
      _choiceDrawAgain = true;
      return;
    }
    _choiceDrawBusy = true;
    try {
      do {
        _choiceDrawAgain = false;
        await _drawRouteChoiceOnce();
      } while (_choiceDrawAgain && mounted);
    } finally {
      _choiceDrawBusy = false;
    }
  }

  Future<void> _drawRouteChoiceOnce() async {
    final map = _mapboxMap;
    if (map == null || !_trailReady) return;
    final selection = _choice?.selection;
    final routes = selection?.routes ?? const <TravelRoute>[];
    final selectedIndex = selection?.selectedIndex ?? -1;
    if (selection != null) {
      final chosen = selection.selected;
      await _setTrailPath(chosen?.points);
      await _setShortcutStarts(chosen);
      if (chosen != null && !(_trailTimer?.isActive ?? false)) _startTrailAnimation();
    }
    final others = {
      'type': 'FeatureCollection',
      'features': [
        for (var i = 0; i < routes.length; i++)
          if (i != selectedIndex)
            {
              'type': 'Feature',
              'properties': {'index': i},
              'geometry': {
                'type': 'LineString',
                'coordinates': [
                  for (final p in routes[i].points) [p.lng, p.lat],
                ],
              },
            },
      ],
    };
    try {
      await map.style.setStyleSourceProperty(_altSource, 'data', jsonEncode(others));
    } catch (_) {}
    await _drawRouteLabels(routes, selectedIndex);
  }

  /// "6 min · 450 m" on each route; tapping one picks that route.
  Future<void> _drawRouteLabels(List<TravelRoute> routes, int selectedIndex) async {
    final map = _mapboxMap;
    if (map == null) return;
    try {
      var manager = _routeLabelManager;
      if (manager == null) {
        if (routes.isEmpty) return;
        // Made last, so the labels sit above the pins and the player.
        manager = await map.annotations.createPointAnnotationManager();
        _routeLabelManager = manager;
        await manager.setIconAllowOverlap(true);
        manager.tapEvents(
          onTap: (annotation) {
            final index = annotation.customData?['index'];
            if (index is num) _choice?.selection.selectRoute(index.toInt());
          },
        );
      }
      await manager.deleteAll();
      if (routes.isEmpty) return;
      final texts = [for (final route in routes) routeSummary(route)];
      final zoom = _choiceLabelZoom ?? (await map.getCameraState()).zoom;
      final ends = _choice?.selection.options;
      final spots = routeLabelSpots(
        routes,
        selectedIndex: selectedIndex,
        sizes: [for (var i = 0; i < routes.length; i++) routeLabelSize(texts[i], selected: i == selectedIndex)],
        metersPerPixel: metersPerPixel(routes.first.points.first.lat, zoom),
        from: ends?.from,
        to: ends?.to,
      );
      final options = <PointAnnotationOptions>[];
      for (var i = 0; i < routes.length; i++) {
        final selected = i == selectedIndex;
        final text = texts[i];
        final below = spots[i].below;
        final key = '$selected|$_isDark|$below|$text';
        final image = _routeLabelImages[key] ??=
            (await createRouteLabel(text, selected: selected, dark: _isDark, pixelRatio: _pixelRatio, below: below)).bytes;
        options.add(
          PointAnnotationOptions(
            geometry: Point(coordinates: Position(spots[i].at.lng, spots[i].at.lat)),
            image: image,
            iconAnchor: below ? IconAnchor.TOP : IconAnchor.BOTTOM,
            // The chosen route's label on top where labels overlap.
            symbolSortKey: selected ? 1 : 0,
            customData: {'index': i},
          ),
        );
      }
      // The choice may have closed while the images were drawn.
      if (_choice == null) return;
      await manager.createMulti(options);
    } catch (_) {
      // The map was closed or its style swapped; the next change redraws.
    }
  }

  // ---------------------------------------------------------------------
  // Campus Tours: the tour preview
  // ---------------------------------------------------------------------

  /// The map's Tours button: Campus Tours, then the chosen tour's preview.
  Future<void> _openTours() async {
    final setup = await Navigator.of(context).push<TourSetup>(
      MaterialPageRoute(builder: (_) => const ToursScreen(forMap: true)),
    );
    if (setup != null && mounted) await _openTourPreview(setup);
  }

  /// Plans [setup] from where the player is and shows it: a flat, north-up
  /// overview with the path as the trail and every stop numbered, and the
  /// tour panel under it.
  Future<void> _openTourPreview(TourSetup setup) async {
    // "Resume" on the Tours screen: carry on with the paused tour.
    if (setup.resume) {
      if (_run == null) await _loadSavedTour();
      if (mounted && _run != null && _nav == null) _continueTour();
      return;
    }
    final map = _mapboxMap;
    if (map == null || _nav != null) return;
    var position = _lastKnownPosition;
    if (position == null) {
      setState(() {
        _isLocating = true;
        _locationNotice = null;
      });
      if (await _ensureLocationPermission()) {
        try {
          position = await geo.Geolocator.getCurrentPosition(
            locationSettings: const geo.LocationSettings(accuracy: geo.LocationAccuracy.high),
          );
        } catch (_) {}
      }
      if (mounted) setState(() => _isLocating = false);
    }
    if (!mounted) return;
    if (position == null) {
      setState(() => _locationNotice = tr('Turn on location to plan a tour from where you are.', 'Hidupkan lokasi untuk merancang lawatan dari lokasi anda.'));
      return;
    }
    _closeRouteChoice(cancelled: false);
    _closeTour();
    final preview = TourPreview(
      setup: setup,
      origin: RoutePoint(position.latitude, position.longitude),
      locations: _landmarkMarkers.values.toList(),
      quests: _mapQuests,
    );
    _tourCameraBefore = await map.getCameraState();
    if (!mounted) {
      preview.dispose();
      return;
    }
    preview.addListener(_onTourChanged);
    setState(() {
      _tour = preview;
      _tourFitted = -1;
      _tourPanelHeight = 0;
      _is3DMode = false;
      _locationNotice = null;
    });
    await _setExplorerMode(false);
    await _setPinsVisible(false);
    unawaited(preview.start());
  }

  /// Leaves the tour preview. [cancelled]: back to the map as it was
  /// (otherwise navigation takes over the camera).
  void _closeTour({bool cancelled = false}) {
    final preview = _tour;
    if (preview == null) return;
    preview.removeListener(_onTourChanged);
    preview.dispose();
    _tourFitTimer?.cancel();
    setState(() {
      _tour = null;
      _tourPanelHeight = 0;
    });
    _trailTimer?.cancel();
    _setTrailPath(null);
    _drawTour();
    _setPinsVisible(true);
    if (cancelled) {
      final before = _tourCameraBefore;
      _mapboxMap?.flyTo(
        CameraOptions(center: before?.center, zoom: before?.zoom, pitch: 0, bearing: 0),
        MapAnimationOptions(duration: 700),
      );
    }
  }

  /// "Start tour": the tour begins (saved on the device and in
  /// tourProgress) and the usual navigation heads for its first stop (or
  /// its start) in the tour's travel mode. A paused tour is ended.
  void _startTour() {
    final preview = _tour;
    if (preview == null || preview.plan == null || preview.firstDestination == null) return;
    final old = _run;
    if (old != null) {
      old.abandon();
      _dropRun();
    }
    final run = TourRun.fromPreview(preview, id: TourRunStore.newId(), userId: context.read<AuthService>().currentUser?.uid);
    _closeTour();
    TravelModePrefs.saveStarted(run.mode);
    _setRun(run);
    run.resume();
    _goToTourTarget();
  }

  // ---------------------------------------------------------------------
  // Campus Tours: playing a tour
  // ---------------------------------------------------------------------

  List<CampusLocation> get _tourLocations => _landmarkMarkers.values.toList();

  RoutePoint? get _here {
    final p = _lastKnownPosition;
    return p == null ? null : RoutePoint(p.latitude, p.longitude);
  }

  void _setRun(TourRun run) {
    _run?.removeListener(_onRunChanged);
    run.addListener(_onRunChanged);
    setState(() => _run = run);
  }

  void _dropRun() {
    _run?.removeListener(_onRunChanged);
    _run = null;
    _tourNav = null;
    _tourBusy = false;
    if (mounted) setState(() {});
  }

  void _onRunChanged() {
    if (mounted) setState(() {});
  }

  /// A tour left unfinished (paused, or cut short by closing the app).
  Future<void> _loadSavedTour() async {
    final run = await TourRunStore.load(context.read<AuthService>().currentUser?.uid);
    if (run == null || !mounted || _run != null) return;
    _setRun(run);
  }

  /// Where navigation goes for a tour target: its place (with its quests),
  /// or a point (back where the tour started).
  _NavTarget _tourTarget(TourTarget target) {
    final location = TourRun.locationOf(target, _tourLocations);
    if (location != null) return _NavTarget.forLocation(location, _questsAtLocation(location));
    return _NavTarget(
      id: 'tour_${target.kind.name}',
      name: tourTargetName(target, _tourLocations),
      lat: target.lat,
      lng: target.lng,
      category: tr('Campus tour', 'Lawatan kampus'),
      icon: tourTargetIcon(target),
      description: '',
    );
  }

  /// Navigation to where the tour heads now; the finish once nothing's left.
  void _goToTourTarget() {
    final run = _run;
    if (run == null) return;
    final target = run.current;
    if (target == null || run.ended) {
      _finishTour();
      return;
    }
    final nav = _tourTarget(target);
    _tourNav = nav;
    _startNavigation(nav, mode: run.mode);
  }

  /// [step] (Next stop, Skip, or nothing on Resume), then the stops ahead
  /// in the quickest order from here (asking first when more than one
  /// moves), then on to the next one.
  Future<void> _tourHeadOn(void Function(TourRun run) step) async {
    final run = _run;
    if (run == null || _tourBusy) return;
    step(run);
    // The old leg no longer counts: reaching it now isn't reaching a stop.
    _tourNav = null;
    if (run.ended) {
      await _finishTour();
      return;
    }
    setState(() => _tourBusy = true);
    try {
      await reorderTourIfQuicker(context, run, _here, _tourLocations);
    } finally {
      if (mounted) setState(() => _tourBusy = false);
    }
    if (mounted && _run == run) _goToTourTarget();
  }

  /// The paused tour's sheet: Resume, or End.
  Future<void> _resumeTour() async {
    final run = _run;
    if (run == null) return;
    final choice = await showTourPausedSheet(context, run, _tourLocations);
    if (!mounted || _run != run || choice == null) return;
    if (choice == TourPausedChoice.end) {
      run.abandon();
      _dropRun();
      return;
    }
    _continueTour();
  }

  /// Back on tour: at a stop, its card; otherwise on to the next target.
  void _continueTour() {
    final run = _run;
    if (run == null) return;
    run.resume();
    if (!run.atStop) _tourHeadOn((_) {});
  }

  void _pauseTour() {
    _run?.pause();
    _tourNav = null;
    _endNavigation();
  }

  /// The tour is over: its reward moment and any badge it unlocked.
  Future<void> _finishTour() async {
    final run = _run;
    if (run == null) return;
    _dropRun();
    await _endNavigation();
    if (!mounted) return;
    await celebrateTourEnd(context, run, isStudent: context.read<AuthService>().userProfile?.userType == UserType.student);
  }

  /// "Do quest" at a stop: the quest (or the place's quests to pick from),
  /// then the stop card again, knowing what's done.
  Future<void> _doTourQuest() async {
    final location = TourRun.locationOf(_run?.current, _tourLocations);
    if (location == null) return;
    final fresh = await playTourStopQuests(
      context,
      location: location,
      quests: _questsAtLocation(location),
      userId: context.read<AuthService>().currentUser?.uid,
      locationsService: _locationsService,
    );
    if (fresh == null || !mounted) return;
    final updated = withFreshQuests(_mapQuests, fresh);
    setState(() {
      _mapQuests
        ..clear()
        ..addAll(updated);
    });
    _updateExplorationProgress();
  }

  void _onTourChanged() {
    if (_tour == null || !mounted) return;
    _drawTour();
    _scheduleTourFit();
  }

  /// The place pins step aside while a tour is shown, so its numbered
  /// stops read clearly.
  Future<void> _setPinsVisible(bool visible) async {
    final map = _mapboxMap;
    if (map == null) return;
    for (final id in [_landmarkAnnotationManager?.id, _questAnnotationManager?.id, _pulseCircleManager?.id]) {
      if (id == null) continue;
      try {
        await map.style.setStyleLayerProperty(id, 'visibility', visible ? 'visible' : 'none');
      } catch (_) {}
    }
  }

  void _scheduleTourFit() {
    final preview = _tour;
    if (preview == null || preview.loading || _tourPanelHeight == 0) return;
    if (preview.fitVersion == _tourFitted && (_tourPanelHeight - _tourFittedPanel).abs() < 8) return;
    _tourFitTimer?.cancel();
    _tourFitTimer = Timer(const Duration(milliseconds: 120), _fitTour);
  }

  /// North up, no tilt: the player, every stop and the path between the
  /// top of the screen and the panel.
  Future<void> _fitTour() async {
    final preview = _tour;
    final map = _mapboxMap;
    if (preview == null || map == null || !mounted) return;
    _tourFitted = preview.fitVersion;
    _tourFittedPanel = _tourPanelHeight;
    final path = preview.path;
    final coordinates = <Point>[
      Point(coordinates: Position(preview.origin.lng, preview.origin.lat)),
      for (final m in preview.markers) Point(coordinates: Position(m.at.lng, m.at.lat)),
      for (var i = 0; i < path.length; i += math.max(1, path.length ~/ 120))
        Point(coordinates: Position(path[i].lng, path[i].lat)),
    ];
    try {
      final camera = await map.cameraForCoordinatesPadding(
        coordinates,
        CameraOptions(pitch: 0, bearing: 0),
        MbxEdgeInsets(top: MediaQuery.viewPaddingOf(context).top + 40, left: 40, bottom: _tourPanelHeight + 24, right: 40),
        18,
        null,
      );
      if (_tour != preview) return;
      await map.flyTo(
        CameraOptions(center: camera.center, zoom: camera.zoom, pitch: 0, bearing: 0),
        MapAnimationOptions(duration: 700),
      );
    } catch (_) {
      // The map was closed meanwhile.
    }
  }

  /// Draws the tour: its path as the trail and a numbered coin on each
  /// stop. One update at a time; a change meanwhile draws again.
  Future<void> _drawTour() async {
    if (_tourDrawBusy) {
      _tourDrawAgain = true;
      return;
    }
    _tourDrawBusy = true;
    try {
      do {
        _tourDrawAgain = false;
        await _drawTourOnce();
      } while (_tourDrawAgain && mounted);
    } finally {
      _tourDrawBusy = false;
    }
  }

  Future<void> _drawTourOnce() async {
    final map = _mapboxMap;
    if (map == null) return;
    final preview = _tour;
    if (preview != null && _trailReady) {
      final path = preview.path;
      await _setTrailPath(path);
      if (path.length >= 2 && !(_trailTimer?.isActive ?? false)) _startTrailAnimation();
    }
    try {
      var manager = _tourStopManager;
      if (manager == null) {
        if (preview == null) return;
        // Made after the pins and the player, so the stops sit on top.
        manager = await map.annotations.createPointAnnotationManager();
        _tourStopManager = manager;
        await manager.setIconAllowOverlap(true);
      }
      await manager.deleteAll();
      final markers = preview?.markers ?? const <TourMarker>[];
      final options = <PointAnnotationOptions>[];
      for (final m in markers) {
        final icon = tourMarkerIcon(m.kind);
        final key = '${m.kind.name}|${m.label}';
        final image = _tourStopImages[key] ??=
            (await createTourStopImage(text: icon == null ? m.label : null, icon: icon, pixelRatio: _pixelRatio)).bytes;
        options.add(
          PointAnnotationOptions(
            geometry: Point(coordinates: Position(m.at.lng, m.at.lat)),
            image: image,
            iconAnchor: IconAnchor.CENTER,
            // Earlier stops on top where they overlap.
            symbolSortKey: -(m.number ?? 0).toDouble(),
          ),
        );
      }
      // The preview may have closed while the images were drawn.
      if (_tour != preview || options.isEmpty) return;
      await manager.createMulti(options);
    } catch (_) {
      // The map was closed or its style swapped; the next change redraws.
    }
  }

  /// Starts navigating to [target] with [route] (from the preview), or
  /// fetches a route for [mode]. With [thenBikeTo], [target] is a bike
  /// rental place and arriving there offers to cycle on to [thenBikeTo].
  Future<void> _startNavigation(
    _NavTarget target, {
    TravelRoute? route,
    TravelMode mode = TravelMode.walking,
    geo.Position? position,
    _NavTarget? thenBikeTo,
  }) async {
    if (_mapboxMap == null) return;
    // Heading somewhere else pauses the tour.
    final run = _run;
    if (run != null && !run.paused && !identical(target, _tourNav)) {
      run.pause();
      _tourNav = null;
    }
    await _endNavigation(resetView: false);
    if (!mounted) return;
    setState(() {
      _nav = target;
      _bikeTo = thenBikeTo;
      _travelMode = route?.mode ?? mode;
      _routing = true;
      _locationNotice = null;
    });

    position = _lastKnownPosition ?? position;
    if (position == null) {
      final granted = await _ensureLocationPermission();
      if (granted) {
        try {
          position = await geo.Geolocator.getCurrentPosition(desiredAccuracy: geo.LocationAccuracy.high);
        } catch (_) {}
      }
    }
    if (!mounted || _nav != target) return;
    if (position == null) {
      setState(() {
        _nav = null;
        _routing = false;
        _travelMode = TravelMode.walking;
        _bikeTo = null;
        _locationNotice = tr('Turn on location to get directions.', 'Hidupkan lokasi untuk mendapatkan arah.');
      });
      return;
    }

    final from = RoutePoint(position.latitude, position.longitude);
    // Walking includes the campus shortcuts (the best option, no choosing).
    route ??= await bestRoute(_directions, from, RoutePoint(target.lat, target.lng), mode);
    if (!mounted || _nav != target) return;
    if (route == null) {
      setState(() {
        _nav = null;
        _routing = false;
        _travelMode = TravelMode.walking;
        _bikeTo = null;
        _locationNotice = tr('No ${mode.routeNoun} found to ${target.name}. Try walking instead.', 'Tiada ${mode.routeNoun} ditemui ke ${target.name}. Cuba berjalan kaki.');
      });
      return;
    }
    _route = route;
    _travelMode = route.mode;
    _lastReroute = DateTime.now();
    await _setTrailPath(route.points);
    await _setShortcutStarts(route);
    _startTrailAnimation();
    await _addTargetRings(target);
    if (!mounted || _nav != target) return;

    setState(() {
      _routing = false;
      _is3DMode = true;
    });
    _updateNavigation(position);
    await _setExplorerMode(true);

    final next = _progress?.next;
    _cameraBearing = next != null ? DirectionsService.bearingBetween(from, next) : _cameraBearing;
    await _mapboxMap?.flyTo(_followCamera(position, zoomOffset: -0.3), MapAnimationOptions(duration: 1400));
  }

  void _updateNavigation(geo.Position position) {
    final nav = _nav;
    final route = _route;
    if (nav == null || route == null || _arrived) return;

    final here = RoutePoint(position.latitude, position.longitude);
    final progress = DirectionsService.progress(route, here);
    final direct = DirectionsService.distanceBetween(here, RoutePoint(nav.lat, nav.lng));
    if (!mounted) return;
    // Distances for the travel mode (see TravelMode); walking as before.
    final check = NavigationCheck.at(route, progress, direct);
    setState(() {
      _progress = progress;
      _directMeters = direct;
      if (check.nearby) _nearby = true;
      if (check.parkAndWalk) _parkAndWalk = true;
    });
    // The trail starts where the player is, so it shrinks as they walk.
    _setTrailPath(progress.remainingPath);
    _setShortcutStarts(route, progress.nextIndex);

    if (check.arrived) {
      _arrive();
      return;
    }

    // Wandered off a real route: ask for a new one (at most every 20 s).
    if (check.offRoute && DateTime.now().difference(_lastReroute) > const Duration(seconds: 20)) {
      _reroute(here, nav);
    }
  }

  /// Driving, close to the place: walking navigation for the last part.
  void _parkAndWalkNow(_NavTarget nav) {
    _startNavigation(nav, mode: TravelMode.walking);
  }

  Future<void> _reroute(RoutePoint from, _NavTarget nav) async {
    _lastReroute = DateTime.now();
    final mode = _route?.mode ?? TravelMode.walking;
    // Walking includes the campus shortcuts again; the best option is taken.
    final route = await bestRoute(_directions, from, RoutePoint(nav.lat, nav.lng), mode);
    // No new car route: keep following the current one.
    if (!mounted || _nav != nav || route == null) return;
    _route = route;
    await _setTrailPath(route.points);
    await _setShortcutStarts(route);
  }

  void _onStyleLoaded(StyleLoadedEventData data) {
    if (!_styleReady.isCompleted) {
      _styleReady.complete();
      return;
    }
    // The style was swapped (e.g. dark mode): put the trail back.
    _trailReady = false;
    _setupTrail().then((_) {
      final route = _route;
      if (route != null) {
        _setTrailPath(_progress?.remainingPath ?? route.points);
        _setShortcutStarts(route, _progress?.nextIndex ?? 0);
      }
    });
  }

  /// Shortcut badges go above the place pins (a shortcut often starts right
  /// by a place) and stay under the player, which is added later.
  Future<void> _raiseShortcutStarts() async {
    final map = _mapboxMap;
    final pins = _questAnnotationManager?.id;
    if (map == null || pins == null) return;
    try {
      if (!await map.style.styleLayerExists(_shortcutStartLayer)) return;
      if (!await map.style.styleLayerExists(pins)) return;
      await map.style.moveStyleLayer(_shortcutStartLayer, LayerPosition(above: pins));
    } catch (_) {}
  }

  /// Adds the trail's images, source and layers to the map style (once):
  /// a soft green glow, a dark-green edge, a bright core, a thin shine,
  /// sliding chevrons and gold star coins.
  Future<void> _setupTrail() async {
    final map = _mapboxMap;
    if (map == null || _trailReady) return;
    try {
      final style = map.style;
      final chevron = await createTrailChevron(pixelRatio: _pixelRatio);
      final coin = await createTrailCoin(pixelRatio: _pixelRatio);
      await style.addStyleImage(
        _trailChevronImage,
        _pixelRatio,
        MbxImage(width: chevron.width, height: chevron.height, data: chevron.bytes),
        false,
        [],
        [],
        null,
      );
      await style.addStyleImage(
        _trailCoinImage,
        _pixelRatio,
        MbxImage(width: coin.width, height: coin.height, data: coin.bytes),
        false,
        [],
        [],
        null,
      );
      for (final (id, stairs) in [(_shortcutStairsImage, true), (_shortcutPathImage, false)]) {
        final badge = await createShortcutBadge(stairs: stairs, dark: _isDark, pixelRatio: _pixelRatio);
        await style.addStyleImage(
          id,
          _pixelRatio,
          MbxImage(width: badge.width, height: badge.height, data: badge.bytes),
          false,
          [],
          [],
          null,
        );
      }
      await style.addSource(GeoJsonSource(id: _trailSource, data: _emptyGeoJson));
      await style.addLayer(LineLayer(
        id: _trailGlowLayer,
        sourceId: _trailSource,
        lineColor: const Color(0xFF34D399).toARGB32(),
        lineWidth: 26,
        lineBlur: 14,
        lineOpacity: 0.55,
        lineCap: LineCap.ROUND,
        lineJoin: LineJoin.ROUND,
      ));
      await style.addLayer(LineLayer(
        id: 'umsquest-trail-edge',
        sourceId: _trailSource,
        lineColor: const Color(0xFF0B6B49).toARGB32(),
        lineWidth: 12,
        lineCap: LineCap.ROUND,
        lineJoin: LineJoin.ROUND,
      ));
      await style.addLayer(LineLayer(
        id: 'umsquest-trail-core',
        sourceId: _trailSource,
        lineColor: const Color(0xFF2BC07E).toARGB32(),
        lineWidth: 8,
        lineCap: LineCap.ROUND,
        lineJoin: LineJoin.ROUND,
      ));
      await style.addLayer(LineLayer(
        id: 'umsquest-trail-shine',
        sourceId: _trailSource,
        lineColor: const Color(0xFFC9F7DF).toARGB32(),
        lineWidth: 2.2,
        lineOpacity: 0.85,
        lineCap: LineCap.ROUND,
        lineJoin: LineJoin.ROUND,
      ));
      await style.addLayer(SymbolLayer(
        id: _trailArrowLayer,
        sourceId: _trailSource,
        symbolPlacement: SymbolPlacement.LINE,
        symbolSpacing: _trailSpacing,
        iconImage: _trailChevronImage,
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
        iconKeepUpright: false,
        iconRotationAlignment: IconRotationAlignment.MAP,
        iconPitchAlignment: IconPitchAlignment.MAP,
        iconOffset: [0.0, 0.0],
      ));
      await style.addLayer(SymbolLayer(
        id: 'umsquest-trail-coins',
        sourceId: _trailSource,
        symbolPlacement: SymbolPlacement.LINE,
        symbolSpacing: 170,
        iconImage: _trailCoinImage,
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
        iconRotationAlignment: IconRotationAlignment.VIEWPORT,
        iconPitchAlignment: IconPitchAlignment.VIEWPORT,
      ));
      // Route selection: the other route options, grey, under the trail,
      // with a wide invisible line on top to make them easy to tap.
      await style.addSource(GeoJsonSource(id: _altSource, data: _emptyGeoJson));
      await style.addLayerAt(
        LineLayer(
          id: 'umsquest-route-alts-casing',
          sourceId: _altSource,
          lineColor: RouteLineColors.casing(_isDark).toARGB32(),
          lineWidth: 10,
          lineCap: LineCap.ROUND,
          lineJoin: LineJoin.ROUND,
        ),
        LayerPosition(below: _trailGlowLayer),
      );
      await style.addLayerAt(
        LineLayer(
          id: 'umsquest-route-alts-line',
          sourceId: _altSource,
          lineColor: RouteLineColors.line(_isDark).toARGB32(),
          lineWidth: 6,
          lineCap: LineCap.ROUND,
          lineJoin: LineJoin.ROUND,
        ),
        LayerPosition(below: _trailGlowLayer),
      );
      // Campus shortcuts, drawn like walkways under every route: a green
      // edge, the pale path on it, and stairs as rungs.
      await style.addSource(GeoJsonSource(id: _shortcutLineSource, data: _emptyGeoJson));
      await style.addLayerAt(
        LineLayer(
          id: 'umsquest-shortcut-edge',
          sourceId: _shortcutLineSource,
          lineColor: ShortcutArt.edge(_isDark).toARGB32(),
          lineOpacity: ShortcutArt.edgeOpacity(_isDark),
          lineWidthExpression: ShortcutArt.widthByZoom(ShortcutArt.edgeWidths),
          lineCap: LineCap.ROUND,
          lineJoin: LineJoin.ROUND,
        ),
        LayerPosition(below: 'umsquest-route-alts-casing'),
      );
      await style.addLayerAt(
        LineLayer(
          id: 'umsquest-shortcut-path',
          sourceId: _shortcutLineSource,
          filter: ['!=', ['get', 'type'], 'stairs'],
          lineColorExpression: ShortcutArt.pathColorByType(_isDark),
          lineWidthExpression: ShortcutArt.widthByZoom(ShortcutArt.pathWidths),
          lineCap: LineCap.ROUND,
          lineJoin: LineJoin.ROUND,
        ),
        LayerPosition(below: 'umsquest-route-alts-casing'),
      );
      await style.addLayerAt(
        LineLayer(
          id: 'umsquest-shortcut-steps',
          sourceId: _shortcutLineSource,
          filter: ['==', ['get', 'type'], 'stairs'],
          lineColor: ShortcutArt.path(_isDark).toARGB32(),
          lineWidthExpression: ShortcutArt.widthByZoom(ShortcutArt.pathWidths),
          lineDasharray: ShortcutArt.steps,
          lineCap: LineCap.BUTT,
          lineJoin: LineJoin.ROUND,
        ),
        LayerPosition(below: 'umsquest-route-alts-casing'),
      );
      // Where each shortcut on the shown route starts.
      await style.addSource(GeoJsonSource(id: _shortcutStartSource, data: _emptyGeoJson));
      await style.addLayer(SymbolLayer(
        id: _shortcutStartLayer,
        sourceId: _shortcutStartSource,
        iconImageExpression: ['match', ['get', 'icon'], 'stairs', _shortcutStairsImage, _shortcutPathImage],
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
        iconRotationAlignment: IconRotationAlignment.VIEWPORT,
        iconPitchAlignment: IconPitchAlignment.VIEWPORT,
      ));
      _shortcutStartsKey = null;
      await _raiseShortcutStarts();
      await style.addLayer(LineLayer(
        id: _altHitLayer,
        sourceId: _altSource,
        lineColor: Colors.black.toARGB32(),
        lineOpacity: 0.01,
        lineWidth: 30,
      ));
      if (!_routeTapAdded) {
        _routeTapAdded = true;
        map.addInteraction(
          TapInteraction(
            FeaturesetDescriptor(layerId: _altHitLayer),
            (feature, _) {
              final index = feature.properties['index'];
              if (index is num) _choice?.selection.selectRoute(index.toInt());
            },
            radius: 4,
          ),
          interactionID: 'umsquest-route-alt-tap',
        );
      }
      _trailReady = true;
      _drawShortcutNetwork();
      // A style swap (dark mode) during the route selection: draw it again.
      if (_choice != null) _drawRouteChoice();
      if (_tour != null) _drawTour();
    } catch (error) {
      debugPrint('Navigation trail unavailable: $error');
    }
  }

  /// Every active campus shortcut as a faint dashed line (kept up to date).
  Future<void> _drawShortcutNetwork() async {
    final map = _mapboxMap;
    if (map == null || !_trailReady || !mounted) return;
    final data = jsonEncode({
      'type': 'FeatureCollection',
      'features': shortcutNetworkFeatures(CampusPathsService.instance.graph.value),
    });
    try {
      await map.style.setStyleSourceProperty(_shortcutLineSource, 'data', data);
    } catch (_) {}
  }

  /// A badge where each shortcut on [route] starts, from point [fromIndex]
  /// on (the part still ahead). Null clears them.
  Future<void> _setShortcutStarts(TravelRoute? route, [int fromIndex = 0]) async {
    final map = _mapboxMap;
    if (map == null || !_trailReady) return;
    final features = shortcutStartFeatures(route, fromIndex: fromIndex);
    final data = jsonEncode({'type': 'FeatureCollection', 'features': features});
    // Unchanged on most position updates: don't touch the map then.
    if (data == _shortcutStartsKey) return;
    _shortcutStartsKey = data;
    try {
      await map.style.setStyleSourceProperty(_shortcutStartSource, 'data', data);
    } catch (_) {}
  }

  /// Shows [points] as the trail (null or too short = hide it).
  Future<void> _setTrailPath(List<RoutePoint>? points) async {
    final map = _mapboxMap;
    if (map == null || !_trailReady) return;
    final data = points == null || points.length < 2
        ? _emptyGeoJson
        : jsonEncode({
            'type': 'Feature',
            'properties': <String, dynamic>{},
            'geometry': {
              'type': 'LineString',
              'coordinates': [
                for (final p in points) [p.lng, p.lat],
              ],
            },
          });
    try {
      await map.style.setStyleSourceProperty(_trailSource, 'data', data);
    } catch (_) {}
  }

  /// Slides the chevrons towards the destination and gently pulses the glow.
  /// One map update per frame, and never more than one at a time.
  void _startTrailAnimation() {
    _trailTimer?.cancel();
    _trailTimer = Timer.periodic(const Duration(milliseconds: 70), (timer) async {
      final map = _mapboxMap;
      if (map == null || !mounted || (_nav == null && _choice == null && _tour == null)) {
        timer.cancel();
        return;
      }
      if (_trailBusy || !_trailReady) return;
      _trailBusy = true;
      try {
        // Moving exactly one spacing then wrapping looks like an endless flow.
        // Faster on a bike and in a car.
        final mode = _choice?.selection.mode ?? _tour?.mode ?? _travelMode;
        _trailOffset = (_trailOffset + 2.4 * mode.arrowSpeed) % _trailSpacing;
        await map.style.setStyleLayerProperty(_trailArrowLayer, 'icon-offset', [_trailOffset, 0.0]);
        _trailTick++;
        if (_trailTick % 3 == 0) {
          final glow = 0.45 + 0.2 * math.sin(_trailTick / 6);
          await map.style.setStyleLayerProperty(_trailGlowLayer, 'line-opacity', glow);
        }
      } catch (_) {
        // The map was closed mid-update.
      } finally {
        _trailBusy = false;
      }
    });
  }

  /// A pulsing gold ring under the destination pin.
  Future<void> _addTargetRings(_NavTarget target) async {
    final manager = _pulseCircleManager;
    if (manager == null) return;
    try {
      // A soft golden glow on the ground, with a pulsing ring on top.
      final glow = await manager.create(
        CircleAnnotationOptions(
          geometry: Point(coordinates: Position(target.lng, target.lat)),
          circleRadius: 46,
          circleColor: const Color(0xFFFFD45C).toARGB32(),
          circleOpacity: 0.5,
          circleBlur: 0.9,
        ),
      );
      _targetRings.add(glow);
      final ring = await manager.create(
        CircleAnnotationOptions(
          geometry: Point(coordinates: Position(target.lng, target.lat)),
          circleRadius: 24,
          circleColor: const Color(0xFFFFC83D).toARGB32(),
          circleOpacity: 0.3,
          circleStrokeColor: const Color(0xFFF2B705).toARGB32(),
          circleStrokeWidth: 2.5,
        ),
      );
      _targetRings.add(ring);
      _pulseCircles.add(ring);
      if (_pulseTimer == null || !_pulseTimer!.isActive) _startPulseAnimation();
    } catch (_) {}
  }

  Future<void> _arrive() async {
    final nav = _nav;
    if (nav == null || _arrived) return;
    // On tour: the tour's start passes straight on, its end finishes it, a
    // stop counts as visited (its card follows the celebration).
    final run = _run;
    if (run != null && !run.paused && identical(nav, _tourNav)) {
      if (run.current?.kind != TourTargetKind.stop) {
        _arrived = true;
        run.arrived();
        run.ended ? _finishTour() : _goToTourTarget();
        return;
      }
      run.arrived();
    }
    _arrived = true;
    final userId = context.read<AuthService>().currentUser?.uid;
    final firstTime = await _discoveries.markDiscovered(userId, nav.id);
    if (!mounted || _nav != nav) return;
    setState(() => _discovery = _Discovery(nav, firstTime));
  }

  /// Stops navigation and clears the route. With [resetView], the camera
  /// goes back to the flat 2D map.
  Future<void> _endNavigation({bool resetView = true}) async {
    final wasNavigating = _nav != null;
    _nav = null;
    _route = null;
    _progress = null;
    _directMeters = null;
    _routing = false;
    _nearby = false;
    _arrived = false;
    _followPaused = false;
    _discovery = null;
    _parkAndWalk = false;
    _travelMode = TravelMode.walking;
    _bikeTo = null;
    _trailTimer?.cancel();
    await _setTrailPath(null);
    await _setShortcutStarts(null);
    for (final ring in List.of(_targetRings)) {
      _pulseCircles.remove(ring);
      try {
        await _pulseCircleManager?.delete(ring);
      } catch (_) {}
    }
    _targetRings.clear();
    if (!mounted) return;
    if (wasNavigating && resetView) {
      setState(() => _is3DMode = false);
      await _setExplorerMode(false);
      final position = _lastKnownPosition;
      await _mapboxMap?.flyTo(
        CameraOptions(
          center: position == null ? null : Point(coordinates: Position(position.longitude, position.latitude)),
          zoom: 17,
          pitch: 0,
          bearing: 0,
        ),
        MapAnimationOptions(duration: 900),
      );
    }
    if (mounted) setState(() {});
  }

  /// Shows the rest of the chosen route from higher up, still facing the
  /// way to go; the recenter button resumes following.
  Future<void> _showRouteOverview() async {
    final nav = _nav;
    final map = _mapboxMap;
    final position = _lastKnownPosition;
    if (nav == null || map == null || position == null) return;
    setState(() => _followPaused = true);
    final route = _route;
    final path = _progress?.remainingPath ?? route?.points ?? const <RoutePoint>[];
    final coordinates = <Point>[
      Point(coordinates: Position(position.longitude, position.latitude)),
      Point(coordinates: Position(nav.lng, nav.lat)),
      for (var i = 0; i < path.length; i += math.max(1, path.length ~/ 80))
        Point(coordinates: Position(path[i].lng, path[i].lat)),
    ];
    try {
      // Room for the banner above and the buttons below.
      final camera = await map.cameraForCoordinatesPadding(
        coordinates,
        CameraOptions(pitch: 40, bearing: _cameraBearing),
        MbxEdgeInsets(top: 150, left: 56, bottom: 170, right: 56),
        _followZoom,
        null,
      );
      if (_nav != nav) return;
      await map.flyTo(
        CameraOptions(center: camera.center, zoom: camera.zoom, pitch: 40, bearing: _cameraBearing),
        MapAnimationOptions(duration: 900),
      );
    } catch (_) {
      // The map was closed meanwhile.
    }
  }

  /// "View Quest" / "View Place" from the nearby card or the celebration.
  void _openTargetCard(_NavTarget nav) {
    final quest = nav.quest;
    final location = nav.location;
    if (quest != null) {
      _showQuestCard(quest);
    } else if (location != null) {
      _showLocationCard(location);
    }
  }


  Future<void> _toggle3DMode() async {
    final nextIs3D = !_is3DMode;
    setState(() => _is3DMode = nextIs3D);
    await _setExplorerMode(nextIs3D);

    final mapboxMap = _mapboxMap;
    if (mapboxMap == null) return;

    if (nextIs3D && _lastKnownPosition != null) {
      final position = _lastKnownPosition!;
      final heading = position.heading.isNaN ? 0.0 : position.heading;
      await mapboxMap.flyTo(
        CameraOptions(
          center: Point(coordinates: Position(position.longitude, position.latitude)),
          zoom: _followZoom,
          pitch: _followPitch,
          bearing: heading,
        ),
        MapAnimationOptions(duration: 800),
      );
    } else {
      await mapboxMap.flyTo(
        CameraOptions(zoom: _initialZoom, pitch: 0, bearing: 0),
        MapAnimationOptions(duration: 800),
      );
    }
  }

  // ---------------------------------------------------------------------
  // Recenter button (still a manual one-off fetch -- independent of the
  // continuous tracking stream above, so it works even if the stream
  // hasn't produced a fix yet)
  // ---------------------------------------------------------------------

  Future<bool> _ensureLocationPermission() async {
    var status = await Permission.locationWhenInUse.status;

    if (status.isDenied) {
      status = await Permission.locationWhenInUse.request();
    }

    if (status.isPermanentlyDenied || status.isDenied) {
      return false;
    }

    final serviceEnabled = await geo.Geolocator.isLocationServiceEnabled();
    return serviceEnabled;
  }

  Future<void> _recenterOnUser() async {
    if (_mapboxMap == null) return;

    // While navigating, recenter means "follow me again".
    final navPosition = _lastKnownPosition;
    if (_nav != null && navPosition != null) {
      setState(() => _followPaused = false);
      _cameraBearing = _followBearing(navPosition);
      await _mapboxMap!.flyTo(_followCamera(navPosition), MapAnimationOptions(duration: 700));
      return;
    }

    setState(() {
      _isLocating = true;
      _locationNotice = null;
    });

    try {
      final granted = await _ensureLocationPermission();

      if (!granted) {
        setState(() {
          _locationNotice = tr('Turn on location permission to recenter on your position.', 'Hidupkan kebenaran lokasi untuk kembali ke kedudukan anda.');
        });
        return;
      }

      final position = await geo.Geolocator.getCurrentPosition(
        desiredAccuracy: geo.LocationAccuracy.high,
      );

      await _mapboxMap!.flyTo(
        CameraOptions(
          center: Point(
            coordinates: Position(position.longitude, position.latitude),
          ),
          zoom: _is3DMode ? _followZoom : 17,
        ),
        MapAnimationOptions(duration: 900),
      );
    } catch (error) {
      setState(() {
        _locationNotice = tr('Could not find your location. ${friendlyError(error)}', 'Lokasi anda tidak dapat ditemui. ${friendlyError(error)}');
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLocating = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final isDark = context.watch<ThemeService>().isDarkMode;
    _pixelRatio = MediaQuery.devicePixelRatioOf(context);
    _screenHeight = MediaQuery.sizeOf(context).height;
    _isDark = isDark;
    if (_bikeBadgeShown != _bikeBadgeWanted) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _refreshBikeBadges());
    }
    if (context.watch<LanguageService>().code != _pinLanguage) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _refreshPinNames());
    }

    final nav = _nav;
    final navigating = nav != null;
    // Driving and close: the park-and-walk card instead of the nearby card.
    final showParkCard = navigating && _parkAndWalk && !_routing && _discovery == null;
    final showNearbyCard = navigating && _nearby && !showParkCard && !_routing && _discovery == null;
    final showCard = showNearbyCard || showParkCard;
    final profile = context.read<AuthService>().userProfile;
    // Bottom buttons sit above the home bar / gesture bar on phones that have one.
    final bottomGap = math.max(32.0, MediaQuery.viewPaddingOf(context).bottom + 16);
    final choice = _choice;
    final tour = _tour;
    // Choosing a route or looking at a tour: only the map and its panel.
    final choosing = choice != null || tour != null;
    final run = _run;
    final onTour = run != null && navigating && identical(nav, _tourNav);
    // At a tour stop, after the celebration: the stop card.
    final tourCard = run != null && run.atStop && !run.paused && !navigating && _discovery == null;

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          MapWidget(
            key: const ValueKey('umsquest_campus_map'),
            styleUri: isDark ? MapboxConfig.campusStyleUriDark : MapboxConfig.campusStyleUri,
            cameraOptions: CameraOptions(
              center: _umsCenter,
              zoom: _initialZoom,
              pitch: 0,
              bearing: 0,
            ),
            onMapCreated: _onMapCreated,
            onStyleLoadedListener: _onStyleLoaded,
          ),

          // Top: the back button (left) and exploration progress (right) in
          // one row, with any notice underneath, so nothing covers anything.
          if (!navigating && !choosing)
            Positioned(
              top: 16,
              left: 16,
              right: 16,
              child: SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Only when the map was pushed on top of another
                            // screen (i.e. opened from the dashboard).
                            if (Navigator.of(context).canPop()) ...[
                              FloatingActionButton(
                                heroTag: 'umsquest_map_back',
                                mini: true,
                                backgroundColor: colors.cardBackground,
                                foregroundColor: AppColors.brandGreen,
                                onPressed: () => Navigator.of(context).pop(),
                                child: const AppIcon(Icons.arrow_back),
                              ),
                              const SizedBox(height: 10),
                            ],
                            if (run == null)
                              MapToursButton(onPressed: _openTours)
                            else if (run.paused)
                              MapResumeTourButton(run: run, onPressed: _resumeTour),
                          ],
                        ),
                        const SizedBox(width: 12),
                        // Shrinks rather than overflows on a 320 px phone with large text.
                        Expanded(
                          child: Align(
                            alignment: Alignment.topRight,
                            child: _totalQuests == 0
                                ? null
                                : FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.topRight,
                                    child: ExplorationProgressCard(
                                      colors: colors,
                                      completed: _completedQuests,
                                      total: _totalQuests,
                                      xp: _earnedXp,
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                    if (_locationNotice != null || _contentLoadError != null) ...[
                      const SizedBox(height: 8),
                      MapInfoBanner(colors: colors, message: _contentLoadError ?? _locationNotice!),
                    ],
                  ],
                ),
              ),
            ),

          // Navigation banner: where to go, how far, which way.
          if (navigating)
            Positioned(
              top: 12,
              left: 12,
              right: 12,
              child: SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildBanner(nav),
                    if (onTour) ...[
                      const SizedBox(height: 8),
                      TourBar(
                        run: run,
                        locations: _tourLocations,
                        onSkip: () => _tourHeadOn((r) => r.skip()),
                        onPause: _pauseTour,
                      ),
                    ],
                  ],
                ),
              ),
            ),

          // Bottom-left: distance left while walking, else "You · Near ...".
          if (navigating && !showCard && _route != null && _progress != null)
            Positioned(
              left: 16,
              right: 16 + 56 + 12,
              bottom: bottomGap,
              child: Align(
                alignment: Alignment.bottomLeft,
                child: NavDistanceCard(
                  distance: formatDistance(_progress!.remainingMeters),
                  time: formatTravelTime(_progress!.remainingMeters, _route!.metersPerSecond),
                  straightLine: _route!.isStraightLine,
                  icon: _travelMode.icon,
                ),
              ),
            )
          else if (!navigating && !choosing && !tourCard && _nearPlace != null && profile != null)
            Positioned(
              left: 16,
              // Stops before the My-location button on narrow phones.
              right: 16 + 56 + 12,
              bottom: bottomGap,
              child: Align(
                alignment: Alignment.bottomLeft,
                child: PlayerPlaceChip(
                  photoBase64: profile.photoBase64,
                  initial: profile.displayName.isNotEmpty ? profile.displayName[0].toUpperCase() : 'E',
                  avatarColor: AppColors.avatarFill(isStudent: profile.userType == UserType.student),
                  place: _nearPlace!,
                ),
              ),
            ),

          if (!showCard && !choosing && !tourCard) ...[
            Positioned(
              right: 16,
              bottom: bottomGap + 64,
              child: navigating
                  ? FloatingActionButton(
                      heroTag: 'umsquest_route_overview',
                      mini: true,
                      backgroundColor: colors.cardBackground,
                      foregroundColor: AppColors.brandGreen,
                      onPressed: _showRouteOverview,
                      tooltip: tr('See the whole route', 'Lihat seluruh laluan'),
                      child: const AppIcon(Icons.alt_route_rounded),
                    )
                  : FloatingActionButton(
                      heroTag: 'umsquest_3d_toggle',
                      mini: true,
                      backgroundColor: colors.cardBackground,
                      foregroundColor: AppColors.brandGreen,
                      onPressed: _toggle3DMode,
                      tooltip: _is3DMode ? tr('Switch to 2D map view', 'Tukar ke paparan peta 2D') : tr('Switch to 3D follow view', 'Tukar ke paparan ikut 3D'),
                      child: AppIcon(_is3DMode ? Icons.map_outlined : Icons.view_in_ar),
                    ),
            ),
            Positioned(
              right: 16,
              bottom: bottomGap,
              child: FloatingActionButton(
                heroTag: 'umsquest_recenter',
                backgroundColor: colors.cardBackground,
                foregroundColor: AppColors.brandGreen,
                onPressed: _isLocating ? null : _recenterOnUser,
                tooltip: navigating ? tr('Follow me', 'Ikut saya') : tr('My location', 'Lokasi saya'),
                child: _isLocating
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : AppIcon(navigating ? Icons.navigation_rounded : Icons.my_location),
              ),
            ),
          ],

          // At a tour stop: its quests, then on.
          if (tourCard)
            Positioned(
              left: 12,
              right: 12,
              bottom: 16,
              child: SafeArea(
                top: false,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: TourStopCard(
                      run: run,
                      locations: _tourLocations,
                      quests: switch (TourRun.locationOf(run.current, _tourLocations)) {
                        final location? => _questsAtLocation(location),
                        null => const [],
                      },
                      busy: _tourBusy,
                      onDoQuest: _doTourQuest,
                      onNext: () => _tourHeadOn((r) => r.next()),
                      onPause: _pauseTour,
                    ),
                  ),
                ),
              ),
            ),

          // Close to the place: what's here and a button to play it.
          if (showNearbyCard)
            Positioned(
              left: 12,
              right: 12,
              bottom: 16,
              child: SafeArea(top: false, child: _buildNearbyCard(nav)),
            ),

          // Driving and close: park, then walk the last part.
          if (showParkCard)
            Positioned(
              left: 12,
              right: 12,
              bottom: 16,
              child: SafeArea(
                top: false,
                child: ParkAndWalkCard(
                  name: nav.name,
                  distance: formatDistance(_directMeters ?? 0),
                  onWalk: () => _parkAndWalkNow(nav),
                ),
              ),
            ),

          // Back while choosing a route or a tour: cancel, back to the map.
          PopScope(
            canPop: !choosing,
            onPopInvokedWithResult: (didPop, _) {
              if (didPop) return;
              if (_choice != null) _closeRouteChoice(cancelled: true);
              if (_tour != null) _closeTour(cancelled: true);
            },
            child: const SizedBox.shrink(),
          ),

          // A tour: its stops, totals and Start under the map.
          if (tour != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: TourPreviewPanel(
                    key: ObjectKey(tour),
                    preview: tour,
                    onStart: _startTour,
                    onCancel: () => _closeTour(cancelled: true),
                    onHeightChanged: (height) {
                      if (_tour != tour) return;
                      _tourPanelHeight = height;
                      _scheduleTourFit();
                    },
                  ),
                ),
              ),
            ),

          // Choosing a route: the options under the map.
          if (choice != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _buildRouteChoicePanel(choice),
            ),

          // Arrived: the celebration.
          if (_discovery != null) Positioned.fill(child: _buildDiscovery(_discovery!)),
        ],
      ),
    );
  }

  Widget _buildRouteChoicePanel(_RouteChoice choice) {
    return Align(
      alignment: Alignment.bottomCenter,
      // Tablets: a panel of phone width, centred.
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: RoutePreviewPanel(
          key: ObjectKey(choice),
          selection: choice.selection,
          destinationName: choice.target.name,
          destinationIcon: choice.target.icon,
          showCarNote: choice.showCarNote,
          bikeRental: choice.bikeRental,
          onStart: (mode, route) {
            _closeRouteChoice();
            _startNavigation(choice.target, route: route, position: choice.position);
          },
          onCancel: () => _closeRouteChoice(cancelled: true),
          onRetry: _retryRouteChoice,
          onHeightChanged: (height) {
            if (_choice != choice) return;
            _choicePanelHeight = height;
            _scheduleRouteChoiceFit();
          },
        ),
      ),
    );
  }

  Widget _buildBanner(_NavTarget nav) {
    final playable = nav.playableQuests;
    final direct = _directMeters;
    final route = _route;
    final progress = _progress;
    final position = _lastKnownPosition;

    String title;
    String subtitle;
    if (_routing || route == null || progress == null) {
      title = tr('Head to ${nav.name}', 'Menuju ke ${nav.name}');
      subtitle = tr('Finding a ${_travelMode.routeNoun}...', 'Mencari ${_travelMode.routeNoun}...');
    } else if (_parkAndWalk) {
      title = tr('You\u2019re close', 'Anda sudah dekat');
      subtitle = tr('Park, then walk', 'Letak kenderaan, kemudian berjalan');
    } else if (_nearby) {
      title = playable.isNotEmpty ? tr('Quest Nearby!', 'Misi Berdekatan!') : tr('Almost there!', 'Hampir sampai!');
      subtitle = tr('${nav.name} is ${formatDistance(direct ?? progress.remainingMeters)} away', '${formatDistance(direct ?? progress.remainingMeters)} lagi ke ${nav.name}');
    } else {
      title = tr('Head to ${nav.name}', 'Menuju ke ${nav.name}');
      subtitle = '${formatDistance(progress.remainingMeters)} • ${formatTravelTime(progress.remainingMeters, route.metersPerSecond)}';
    }

    var arrow = 0.0;
    if (progress != null && position != null) {
      arrow = DirectionsService.bearingBetween(RoutePoint(position.latitude, position.longitude), progress.next) - _cameraBearing;
    }

    return NavigationBanner(
      title: title,
      subtitle: subtitle,
      modeIcon: _travelMode.icon,
      arrowDegrees: arrow,
      nearby: _nearby || _parkAndWalk,
      loading: _routing,
      // On tour, closing navigation pauses the tour.
      onClose: _run != null && identical(nav, _tourNav) ? _pauseTour : _endNavigation,
    );
  }

  Widget _buildNearbyCard(_NavTarget nav) {
    final playable = nav.playableQuests;
    final String label;
    if (nav.quest != null) {
      label = tr('View Quest', 'Lihat Misi');
    } else if (playable.length == 1) {
      label = tr('View Quest', 'Lihat Misi');
    } else if (playable.isNotEmpty) {
      label = tr('View ${playable.length} Quests', 'Lihat ${playable.length} Misi');
    } else {
      label = tr('View Place', 'Lihat Tempat');
    }
    return NearbyPlaceCard(
      name: nav.name,
      category: nav.category,
      icon: nav.icon,
      distance: tr('${formatDistance(_directMeters ?? 0)} away', '${formatDistance(_directMeters ?? 0)} dari sini'),
      description: nav.description,
      thumb: nav.thumb,
      buttonLabel: label,
      onPressed: () => _openTargetCard(nav),
    );
  }

  Widget _buildDiscovery(_Discovery discovery) {
    final nav = discovery.target;
    final bikeTo = _bikeTo;
    final playable = nav.playableQuests;
    final xp = playable.fold<int>(0, (sum, q) => sum + q.xpReward);
    final allDone = nav.quests.isNotEmpty && nav.quests.every((q) => q.state == 'completed');

    final opening = discovery.firstTime ? tr('You\u2019ve discovered a new place on campus!', 'Anda telah menemui tempat baharu di kampus!') : tr('You\u2019re at ${nav.name}.', 'Anda berada di ${nav.name}.');

    // A tour stop: Do quest, or carry on to the stop card.
    final run = _run;
    if (run != null && run.atStop && identical(nav, _tourNav)) {
      return DiscoveryOverlay(
        name: nav.name,
        icon: nav.icon,
        thumb: nav.thumb,
        firstTime: discovery.firstTime,
        message: '$opening ${tr('Stop ${run.stopNumber} of ${run.stopCount} on your tour.', 'Hentian ${run.stopNumber} daripada ${run.stopCount} dalam lawatan anda.')}',
        rewardText: xp > 0 ? tr('Up to +$xp XP here', 'Sehingga +$xp XP di sini') : null,
        primaryLabel: playable.isEmpty ? null : (playable.length == 1 ? tr('Do quest', 'Buat misi') : tr('Do quests', 'Buat misi')),
        onPrimary: () async {
          await _endNavigation();
          if (mounted) await _doTourQuest();
        },
        continueLabel: tr('Continue', 'Teruskan'),
        onContinue: _endNavigation,
      );
    }
    final String follow;
    if (playable.length == 1) {
      follow = tr('A quest is waiting here. Complete it to earn XP, badges and rewards.', 'Satu misi sedang menanti di sini. Selesaikannya untuk meraih XP, lencana dan ganjaran.');
    } else if (playable.isNotEmpty) {
      follow = tr('${playable.length} quests are waiting here. Complete them to earn XP, badges and rewards.', '${playable.length} misi sedang menanti di sini. Selesaikannya untuk meraih XP, lencana dan ganjaran.');
    } else if (allDone) {
      follow = tr('You\u2019ve completed every quest here. Great exploring!', 'Anda telah menyelesaikan semua misi di sini. Hebat, penjelajah!');
    } else {
      follow = tr('Keep exploring to unlock more quests, badges and rewards.', 'Teruskan meneroka untuk membuka lebih banyak misi, lencana dan ganjaran.');
    }

    return DiscoveryOverlay(
      name: nav.name,
      icon: nav.icon,
      thumb: nav.thumb,
      firstTime: discovery.firstTime,
      message: '$opening $follow',
      rewardText: xp > 0 ? tr('Up to +$xp XP here', 'Sehingga +$xp XP di sini') : null,
      primaryLabel: bikeTo != null
          ? tr('Continue by bike to ${bikeTo.name}', 'Teruskan dengan basikal ke ${bikeTo.name}')
          : (playable.isEmpty ? null : (playable.length == 1 || nav.quest != null ? tr('View Quest', 'Lihat Misi') : tr('View Quests', 'Lihat Misi'))),
      onPrimary: bikeTo != null
          // At the bike rental place: cycle on to where the player was going.
          ? () => _startNavigation(bikeTo, mode: TravelMode.cycling)
          : () async {
              await _endNavigation();
              if (mounted) _openTargetCard(nav);
            },
      continueLabel: bikeTo != null ? tr('Not now', 'Bukan sekarang') : tr('Continue', 'Teruskan'),
      onContinue: _endNavigation,
    );
  }
}

/// A bike rental place's pin, redrawn when its badge changes.
/// A pin and where its name comes from (the place or quest, in the app's
/// current language).
class _NamedPin {
  _NamedPin(this.manager, this.annotation, this.name);
  final PointAnnotationManager manager;
  final PointAnnotation annotation;
  final String Function() name;
}

class _RentalPin {
  _RentalPin(this.annotation, this.icon, this.style);
  final PointAnnotation annotation;
  final IconData icon;
  final PinStyle style;
}

/// Where navigation is heading: a place (with its quests) or a quest's own
/// spot when it isn't at any listed place.
class _NavTarget {
  _NavTarget({
    required this.id,
    required this.name,
    required this.lat,
    required this.lng,
    required this.category,
    required this.icon,
    required this.description,
    this.thumb,
    this.location,
    this.quest,
    this.quests = const [],
  });

  factory _NavTarget.forLocation(CampusLocation location, List<CampusQuest> quests) => _NavTarget(
        id: 'location_${location.id}',
        name: location.name,
        lat: location.latitude,
        lng: location.longitude,
        category: location.categoryInfo.label,
        icon: location.categoryInfo.icon,
        description: location.description,
        thumb: location.coverThumbBytes,
        location: location,
        quests: quests,
      );

  factory _NavTarget.forQuest(CampusQuest quest) => _NavTarget(
        id: 'quest_${quest.id}',
        name: quest.name,
        lat: quest.latitude,
        lng: quest.longitude,
        category: questCategoryLabel(quest.mode),
        icon: questCategoryIcon(quest.mode),
        description: quest.description,
        quest: quest,
        quests: [quest],
      );

  final String id;
  final String name;
  final double lat;
  final double lng;
  final String category;
  final IconData icon;
  final String description;
  final Uint8List? thumb;
  final CampusLocation? location;
  final CampusQuest? quest;
  final List<CampusQuest> quests;

  /// Quests here the player can play now.
  List<CampusQuest> get playableQuests => quests.where((q) => q.state != 'completed' && q.state != 'locked').toList();
}

class _Discovery {
  const _Discovery(this.target, this.firstTime);
  final _NavTarget target;
  final bool firstTime;
}

/// The open route selection: where to, from where, and the options.
class _RouteChoice {
  _RouteChoice({
    required this.target,
    required this.position,
    required this.selection,
    required this.showCarNote,
    required this.cameraBefore,
    this.bikeRental,
  });

  final _NavTarget target;
  final geo.Position position;
  final RouteSelection selection;
  final bool showCarNote;

  /// Where the camera was, for Cancel.
  final CameraState? cameraBefore;
  final BikeRentalOffer? bikeRental;
}
