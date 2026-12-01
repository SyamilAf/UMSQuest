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
import '../map/mapbox_points.dart';
import '../models/campus_location.dart';
import '../models/campus_quest.dart';
import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../services/locations_service.dart';
import '../services/quest_progress_service.dart';
import '../services/directions_service.dart';
import '../services/discovery_service.dart';
import '../services/quests_service.dart';
import '../services/theme_service.dart';
import '../theme/app_colors.dart';
import '../widgets/location_info_card.dart';
import '../widgets/map_marker_art.dart';
import '../widgets/navigation_overlays.dart';
import '../widgets/quest_info_card.dart';
import '../widgets/quest_marker.dart';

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
  const CampusMapScreen({super.key, this.focusLocationId});

  /// Opens with the map centred on this location and its info card shown
  /// (e.g. from a "New location" notification).
  final String? focusLocationId;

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

  static const double _nearbyRadius = 70;
  static const double _arriveRadius = 25;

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
          const SnackBar(content: Text('That location is no longer on the map.')),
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
          _startNavigation(_NavTarget.forLocation(landmark, _questsAtLocation(landmark)));
        },
      ),
    );
  }

  @override
  void dispose() {
    _pulseTimer?.cancel();
    _trailTimer?.cancel();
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
      if (mounted) setState(() => _contentLoadError = 'Could not load campus locations: $error');
    }

    var quests = <CampusQuest>[];
    try {
      quests = await _questsService.fetchAllQuests();
      quests = await _progressService.questsForPlayer(userId, quests);
      // External users never see student-only quests -- not even as a
      // marker on the map. Same rule as the Quests tab and dashboard,
      // enforced independently here since the map fetches its own list.
      quests = quests.where((q) => !q.isStudentOnly || isStudent).toList();
      // Quests playable from anywhere have no place on the map.
      quests = quests.where((q) => q.hasMapPosition).toList();
    } catch (error) {
      if (mounted) setState(() => _contentLoadError = 'Could not load campus quests: $error');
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

    // Keep every pin visible; names that would collide are dropped instead.
    for (final manager in [landmarkManager, questManager]) {
      await manager.setIconAllowOverlap(true);
      await manager.setTextOptional(true);
    }

    // Each distinct pin is drawn once and reused.
    final images = <String, Uint8List>{};
    Future<Uint8List> pinImage(IconData icon, PinStyle style) async {
      final key = '${icon.codePoint}|${style.name}';
      return images[key] ??= await createPinImage(icon: icon, style: style, pixelRatio: pixelRatio);
    }

    // Places: each pin carries the state of the quests that happen there.
    final shownOnLandmark = <String>{};
    for (final location in locations) {
      final here = _questsAtLocation(location);
      shownOnLandmark.addAll(here.map((q) => q.id));
      final style = pinStyleForStates(here.map((q) => q.state));

      final annotation = await landmarkManager.create(
        _pinOptions(location.point, await pinImage(location.categoryInfo.icon, style), location.name),
      );
      _landmarkMarkers[annotation.id] = location;
      await _addPulse(circleManager, location.point, style);
    }

    // Quests that aren't at any listed place keep their own pin.
    for (final quest in quests.where((q) => !shownOnLandmark.contains(q.id))) {
      final style = pinStyleForStates([quest.state]);
      final annotation = await questManager.create(
        _pinOptions(quest.point, await pinImage(questPinIcon(quest.mode), style), quest.name),
      );
      _questMarkers[annotation.id] = quest;
      await _addPulse(circleManager, quest.point, style);
    }

    landmarkManager.addOnPointAnnotationClickListener(this);
    questManager.addOnPointAnnotationClickListener(this);

    if (_pulseCircles.isNotEmpty) _startPulseAnimation();
    if (mounted) _updateExplorationProgress();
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

  /// Quests that take place at a landmark: same rule as the admin portal's
  /// Location Management -- the quest's locationName matches, or the quest
  /// sits within 100 m (the app's GPS check-in radius). Uses the quests
  /// already on the map, so student-only quests stay hidden from visitors.
  List<CampusQuest> _questsAtLocation(CampusLocation location) {
    final name = location.name.trim().toLowerCase();
    final seen = <String>{};
    return _mapQuests.where((quest) {
      if (!seen.add(quest.id)) return false;
      // Linked in Quest Management: the quest's place or one of its checkpoints.
      if (quest.locationId == location.id) return true;
      if (quest.checkpoints.any((c) => c.locationId == location.id)) return true;
      if (name.isNotEmpty && quest.locationName.trim().toLowerCase() == name) return true;
      if (quest.latitude == 0 && quest.longitude == 0) return false;
      final metres = geo.Geolocator.distanceBetween(
        location.latitude,
        location.longitude,
        quest.latitude,
        quest.longitude,
      );
      return metres <= 100;
    }).toList();
  }

  void _showQuestCard(CampusQuest quest) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => QuestInfoCard(
        quest: quest,
        onNavigate: quest.hasMapPosition
            ? () {
                Navigator.of(sheetContext).pop();
                _startNavigation(_NavTarget.forQuest(quest));
              }
            : null,
      ),
    );
  }

  @override
  bool onPointAnnotationClick(PointAnnotation annotation) {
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
          _locationNotice = 'Location permission was not granted. '
              'You can still explore the map, but your position won\'t be shown.';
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
        _locationNotice = 'Could not enable your location: $error';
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
      await _mapboxMap?.flyTo(
        CameraOptions(center: point, zoom: _followZoom, pitch: _followPitch, bearing: _cameraBearing),
        MapAnimationOptions(duration: 600),
      );
    }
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
    final here = RoutePoint(position.latitude, position.longitude);
    CampusLocation? nearest;
    var best = double.infinity;
    for (final location in _landmarkMarkers.values) {
      final d = DirectionsService.distanceBetween(here, RoutePoint(location.latitude, location.longitude));
      if (d < best) {
        best = d;
        nearest = location;
      }
    }
    final label = nearest != null && best <= 150 ? 'Near ${nearest.name}' : 'Exploring UMS';
    if (label != _nearPlace && mounted) setState(() => _nearPlace = label);
  }

  // ---------------------------------------------------------------------
  // Navigation mode
  // ---------------------------------------------------------------------

  Future<void> _startNavigation(_NavTarget target) async {
    if (_mapboxMap == null) return;
    await _endNavigation(resetView: false);
    if (!mounted) return;
    setState(() {
      _nav = target;
      _routing = true;
      _locationNotice = null;
    });

    var position = _lastKnownPosition;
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
        _locationNotice = 'Turn on location to get walking directions.';
      });
      return;
    }

    final from = RoutePoint(position.latitude, position.longitude);
    final route = await _directions.walkingRoute(from, RoutePoint(target.lat, target.lng));
    if (!mounted || _nav != target) return;
    _route = route;
    _lastReroute = DateTime.now();
    await _setTrailPath(route.points);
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
    await _mapboxMap?.flyTo(
      CameraOptions(
        center: Point(coordinates: Position(position.longitude, position.latitude)),
        zoom: _followZoom - 0.3,
        pitch: _followPitch,
        bearing: _cameraBearing,
      ),
      MapAnimationOptions(duration: 1400),
    );
  }

  void _updateNavigation(geo.Position position) {
    final nav = _nav;
    final route = _route;
    if (nav == null || route == null || _arrived) return;

    final here = RoutePoint(position.latitude, position.longitude);
    final progress = DirectionsService.progress(route, here);
    final direct = DirectionsService.distanceBetween(here, RoutePoint(nav.lat, nav.lng));
    if (!mounted) return;
    setState(() {
      _progress = progress;
      _directMeters = direct;
      if (direct <= _nearbyRadius) _nearby = true;
    });
    // The trail starts where the player is, so it shrinks as they walk.
    _setTrailPath(progress.remainingPath);

    if (direct <= _arriveRadius) {
      _arrive();
      return;
    }

    // Wandered off a real walking route: ask for a new one (at most every 20 s).
    if (!route.isStraightLine &&
        progress.offRouteMeters > 40 &&
        DateTime.now().difference(_lastReroute) > const Duration(seconds: 20)) {
      _reroute(here, nav);
    }
  }

  Future<void> _reroute(RoutePoint from, _NavTarget nav) async {
    _lastReroute = DateTime.now();
    final route = await _directions.walkingRoute(from, RoutePoint(nav.lat, nav.lng));
    if (!mounted || _nav != nav) return;
    _route = route;
    await _setTrailPath(route.points);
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
      if (route != null) _setTrailPath(_progress?.remainingPath ?? route.points);
    });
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
      _trailReady = true;
    } catch (error) {
      debugPrint('Navigation trail unavailable: $error');
    }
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
      if (map == null || !mounted || _nav == null) {
        timer.cancel();
        return;
      }
      if (_trailBusy || !_trailReady) return;
      _trailBusy = true;
      try {
        // Moving exactly one spacing then wrapping looks like an endless flow.
        _trailOffset = (_trailOffset + 2.4) % _trailSpacing;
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
    _trailTimer?.cancel();
    await _setTrailPath(null);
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

  /// Shows the whole route from above; the recenter button resumes following.
  Future<void> _showRouteOverview() async {
    final nav = _nav;
    final position = _lastKnownPosition;
    if (nav == null || position == null) return;
    setState(() => _followPaused = true);
    final distance = DirectionsService.distanceBetween(RoutePoint(position.latitude, position.longitude), RoutePoint(nav.lat, nav.lng));
    final zoom = (17.6 - math.log(math.max(distance, 80) / 100) / math.ln2).clamp(14.5, 18.0).toDouble();
    await _mapboxMap?.flyTo(
      CameraOptions(
        center: Point(coordinates: Position((position.longitude + nav.lng) / 2, (position.latitude + nav.lat) / 2)),
        zoom: zoom,
        pitch: 40,
        bearing: _cameraBearing,
      ),
      MapAnimationOptions(duration: 900),
    );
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
      await _mapboxMap!.flyTo(
        CameraOptions(
          center: Point(coordinates: Position(navPosition.longitude, navPosition.latitude)),
          zoom: _followZoom,
          pitch: _followPitch,
          bearing: _cameraBearing,
        ),
        MapAnimationOptions(duration: 700),
      );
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
          _locationNotice = 'Turn on location permission to recenter on your position.';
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
        _locationNotice = 'Could not find your location: $error';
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
    _isDark = isDark;

    final nav = _nav;
    final navigating = nav != null;
    final showNearbyCard = navigating && _nearby && !_routing && _discovery == null;
    final profile = context.read<AuthService>().userProfile;

    return Scaffold(
      body: Stack(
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

          if (!navigating && (_locationNotice != null || _contentLoadError != null))
            Positioned(
              top: 16,
              left: 16,
              right: 16,
              child: SafeArea(
                child: _InfoBanner(colors: colors, message: _contentLoadError ?? _locationNotice!),
              ),
            ),

          // Only shown when the map was pushed on top of another screen
          // (i.e. opened from the dashboard) -- stays harmless if this
          // screen is ever used standalone again.
          if (!navigating && Navigator.of(context).canPop())
            Positioned(
              left: 16,
              top: 16,
              child: SafeArea(
                child: FloatingActionButton(
                  heroTag: 'umsquest_map_back',
                  mini: true,
                  backgroundColor: colors.cardBackground,
                  foregroundColor: AppColors.brandGreen,
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Icon(Icons.arrow_back),
                ),
              ),
            ),

          // Lightweight exploration-progress overlay, matching the
          // dashboard's own visual language rather than a new style.
          if (!navigating && _totalQuests > 0)
            Positioned(
              right: 16,
              top: 16,
              child: SafeArea(
                child: _ExplorationProgressCard(
                  colors: colors,
                  completed: _completedQuests,
                  total: _totalQuests,
                  xp: _earnedXp,
                ),
              ),
            ),

          // Navigation banner: where to go, how far, which way.
          if (navigating)
            Positioned(
              top: 12,
              left: 12,
              right: 12,
              child: SafeArea(child: _buildBanner(nav)),
            ),

          // Bottom-left: distance left while walking, else "You · Near ...".
          if (navigating && !showNearbyCard && _route != null && _progress != null)
            Positioned(
              left: 16,
              bottom: 32,
              child: NavDistanceCard(
                distance: formatDistance(_progress!.remainingMeters),
                time: formatWalkTime(_progress!.remainingMeters, _route!.metersPerSecond),
                straightLine: _route!.isStraightLine,
              ),
            )
          else if (!navigating && _nearPlace != null && profile != null)
            Positioned(
              left: 16,
              bottom: 32,
              child: PlayerPlaceChip(
                photoBase64: profile.photoBase64,
                initial: profile.displayName.isNotEmpty ? profile.displayName[0].toUpperCase() : 'E',
                avatarColor: profile.userType == UserType.student ? AppColors.brandGreen : const Color(0xFF245BE8),
                place: _nearPlace!,
              ),
            ),

          if (!showNearbyCard) ...[
            Positioned(
              right: 16,
              bottom: 96,
              child: navigating
                  ? FloatingActionButton(
                      heroTag: 'umsquest_route_overview',
                      mini: true,
                      backgroundColor: colors.cardBackground,
                      foregroundColor: AppColors.brandGreen,
                      onPressed: _showRouteOverview,
                      tooltip: 'See the whole route',
                      child: const Icon(Icons.alt_route_rounded),
                    )
                  : FloatingActionButton(
                      heroTag: 'umsquest_3d_toggle',
                      mini: true,
                      backgroundColor: colors.cardBackground,
                      foregroundColor: AppColors.brandGreen,
                      onPressed: _toggle3DMode,
                      tooltip: _is3DMode ? 'Switch to 2D map view' : 'Switch to 3D follow view',
                      child: Icon(_is3DMode ? Icons.map_outlined : Icons.view_in_ar),
                    ),
            ),
            Positioned(
              right: 16,
              bottom: 32,
              child: FloatingActionButton(
                heroTag: 'umsquest_recenter',
                backgroundColor: colors.cardBackground,
                foregroundColor: AppColors.brandGreen,
                onPressed: _isLocating ? null : _recenterOnUser,
                tooltip: navigating ? 'Follow me' : 'My location',
                child: _isLocating
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(navigating ? Icons.navigation_rounded : Icons.my_location),
              ),
            ),
          ],

          // Close to the place: what's here and a button to play it.
          if (showNearbyCard)
            Positioned(
              left: 12,
              right: 12,
              bottom: 16,
              child: SafeArea(top: false, child: _buildNearbyCard(nav)),
            ),

          // Arrived: the celebration.
          if (_discovery != null) Positioned.fill(child: _buildDiscovery(_discovery!)),
        ],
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
      title = 'Head to ${nav.name}';
      subtitle = 'Finding a walking route...';
    } else if (_nearby) {
      title = playable.isNotEmpty ? 'Quest Nearby!' : 'Almost there!';
      subtitle = '${nav.name} is ${formatDistance(direct ?? progress.remainingMeters)} away';
    } else {
      title = 'Head to ${nav.name}';
      subtitle = '${formatDistance(progress.remainingMeters)} • ${formatWalkTime(progress.remainingMeters, route.metersPerSecond)}';
    }

    var arrow = 0.0;
    if (progress != null && position != null) {
      arrow = DirectionsService.bearingBetween(RoutePoint(position.latitude, position.longitude), progress.next) - _cameraBearing;
    }

    return NavigationBanner(
      title: title,
      subtitle: subtitle,
      arrowDegrees: arrow,
      nearby: _nearby,
      loading: _routing,
      onClose: _endNavigation,
    );
  }

  Widget _buildNearbyCard(_NavTarget nav) {
    final playable = nav.playableQuests;
    final String label;
    if (nav.quest != null) {
      label = 'View Quest';
    } else if (playable.length == 1) {
      label = 'View Quest';
    } else if (playable.isNotEmpty) {
      label = 'View ${playable.length} Quests';
    } else {
      label = 'View Place';
    }
    return NearbyPlaceCard(
      name: nav.name,
      category: nav.category,
      icon: nav.icon,
      distance: '${formatDistance(_directMeters ?? 0)} away',
      description: nav.description,
      thumb: nav.thumb,
      buttonLabel: label,
      onPressed: () => _openTargetCard(nav),
    );
  }

  Widget _buildDiscovery(_Discovery discovery) {
    final nav = discovery.target;
    final playable = nav.playableQuests;
    final xp = playable.fold<int>(0, (sum, q) => sum + q.xpReward);
    final allDone = nav.quests.isNotEmpty && nav.quests.every((q) => q.state == 'completed');

    final opening = discovery.firstTime ? 'You\u2019ve discovered a new place on campus!' : 'You\u2019re at ${nav.name}.';
    final String follow;
    if (playable.length == 1) {
      follow = 'A quest is waiting here. Complete it to earn XP, badges and rewards.';
    } else if (playable.isNotEmpty) {
      follow = '${playable.length} quests are waiting here. Complete them to earn XP, badges and rewards.';
    } else if (allDone) {
      follow = 'You\u2019ve completed every quest here. Great exploring!';
    } else {
      follow = 'Keep exploring to unlock more quests, badges and rewards.';
    }

    return DiscoveryOverlay(
      name: nav.name,
      icon: nav.icon,
      thumb: nav.thumb,
      firstTime: discovery.firstTime,
      message: '$opening $follow',
      rewardText: xp > 0 ? 'Up to +$xp XP here' : null,
      primaryLabel: playable.isEmpty ? null : (playable.length == 1 || nav.quest != null ? 'View Quest' : 'View Quests'),
      onPrimary: () async {
        await _endNavigation();
        if (mounted) _openTargetCard(nav);
      },
      onContinue: _endNavigation,
    );
  }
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

class _InfoBanner extends StatelessWidget {
  const _InfoBanner({required this.colors, required this.message});

  final AppColors colors;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 3,
      borderRadius: BorderRadius.circular(14),
      color: colors.cardBackground,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Text(
          message,
          style: TextStyle(fontSize: 13, color: colors.textPrimary),
        ),
      ),
    );
  }
}

/// Small "UMS Exploration" stats card, matching the dashboard's own visual
/// language (white card, brand green accents, icon + bold number pairs)
/// rather than introducing a separate visual system, per the brief.
class _ExplorationProgressCard extends StatelessWidget {
  const _ExplorationProgressCard({
    required this.colors,
    required this.completed,
    required this.total,
    required this.xp,
  });

  final AppColors colors;
  final int completed;
  final int total;
  final int xp;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: colors.cardBackground,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: colors.shadow, blurRadius: 10, offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'UMS Exploration',
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: colors.textSecondary),
          ),
          const SizedBox(height: 5),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.flag, size: 14, color: Color(0xFF127C58)),
              const SizedBox(width: 4),
              Text('$completed/$total Quests', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: colors.textPrimary)),
            ],
          ),
          const SizedBox(height: 3),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.star, size: 14, color: Color(0xFFF2C94C)),
              const SizedBox(width: 4),
              Text('$xp XP', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFFD97706))),
            ],
          ),
        ],
      ),
    );
  }
}
