import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart' as geo;
import 'package:provider/provider.dart';
import 'package:web/web.dart' as web;

import '../config/mapbox_config.dart';
import '../map/map_pin_rules.dart';
import '../map/mapbox_gl.dart';
import '../map/web_links.dart';
import '../map/web_map_data.dart';
import '../map/web_nav_target.dart';
import '../map/web_pointer_shield.dart';
import '../map/web_wake_lock.dart';
import '../models/campus_location.dart';
import '../models/campus_quest.dart';
import '../models/user_profile.dart';
import '../models/localized_text.dart';
import '../services/auth_service.dart';
import '../services/campus_paths_service.dart';
import '../services/directions_service.dart';
import '../services/discovery_service.dart';
import '../services/language_service.dart';
import '../services/locations_service.dart';
import '../services/navigation_rules.dart';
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
import '../widgets/route_preview_sheet.dart';
import '../widgets/tour_preview_panel.dart';
import '../widgets/tour_run_overlays.dart';
import 'campus_map_web_fallback_screen.dart';
import 'tours_screen.dart';
import '../utils/friendly_error.dart';
import '../widgets/app_icon.dart';

/// The campus map in the web build (the Android/iOS app keeps the Mapbox
/// CampusMapScreen). Opened through openCampusMap(), never directly.
///
/// The map itself is Mapbox GL JS (loaded by web/index.html), showing the
/// same campus styles as the phone app, light and dark, in 3D: it can be
/// turned and tilted with two fingers. Everything on top of it (cards,
/// banners, buttons) is the same Flutter UI as before.
///
/// Navigation works like the phone app's: the same walking route
/// (DirectionsService, with its straight-line fallback), the same nearby
/// (70 m), arrival (25 m) and reroute (40 m off the route) rules, a tilted
/// camera following the player with the way ahead pointing up, and the
/// same glowing trail with sliding arrows and coins. Google Maps is still
/// offered from the banner's menu.
///
/// If this browser has no WebGL, or GL JS doesn't load, the flat map
/// (CampusMapWebFallbackScreen) is shown instead, so the map always works.
class CampusMapWebScreen extends StatefulWidget {
  const CampusMapWebScreen({super.key, this.focusLocationId, this.tour});

  /// Opens with the map centred on this location and its info card shown
  /// (e.g. from a "New location" notification).
  final String? focusLocationId;

  /// Opens with this tour's preview (Campus Tours on the dashboard).
  final TourSetup? tour;

  @override
  State<CampusMapWebScreen> createState() => _CampusMapWebScreenState();
}

class _CampusMapWebScreenState extends State<CampusMapWebScreen> {
  late bool _useFlatMap = !browserSupportsWebGl();

  @override
  Widget build(BuildContext context) {
    if (_useFlatMap) return CampusMapWebFallbackScreen(focusLocationId: widget.focusLocationId, tour: widget.tour);
    return _GlCampusMap(
      focusLocationId: widget.focusLocationId,
      tour: widget.tour,
      onUnavailable: () {
        if (mounted && !_useFlatMap) setState(() => _useFlatMap = true);
      },
    );
  }
}

class _GlCampusMap extends StatefulWidget {
  const _GlCampusMap({required this.focusLocationId, required this.tour, required this.onUnavailable});

  final String? focusLocationId;
  final TourSetup? tour;

  /// GL JS couldn't start: show the flat map instead.
  final VoidCallback onUnavailable;

  @override
  State<_GlCampusMap> createState() => _GlCampusMapState();
}

class _GlCampusMapState extends State<_GlCampusMap> {
  // Universiti Malaysia Sabah, Kota Kinabalu campus (same view as mobile).
  static const double _umsLat = 6.0358;
  static const double _umsLng = 116.1225;
  static const double _initialZoom = 15.5;

  // The phone map's 3D view: close and tilted, following the player.
  static const double _threeDZoom = 18.5;
  static const double _threeDPitch = 65;

  /// Navigation's follow camera: the phone map's 2.5D view, close and
  /// tilted behind the player.
  static const double _followZoom = 18.5;
  static const double _followPitch = 65;

  // Same distances as the mobile map.

  // Map sources, layers and images (all ours start with "umsq-").
  static const _pinSource = 'umsq-pins';
  static const _pinLayer = 'umsq-pins';
  static const _pulseLayer = 'umsq-pins-pulse';
  static const _playerSource = 'umsq-player';
  static const _playerArrowLayer = 'umsq-player-arrow';
  static const _playerExplorerLayer = 'umsq-player-explorer';
  static const _playerArrowImage = 'umsq-player-arrow';
  static const _explorerImage = 'umsq-explorer';
  static const _trailSource = 'umsq-trail';
  static const _trailGlowLayer = 'umsq-trail-glow';
  static const _trailEdgeLayer = 'umsq-trail-edge';
  static const _trailCoreLayer = 'umsq-trail-core';
  static const _trailShineLayer = 'umsq-trail-shine';
  static const _trailArrowLayer = 'umsq-trail-arrows';
  static const _trailCoinLayer = 'umsq-trail-coins';
  static const _trailChevronImage = 'umsq-trail-chevron';
  static const _trailCoinImage = 'umsq-trail-coin';
  static const _targetSource = 'umsq-target';
  static const _targetGlowLayer = 'umsq-target-glow';
  static const _targetRingLayer = 'umsq-target-ring';

  /// Pixels between the trail's arrows (the phone map's).
  static const double _trailSpacing = 46;

  static const Map<String, Object?> _noFeatures = {'type': 'FeatureCollection', 'features': <Object?>[]};

  /// The route overview leaves its padding on the camera; every other
  /// camera move clears it, so the player stays where they should be.
  static const Map<String, Object?> _noPadding = {'top': 0, 'bottom': 0, 'left': 0, 'right': 0};

  // ---- The map
  GlMap? _map;
  web.HTMLElement? _mapElement;
  bool _glReady = false;
  bool _creatingMap = false;

  /// The style (and our layers) can be drawn on. False while a new style
  /// (dark mode) is loading: anything added then would be thrown away.
  bool _styleReady = false;
  bool _everStyleLoaded = false;
  bool _styleIsDark = false;

  /// The language the pin names were last drawn in.
  String _pinLanguage = AppLanguage.code;
  Timer? _startTimeout;
  Size? _lastMapSize;
  bool _mapPointerEnabled = true;
  double _pixelRatio = 2;

  /// Images already added to the current style.
  final Set<String> _imagesOnMap = {};
  final Map<String, Uint8List> _imageBytes = {};
  final Map<String, web.HTMLImageElement> _decodedImages = {};
  int _pinSyncRun = 0;

  /// The camera's compass direction, for the compass button and the
  /// banner's arrow.
  final ValueNotifier<double> _bearing = ValueNotifier<double>(0);
  bool _is3D = false;

  /// In 3D (or while navigating) the camera follows the player until they
  /// move the map themselves; "My location" / "Follow me" resumes it.
  bool _followPaused = false;

  // ---- Content
  final LocationsService _locationsService = LocationsService();
  WebMapData? _data;
  bool _contentArrived = false;
  Timer? _slowContentTimer;
  bool _contentSlow = false;
  bool _focusDone = false;
  bool? _lastIsStudent;
  int _contentRun = 0;
  List<CampusLocation> _locations = [];
  List<CampusQuest> _mapQuests = [];
  List<_GlPin>? _pins;
  Map<String, _GlPin> _pinsByKey = {};

  // The pulsing rings under pins with a playable quest (the same sine
  // pulse as the mobile map, 10 steps a second).
  Timer? _pulseTimer;
  double _pulsePhase = 0;

  // The trail's sliding arrows and pulsing glow, only while navigating.
  Timer? _trailTimer;
  double _trailOffset = 0;
  int _trailTick = 0;

  // ---- Player position
  StreamSubscription<geo.Position>? _positionSubscription;
  geo.Position? _position;
  String? _nearPlace;
  bool _isLocating = false;
  String? _locationNotice;
  String? _contentLoadError;

  // ---- Navigation mode
  final DirectionsService _directions = DirectionsService();
  final DiscoveryService _discoveries = DiscoveryService();
  final WebWakeLock _wakeLock = WebWakeLock();
  WebNavTarget? _nav;
  WalkingRoute? _route;
  RouteOptions? _routeOptions;

  /// How the player is travelling (walking outside navigation).
  TravelMode _travelMode = TravelMode.walking;

  /// Driving and close: "park and walk the rest of the way".
  bool _parkAndWalk = false;

  /// Walking to a bike rental place first: where to cycle on to after.
  WebNavTarget? _bikeTo;

  /// Bike is selected in the open route preview.
  bool _previewBike = false;

  /// The route-selection step: a flat overview with every route option,
  /// from "Navigate" until Start or Cancel.
  _GlRouteChoice? _choice;
  double _choicePanelHeight = 0;
  int _choiceFitted = -1;
  double _choiceFittedPanel = 0;
  /// The zoom the route overview was fitted at: where the labels go
  /// depends on how big they are next to the routes.
  double? _choiceLabelZoom;
  Timer? _choiceFitTimer;
  int _choiceDrawRun = 0;
  static const _altSource = 'umsq-route-alts';
  static const _altHitLayer = 'umsq-route-alts-hit';
  static const _labelSource = 'umsq-route-labels';

  /// Campus shortcuts: every active one as a faint dashed line, and on the
  /// shown route a badge where each shortcut starts.
  static const _shortcutLineSource = 'umsq-shortcuts';
  static const _shortcutStartSource = 'umsq-shortcut-starts';
  static const _labelLayer = 'umsq-route-labels';

  /// Campus Tours: the planned tour as a flat overview (its path as the
  /// trail, numbered stops), from choosing a tour until Start or Cancel.
  TourPreview? _tour;
  double _tourPanelHeight = 0;
  int _tourFitted = -1;
  double _tourFittedPanel = 0;
  Timer? _tourFitTimer;
  RoutePoint? _tourCenterBefore;
  double? _tourZoomBefore;
  int _tourDrawRun = 0;
  bool _tourRequestDone = false;

  /// The tour being played (or paused), and the navigation it started: only
  /// arriving there counts as reaching the tour's stop.
  TourRun? _run;
  WebNavTarget? _tourNav;
  bool _tourBusy = false;
  bool _savedTourAsked = false;
  static const _tourStopSource = 'umsq-tour-stops';
  static const _tourStopLayer = 'umsq-tour-stops';

  /// Whether the bike rental pins show the highlighted badge.
  bool _bikeBadgeShown = false;

  /// The bike badge stands out while Bike is selected in the route preview,
  /// while cycling, and while walking to a bike rental place first.
  bool get _bikeBadgeWanted => _previewBike || _travelMode == TravelMode.cycling || _bikeTo != null;
  RouteProgress? _progress;
  double? _directMeters;
  bool _routing = false;
  bool _nearby = false;
  bool _arrived = false;
  WebDiscovery? _discovery;
  DateTime _lastReroute = DateTime.fromMillisecondsSinceEpoch(0);

  /// The compass direction the follow camera faces while navigating.
  double _cameraBearing = 0;

  /// The map screen is the top route and the page is showing: animations
  /// only run then.
  bool _routeIsCurrent = true;

  @override
  void initState() {
    super.initState();
    // Admin-drawn walking shortcuts, kept up to date for walking routes.
    CampusPathsService.instance.start();
    CampusPathsService.instance.graph.addListener(_syncShortcutNetwork);
    _waitForGlJs();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _pixelRatio = MediaQuery.devicePixelRatioOf(context);
      _startContent();
      _startPlayerTracking();
    });
  }

  @override
  void dispose() {
    CampusPathsService.instance.graph.removeListener(_syncShortcutNetwork);
    _startTimeout?.cancel();
    _pulseTimer?.cancel();
    _trailTimer?.cancel();
    _choiceFitTimer?.cancel();
    _choice?.selection.dispose();
    _tourFitTimer?.cancel();
    _tour?.dispose();
    // Leaving the map mid-tour pauses it (saved, to resume later).
    _run?.removeListener(_onRunChanged);
    _run?.pause();
    _slowContentTimer?.cancel();
    _data?.dispose();
    _wakeLock.release();
    _positionSubscription?.cancel();
    _bearing.dispose();
    // Frees the map's WebGL context straight away. Every visit to the map
    // creates a new one, and iPhones only allow a few at a time.
    try {
      _map?.remove();
    } catch (_) {}
    _map = null;
    super.dispose();
  }

  // ---------------------------------------------------------------------
  // Starting the map
  // ---------------------------------------------------------------------

  Future<void> _waitForGlJs() async {
    final loaded = await waitForGlJs();
    if (!mounted) return;
    if (!loaded) {
      widget.onUnavailable();
      return;
    }
    _glReady = true;
    _createMapWhenPlaced();
  }

  void _onMapElementCreated(Object element) {
    _mapElement = (element as web.HTMLElement)
      ..style.width = '100%'
      ..style.height = '100%'
      // GL JS gives its logo and buttons a z-index. Without their own
      // layer here they would show through Flutter cards and scenes
      // drawn over the map.
      ..style.isolation = 'isolate';
    _createMapWhenPlaced();
  }

  /// GL JS measures its element when it starts, so the map is created only
  /// once the element is on the page and has a size (Flutter adds it to
  /// the page a moment after creating it), and once the screen has finished
  /// opening: the opening animation can shrink the element for a moment,
  /// and a map measured then stays too narrow.
  Future<void> _createMapWhenPlaced() async {
    final element = _mapElement;
    if (!_glReady || element == null || _map != null || _creatingMap) return;
    _creatingMap = true;
    final opening = ModalRoute.of(context)?.animation;
    for (var i = 0; i < 100 && mounted; i++) {
      final opened = opening == null || opening.status == AnimationStatus.completed;
      if (opened && element.isConnected && element.clientWidth > 0 && element.clientHeight > 0) break;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    if (!mounted) return;
    if (!element.isConnected || element.clientWidth == 0) {
      widget.onUnavailable();
      return;
    }

    final isDark = context.read<ThemeService>().isDarkMode;
    _styleIsDark = isDark;
    try {
      setGlAccessToken(MapboxConfig.webAccessToken);
      final map = createGlMap(element, {
        'style': isDark ? MapboxConfig.campusStyleUriDark : MapboxConfig.campusStyleUri,
        'center': [_umsLng, _umsLat],
        'zoom': _initialZoom,
        'pitch': 0,
        'bearing': 0,
        'minZoom': 3,
        'maxZoom': 20,
        'maxPitch': 75,
        // Pan, pinch zoom, two-finger rotate and two-finger tilt (and
        // right-drag to rotate/tilt with a mouse).
        'dragPan': true,
        'touchZoomRotate': true,
        'touchPitch': true,
        'dragRotate': true,
        'pitchWithRotate': true,
        'attributionControl': true,
        'logoPosition': 'bottom-left',
        // Kinder to phone GPUs.
        'antialias': false,
        // No performance reports to Mapbox (Privacy Policy). The map-load
        // events Mapbox bills by are always sent and can't be turned off.
        'performanceMetricsCollection': false,
      });
      _map = map;
      // Debug builds only: lets browser tests look at the camera.
      if (kDebugMode) globalContext['umsqMap'] = map;
      _listenToMap(map);
    } catch (error) {
      // No WebGL context (or GL JS refused to start): the flat map instead.
      widget.onUnavailable();
      return;
    }

    // A style that never arrives means GL JS can't work here.
    _startTimeout = Timer(const Duration(seconds: 20), () {
      if (mounted && !_everStyleLoaded) widget.onUnavailable();
    });
  }

  void _listenToMap(GlMap map) {
    map.listen('style.load', (_) => _onStyleLoaded());
    map.listen('error', (event) {
      // Before the style has loaded, an error means it never will (e.g. the
      // token was refused). Later ones are single tiles: the map carries on.
      if (!_everStyleLoaded && !map.isStyleLoaded()) widget.onUnavailable();
    });
    map.listen('rotate', (_) => _bearing.value = map.getBearing());
    // The player moving the map stops the camera following them.
    for (final type in ['dragstart', 'rotatestart', 'pitchstart', 'zoomstart']) {
      map.listen(type, (event) {
        if (event.originalEvent != null) _onMapGesture();
      });
    }
    map.listenLayer('click', _pinLayer, (event) {
      final key = firstFeatureProperties(event)?['key'];
      final pin = key is String ? _pinsByKey[key] : null;
      if (pin != null) _onPinTap(pin);
    });
    map.listenLayer('mouseenter', _pinLayer, (_) => map.getCanvas().style.cursor = 'pointer');
    map.listenLayer('mouseleave', _pinLayer, (_) => map.getCanvas().style.cursor = '');
    // Route selection: tapping another route (its line or its label) picks it.
    for (final layer in [_altHitLayer, _labelLayer]) {
      map.listenLayer('click', layer, (event) {
        final index = firstFeatureProperties(event)?['index'];
        if (index is num) _choice?.selection.selectRoute(index.toInt());
      });
      map.listenLayer('mouseenter', layer, (_) => map.getCanvas().style.cursor = 'pointer');
      map.listenLayer('mouseleave', layer, (_) => map.getCanvas().style.cursor = '');
    }
  }

  /// Runs on the first style and after every style change (dark mode),
  /// which wipes everything added to the old style: put it all back.
  void _onStyleLoaded() {
    final map = _map;
    if (map == null || !mounted) return;
    if (!_everStyleLoaded) map.resize(); // in case the element changed size while it loaded
    _everStyleLoaded = true;
    _startTimeout?.cancel();
    _styleReady = true;
    _imagesOnMap.clear();
    try {
      _installLayers(map);
    } catch (error) {
      setState(() => _contentLoadError = tr('Could not set up the map. ${friendlyError(error)}', 'Peta tidak dapat disediakan. ${friendlyError(error)}'));
      return;
    }
    _syncShortcutNetwork();
    _syncTrail();
    _syncRouteChoice();
    _syncTarget();
    _syncPins();
    _syncPlayer();
    _updatePulse();
    _syncTour();
    _maybeFocusRequestedLocation();
    _maybeOpenRequestedTour();
  }

  /// Our sources and layers, from the bottom up: the route trail, the
  /// destination's rings, the pulsing rings, the pins with their names,
  /// and the player.
  void _installLayers(GlMap map) {
    final isDark = _styleIsDark;
    map.addGeoJsonSource(_trailSource, _noFeatures);
    map.addGeoJsonSource(_altSource, _noFeatures);
    map.addGeoJsonSource(_labelSource, _noFeatures);
    map.addGeoJsonSource(_shortcutLineSource, _noFeatures);
    map.addGeoJsonSource(_shortcutStartSource, _noFeatures);
    map.addGeoJsonSource(_pinSource, _noFeatures);
    map.addGeoJsonSource(_playerSource, _noFeatures);

    map.addGeoJsonSource(_targetSource, _noFeatures);
    map.addGeoJsonSource(_tourStopSource, _noFeatures);

    // The route, drawn like the phone map's trail: a soft green glow that
    // gently pulses, a dark-green edge, a bright core, a thin shine, ">>"
    // arrows sliding towards the destination and gold coins along the way.
    // Full brightness at night too ("emissive"), so it keeps glowing on the
    // dark campus style.
    const round = {'line-cap': 'round', 'line-join': 'round'};
    // Campus shortcuts, drawn like walkways under every route: a green
    // edge, the pale path on it, and stairs as rungs.
    map.addLayerIfMissing({
      'id': 'umsq-shortcut-edge',
      'type': 'line',
      'source': _shortcutLineSource,
      'layout': round,
      'paint': {
        'line-color': _hex(ShortcutArt.edge(isDark)),
        'line-opacity': ShortcutArt.edgeOpacity(isDark),
        'line-width': ShortcutArt.widthByZoom(ShortcutArt.edgeWidths),
        'line-emissive-strength': 1,
      },
    });
    map.addLayerIfMissing({
      'id': 'umsq-shortcut-path',
      'type': 'line',
      'source': _shortcutLineSource,
      'filter': ['!=', ['get', 'type'], 'stairs'],
      'layout': round,
      'paint': {
        'line-color': ShortcutArt.pathColorByType(isDark),
        'line-width': ShortcutArt.widthByZoom(ShortcutArt.pathWidths),
        'line-emissive-strength': 1,
      },
    });
    map.addLayerIfMissing({
      'id': 'umsq-shortcut-steps',
      'type': 'line',
      'source': _shortcutLineSource,
      'filter': ['==', ['get', 'type'], 'stairs'],
      'layout': {'line-cap': 'butt', 'line-join': 'round'},
      'paint': {
        'line-color': _hex(ShortcutArt.path(isDark)),
        'line-width': ShortcutArt.widthByZoom(ShortcutArt.pathWidths),
        'line-dasharray': ShortcutArt.steps,
        'line-emissive-strength': 1,
      },
    });
    // Route selection: the other route options, grey, under the trail.
    map.addLayerIfMissing({
      'id': 'umsq-route-alts-casing',
      'type': 'line',
      'source': _altSource,
      'layout': round,
      'paint': {'line-color': _hex(RouteLineColors.casing(isDark)), 'line-width': 10, 'line-emissive-strength': 1},
    });
    map.addLayerIfMissing({
      'id': 'umsq-route-alts-line',
      'type': 'line',
      'source': _altSource,
      'layout': round,
      'paint': {'line-color': _hex(RouteLineColors.line(isDark)), 'line-width': 6, 'line-emissive-strength': 1},
    });

    map.addLayerIfMissing({
      'id': _trailGlowLayer,
      'type': 'line',
      'source': _trailSource,
      'layout': round,
      'paint': {
        'line-color': '#34D399',
        'line-width': 26,
        'line-blur': 14,
        'line-opacity': 0.55,
        'line-emissive-strength': 1,
      },
    });
    map.addLayerIfMissing({
      'id': _trailEdgeLayer,
      'type': 'line',
      'source': _trailSource,
      'layout': round,
      'paint': {'line-color': '#0B6B49', 'line-width': 12, 'line-emissive-strength': 1},
    });
    map.addLayerIfMissing({
      'id': _trailCoreLayer,
      'type': 'line',
      'source': _trailSource,
      'layout': round,
      'paint': {'line-color': '#2BC07E', 'line-width': 8, 'line-emissive-strength': 1},
    });
    map.addLayerIfMissing({
      'id': _trailShineLayer,
      'type': 'line',
      'source': _trailSource,
      'layout': round,
      'paint': {'line-color': '#C9F7DF', 'line-width': 2.2, 'line-opacity': 0.85, 'line-emissive-strength': 1},
    });
    map.addLayerIfMissing({
      'id': _trailArrowLayer,
      'type': 'symbol',
      'source': _trailSource,
      'layout': {
        'symbol-placement': 'line',
        'symbol-spacing': _trailSpacing,
        'icon-image': _trailChevronImage,
        'icon-allow-overlap': true,
        'icon-ignore-placement': true,
        'icon-keep-upright': false,
        'icon-rotation-alignment': 'map',
        'icon-pitch-alignment': 'map',
        // Slid along the line by the trail animation.
        'icon-offset': [0, 0],
      },
      'paint': {'icon-emissive-strength': 1},
    });
    map.addLayerIfMissing({
      'id': _trailCoinLayer,
      'type': 'symbol',
      'source': _trailSource,
      'layout': {
        'symbol-placement': 'line',
        'symbol-spacing': 170,
        'icon-image': _trailCoinImage,
        'icon-allow-overlap': true,
        'icon-ignore-placement': true,
        // Coins stand up facing the camera.
        'icon-rotation-alignment': 'viewport',
        'icon-pitch-alignment': 'viewport',
      },
      'paint': {'icon-emissive-strength': 1},
    });

    // Under the destination: a soft golden glow with a pulsing gold ring.
    map.addLayerIfMissing({
      'id': _targetGlowLayer,
      'type': 'circle',
      'source': _targetSource,
      'paint': {
        'circle-color': '#FFD45C',
        'circle-radius': 46,
        'circle-opacity': 0.5,
        'circle-blur': 0.9,
        'circle-pitch-alignment': 'map',
        'circle-emissive-strength': 1,
      },
    });
    map.addLayerIfMissing({
      'id': _targetRingLayer,
      'type': 'circle',
      'source': _targetSource,
      'paint': {
        'circle-color': '#FFC83D',
        'circle-radius': 24,
        'circle-opacity': 0.3,
        'circle-stroke-color': '#F2B705',
        'circle-stroke-width': 2.5,
        'circle-pitch-alignment': 'map',
        'circle-emissive-strength': 1,
      },
    });

    // Rings lying on the ground under pins with a playable quest.
    map.addLayerIfMissing({
      'id': _pulseLayer,
      'type': 'circle',
      'source': _pinSource,
      'filter': ['has', 'pulse'],
      'paint': {
        'circle-color': ['get', 'pulse'],
        'circle-radius': 20,
        'circle-opacity': 0.3,
        'circle-pitch-alignment': 'map',
        'circle-emissive-strength': 1,
      },
    });

    // The pins, anchored at their tip, with the name underneath -- the
    // same settings as the phone map's pins.
    map.addLayerIfMissing({
      'id': _pinLayer,
      'type': 'symbol',
      'source': _pinSource,
      'layout': {
        'icon-image': ['get', 'image'],
        'icon-anchor': 'bottom',
        'icon-offset': [0, pinAnchorOffset],
        'icon-allow-overlap': true,
        'text-field': ['get', 'name'],
        'text-font': ['Open Sans Regular', 'Arial Unicode MS Regular'],
        'text-size': 12.5,
        'text-anchor': 'top',
        'text-offset': [0, 0.5],
        // Every pin stays; names that would collide are dropped instead.
        'text-optional': true,
      },
      'paint': {
        'text-color': isDark ? '#FFFFFF' : '#0F4D38',
        'text-halo-color': isDark ? '#10201A' : '#FFFFFF',
        'text-halo-width': 2,
      },
    });

    // Where each shortcut on the shown route starts: above the pins (a
    // shortcut often starts right by a place), under the player.
    map.addLayerIfMissing({
      'id': 'umsq-shortcut-starts',
      'type': 'symbol',
      'source': _shortcutStartSource,
      'layout': {
        'icon-image': ['get', 'image'],
        'icon-allow-overlap': true,
        'icon-ignore-placement': true,
        'icon-rotation-alignment': 'viewport',
        'icon-pitch-alignment': 'viewport',
      },
      'paint': {'icon-emissive-strength': 1},
    });

    // The player: a flat arrow that turns to face the way they walk, or in
    // 3D the standing game piece (like the phone map).
    map.addLayerIfMissing({
      'id': _playerArrowLayer,
      'type': 'symbol',
      'source': _playerSource,
      'filter': ['==', ['get', 'kind'], 'arrow'],
      'layout': {
        'icon-image': _playerArrowImage,
        'icon-rotate': ['get', 'heading'],
        'icon-rotation-alignment': 'map',
        'icon-pitch-alignment': 'map',
        'icon-allow-overlap': true,
        'icon-ignore-placement': true,
      },
    });
    map.addLayerIfMissing({
      'id': _playerExplorerLayer,
      'type': 'symbol',
      'source': _playerSource,
      'filter': ['==', ['get', 'kind'], 'explorer'],
      'layout': {
        'icon-image': _explorerImage,
        'icon-anchor': 'bottom',
        'icon-offset': [0, explorerAnchorOffset],
        'icon-allow-overlap': true,
        'icon-ignore-placement': true,
      },
    });
    // A tour's stops: numbered coins over the player and the trail.
    map.addLayerIfMissing({
      'id': _tourStopLayer,
      'type': 'symbol',
      'source': _tourStopSource,
      'layout': {
        'icon-image': ['get', 'image'],
        'icon-allow-overlap': true,
        'icon-ignore-placement': true,
        // Earlier stops on top where they overlap.
        'symbol-sort-key': ['get', 'sort'],
      },
      'paint': {'icon-emissive-strength': 1},
    });
    // Route selection, on top of everything: a wide invisible line over the
    // other routes so they're easy to tap, and the "6 min · 450 m" labels.
    map.addLayerIfMissing({
      'id': _altHitLayer,
      'type': 'line',
      'source': _altSource,
      'paint': {'line-color': '#000000', 'line-opacity': 0.01, 'line-width': 30},
    });
    map.addLayerIfMissing({
      'id': _labelLayer,
      'type': 'symbol',
      'source': _labelSource,
      'layout': {
        'icon-image': ['get', 'image'],
        // Standing on the route (tail down) or hanging under it (tail up).
        'icon-anchor': ['get', 'anchor'],
        'icon-allow-overlap': true,
        'icon-ignore-placement': true,
        // The chosen route's label on top where labels overlap.
        'symbol-sort-key': ['get', 'sort'],
      },
      'paint': {'icon-emissive-strength': 1},
    });
  }

  /// Adds one of our images to the current style, if it isn't there yet.
  /// False if the style changed meanwhile (the next style load adds it).
  Future<bool> _ensureImage(GlMap map, String id, Future<Uint8List> Function() draw) async {
    if (_imagesOnMap.contains(id)) return true;
    final bytes = _imageBytes[id] ??= await draw();
    final image = _decodedImages[id] ??= await decodePng(bytes);
    if (!mounted || _map != map || !_styleReady) return false;
    if (!map.hasImage(id)) map.addImage(id, image, {'pixelRatio': _pixelRatio}.jsify()! as JSObject);
    _imagesOnMap.add(id);
    return true;
  }

  /// Dark mode: the dark campus style, with everything put back on top
  /// (see [_onStyleLoaded]).
  void _switchStyle(bool isDark) {
    final map = _map;
    if (map == null) return;
    _styleIsDark = isDark;
    _styleReady = false;
    map.setStyle(isDark ? MapboxConfig.campusStyleUriDark : MapboxConfig.campusStyleUri, {'diff': false}.jsify()! as JSObject);
  }

  void _onMapResized(Size size) {
    if (_lastMapSize == size) return;
    _lastMapSize = size;
    WidgetsBinding.instance.addPostFrameCallback((_) => _map?.resize());
  }

  /// Off while something covers the map (a card, a dialog, the discovery
  /// scene), so touches there can't move the map underneath.
  void _setMapPointerEnabled(bool enabled) {
    if (_mapPointerEnabled == enabled) return;
    _mapPointerEnabled = enabled;
    _mapElement?.style.pointerEvents = enabled ? 'auto' : 'none';
  }

  /// The rings and the trail animate only while the map can be seen: not
  /// under another screen or the discovery scene, nor with the app in the
  /// background.
  bool get _animationsAllowed => _routeIsCurrent && _discovery == null && !web.document.hidden;

  // ---------------------------------------------------------------------
  // Pins
  // ---------------------------------------------------------------------

  void _startContent() {
    final auth = context.read<AuthService>();
    _data = WebMapData(
      userId: auth.currentUser?.uid,
      isStudent: () => auth.userProfile?.userType == UserType.student,
      onContent: _showContent,
      onError: (message) {
        if (mounted) setState(() => _contentLoadError = message);
      },
    )..start();
    _slowContentTimer = Timer(const Duration(seconds: 12), () {
      if (mounted && !_contentArrived) setState(() => _contentSlow = true);
    });
  }

  /// New places/quests: work out the pins (the same rules as the phone
  /// map), draw any new pin art, then put them on the map. Runs again
  /// every time the data changes.
  Future<void> _showContent(WebMapContent content) async {
    if (!mounted) return;
    final run = ++_contentRun;
    final locations = content.locations;
    final quests = content.mapQuests;
    final pixelRatio = _pixelRatio;

    final pins = <_GlPin>[];
    try {
      Future<String> pinImage(IconData icon, PinStyle style, [PinBikeBadge bike = PinBikeBadge.none]) async {
        final id = 'umsq-pin-${icon.codePoint}-${style.name}${bike == PinBikeBadge.none ? '' : '-${bike.name}'}';
        _imageBytes[id] ??= await createPinImage(icon: icon, style: style, pixelRatio: pixelRatio, bikeBadge: bike);
        return id;
      }

      // Places: each pin carries the state of the quests that happen there.
      final shownOnLandmark = <String>{};
      for (final location in locations) {
        final here = questsAtLocation(location, quests);
        shownOnLandmark.addAll(here.map((q) => q.id));
        final style = pinStyleForPlace(location, here);
        // Bike rental places (tagged "Bike Rental") get a bike badge.
        final rental = isBikeRental(location);
        pins.add(_GlPin(
          key: 'location:${location.id}',
          lat: location.latitude,
          lng: location.longitude,
          style: style,
          image: await pinImage(location.categoryInfo.icon, style, rental ? PinBikeBadge.small : PinBikeBadge.none),
          bikeImage: rental ? await pinImage(location.categoryInfo.icon, style, PinBikeBadge.highlighted) : null,
          location: location,
        ));
      }

      // Quests that aren't at any listed place keep their own pin.
      for (final quest in quests.where((q) => !shownOnLandmark.contains(q.id))) {
        final style = pinStyleForStates([quest.state]);
        pins.add(_GlPin(
          key: 'quest:${quest.id}',
          lat: quest.latitude,
          lng: quest.longitude,
          style: style,
          image: await pinImage(questPinIcon(quest.mode), style),
          quest: quest,
        ));
      }
    } catch (error) {
      if (mounted && run == _contentRun) setState(() => _contentLoadError = tr('Could not draw the map pins. ${friendlyError(error)}', 'Pin peta tidak dapat dilukis. ${friendlyError(error)}'));
      return;
    }

    if (!mounted || run != _contentRun) return;
    _slowContentTimer?.cancel();
    setState(() {
      _contentArrived = true;
      _contentSlow = false;
      _locations = locations;
      _mapQuests = quests;
      _pins = pins;
      _pinsByKey = {for (final pin in pins) pin.key: pin};
      final position = _position;
      if (position != null) _nearPlace = nearPlaceLabel(position.latitude, position.longitude, locations);
    });
    await _syncPins();
    _updatePulse();
    _maybeFocusRequestedLocation();
    _maybeOpenRequestedTour();
  }

  /// Puts the current pins on the map. Needs both the style and the data,
  /// so it's called when either arrives; whichever comes last draws them.
  Future<void> _syncPins() async {
    final map = _map;
    final pins = _pins;
    if (map == null || pins == null || !_styleReady) return;
    final run = ++_pinSyncRun;
    try {
      String imageOf(_GlPin pin) => _bikeBadgeShown ? (pin.bikeImage ?? pin.image) : pin.image;
      for (final id in {for (final pin in pins) imageOf(pin)}) {
        final added = await _ensureImage(map, id, () async => _imageBytes[id]!);
        if (!added || run != _pinSyncRun) return;
      }
      map.setGeoJson(_pinSource, {
        'type': 'FeatureCollection',
        // A tour on show: the pins step aside, so its numbered stops read clearly.
        'features': [
          if (_tour == null)
          for (final pin in pins)
            {
              'type': 'Feature',
              'geometry': {
                'type': 'Point',
                'coordinates': [pin.lng, pin.lat],
              },
              'properties': {
                'key': pin.key,
                'name': pin.name,
                'image': imageOf(pin),
                if (pinPulseColor(pin.style) case final color?) 'pulse': _hex(color),
              },
            },
        ],
      });
    } catch (error) {
      if (mounted) setState(() => _contentLoadError = tr('Could not show the map pins. ${friendlyError(error)}', 'Pin peta tidak dapat dipaparkan. ${friendlyError(error)}'));
    }
  }

  /// Starts or stops the pulsing rings: only while there are rings to
  /// pulse, and only while the map is on screen.
  void _updatePulse() {
    final pinRings = _pins?.any((pin) => pinPulseColor(pin.style) != null) ?? false;
    final targetRing = _nav != null && !_routing;
    if (!pinRings && !targetRing) {
      _pulseTimer?.cancel();
      _pulseTimer = null;
      return;
    }
    _pulseTimer ??= Timer.periodic(const Duration(milliseconds: 100), (_) {
      final map = _map;
      if (map == null || !_styleReady || !_animationsAllowed) return;
      _pulsePhase += 0.13;
      final scale = (math.sin(_pulsePhase) + 1) / 2; // 0..1
      final radius = (16 + scale * 12).toJS; // 16..28
      final opacity = (0.35 - scale * 0.2).toJS; // fades as it grows
      try {
        map.setPaintProperty(_pulseLayer, 'circle-radius', radius);
        map.setPaintProperty(_pulseLayer, 'circle-opacity', opacity);
        // The destination's gold ring pulses with the pins' rings.
        if (_nav != null) {
          map.setPaintProperty(_targetRingLayer, 'circle-radius', radius);
          map.setPaintProperty(_targetRingLayer, 'circle-opacity', opacity);
        }
      } catch (_) {
        // The style is being swapped; the next step catches up.
      }
    });
  }

  /// Centres on [CampusMapWebScreen.focusLocationId] and opens its card,
  /// once the map and the places are both there.
  void _maybeFocusRequestedLocation() {
    final id = widget.focusLocationId;
    final map = _map;
    if (id == null || _focusDone || !_contentArrived || !_everStyleLoaded || map == null || !mounted) return;
    _focusDone = true;
    CampusLocation? target;
    for (final location in _locations) {
      if (location.id == id) target = location;
    }
    final location = target;
    if (location == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('That location is no longer on the map.', 'Lokasi itu tiada lagi pada peta.'))),
      );
      return;
    }
    map.easeCamera({
      'center': [location.longitude, location.latitude],
      'zoom': 17.5,
      'padding': _noPadding,
      'duration': 900,
    });
    _showLocationCard(location);
  }

  void _onPinTap(_GlPin pin) {
    // Choosing a route or a tour: the pins don't open cards.
    if (_choice != null || _tour != null) return;
    final location = pin.location;
    if (location != null) {
      _showLocationCard(location);
      return;
    }
    final quest = pin.quest;
    if (quest != null) _showQuestCard(quest);
  }

  void _showLocationCard(CampusLocation location) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => LocationInfoCard(
        location: location,
        quests: questsAtLocation(location, _mapQuests),
        locationsService: _locationsService,
        onQuestTap: (quest) {
          // Swap the location card for that quest's own card.
          Navigator.of(sheetContext).pop();
          _showQuestCard(quest);
        },
        onNavigate: () {
          Navigator.of(sheetContext).pop();
          _previewNavigation(WebNavTarget.forLocation(location, questsAtLocation(location, _mapQuests)));
        },
      ),
    );
  }

  void _showQuestCard(CampusQuest quest) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => QuestInfoCard(
        quest: quest,
        closedPlace: closedPlaceFor(quest, _locations),
        onNavigate: quest.hasMapPosition
            ? () {
                Navigator.of(sheetContext).pop();
                _previewNavigation(WebNavTarget.forQuest(quest));
              }
            : null,
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Player position
  // ---------------------------------------------------------------------

  /// Browsers: geolocator shows the site's own location prompt.
  Future<bool> _ensureLocationPermission() async {
    var permission = await geo.Geolocator.checkPermission();
    if (permission == geo.LocationPermission.denied || permission == geo.LocationPermission.unableToDetermine) {
      permission = await geo.Geolocator.requestPermission();
    }
    return permission == geo.LocationPermission.whileInUse || permission == geo.LocationPermission.always;
  }

  Future<void> _startPlayerTracking() async {
    setState(() {
      _isLocating = true;
      _locationNotice = null;
    });

    try {
      final granted = await _ensureLocationPermission();
      if (!granted) {
        if (mounted) {
          setState(() {
            _locationNotice = tr('Location is blocked for this site. You can still explore the map; to see '
                'where you are, allow location for this site in your browser settings.', 'Lokasi disekat untuk laman ini. Anda masih boleh meneroka peta; untuk melihat kedudukan anda, benarkan lokasi untuk laman ini dalam tetapan pelayar anda.');
          });
        }
        return;
      }

      // A one-off fix so the marker appears straight away, rather than
      // waiting for the first stream update.
      try {
        _handlePosition(await geo.Geolocator.getCurrentPosition(
          locationSettings: const geo.LocationSettings(accuracy: geo.LocationAccuracy.high),
        ));
      } catch (_) {
        // The stream below will pick it up as soon as a fix is available.
      }

      // The browser keeps sending positions while this page is open (and
      // the screen is on -- see WebWakeLock during navigation).
      await _positionSubscription?.cancel();
      _positionSubscription = geo.Geolocator.getPositionStream(
        locationSettings: const geo.LocationSettings(
          accuracy: geo.LocationAccuracy.high,
          distanceFilter: 3, // metres -- avoids redundant updates while standing still
        ),
      ).listen(_handlePosition, onError: (Object _) {});
    } catch (error) {
      if (mounted) setState(() => _locationNotice = tr('Could not enable your location. ${friendlyError(error)}', 'Lokasi anda tidak dapat dihidupkan. ${friendlyError(error)}'));
    } finally {
      if (mounted) setState(() => _isLocating = false);
    }
  }

  void _handlePosition(geo.Position position) {
    if (!mounted) return;
    setState(() {
      _position = position;
      _nearPlace = nearPlaceLabel(position.latitude, position.longitude, _locations);
    });
    _syncPlayer();
    if (_nav != null) {
      _updateNavigation(position);
      if (identical(_nav, _tourNav)) _run?.addPosition(RoutePoint(position.latitude, position.longitude));
      _followPlayer();
    } else if (_is3D) {
      // The 3D view chases the player, like the phone map's.
      _follow3D();
    }
  }

  /// Which way the player arrow points. Browsers often give no heading
  /// while walking slowly, so during navigation it points along the route.
  double _playerHeading(geo.Position position) {
    final moving = !position.heading.isNaN && position.speed > 0.7;
    final next = _progress?.next;
    if (_nav != null && next != null && !moving) {
      return DirectionsService.bearingBetween(RoutePoint(position.latitude, position.longitude), next);
    }
    return position.heading.isNaN ? 0.0 : position.heading;
  }

  /// Puts the player on the map: the arrow, or the game piece in 3D.
  Future<void> _syncPlayer() async {
    final map = _map;
    final position = _position;
    if (map == null || position == null || !_styleReady) return;
    final explorer = _is3D;
    try {
      final added = explorer
          ? await _ensureImage(map, _explorerImage, () => createExplorerImage(pixelRatio: _pixelRatio))
          : await _ensureImage(map, _playerArrowImage, () => createPlayerImage(pixelRatio: _pixelRatio));
      if (!added || !mounted) return;
      final latest = _position ?? position;
      map.setGeoJson(_playerSource, {
        'type': 'Feature',
        'geometry': {
          'type': 'Point',
          'coordinates': [latest.longitude, latest.latitude],
        },
        'properties': {
          'kind': _is3D ? 'explorer' : 'arrow',
          'heading': _playerHeading(latest),
        },
      });
    } catch (_) {
      // The map was closed or its style swapped mid-update.
    }
  }

  Future<void> _recenterOnUser() async {
    // While navigating, recenter means "follow me again".
    if (_nav != null && _position != null) {
      setState(() => _followPaused = false);
      _followPlayer(durationMs: 700);
      return;
    }
    if (_is3D && _position != null) {
      setState(() => _followPaused = false);
      _follow3D(durationMs: 700);
      return;
    }

    setState(() {
      _isLocating = true;
      _locationNotice = null;
    });

    try {
      final granted = await _ensureLocationPermission();
      if (!granted) {
        if (mounted) {
          setState(() {
            _locationNotice = tr('Allow location for this site in your browser settings to recenter on your position.', 'Benarkan lokasi untuk laman ini dalam tetapan pelayar anda untuk kembali ke kedudukan anda.');
          });
        }
        return;
      }

      final position = await geo.Geolocator.getCurrentPosition(
        locationSettings: const geo.LocationSettings(accuracy: geo.LocationAccuracy.high),
      );
      _handlePosition(position);
      // Tracking may not have started yet if permission was only just given.
      if (_positionSubscription == null) unawaited(_startPlayerTracking());
      _map?.easeCamera({
        'center': [position.longitude, position.latitude],
        'zoom': 17,
        'padding': _noPadding,
        'duration': 800,
      });
    } catch (error) {
      if (mounted) setState(() => _locationNotice = tr('Could not find your location. ${friendlyError(error)}', 'Lokasi anda tidak dapat ditemui. ${friendlyError(error)}'));
    } finally {
      if (mounted) setState(() => _isLocating = false);
    }
  }

  // ---------------------------------------------------------------------
  // 2D / 3D and the compass
  // ---------------------------------------------------------------------

  /// 3D: tilts the map right where the player is looking (zooming in a
  /// little if needed, so the buildings show) and swaps in the game piece.
  /// It doesn't jump to the player: the locate button does that, and then
  /// keeps following them. 2D: flat and north up again, in the same place.
  void _toggle3D() {
    final map = _map;
    if (map == null) return;
    final next = !_is3D;
    setState(() {
      _is3D = next;
      // Following starts only when the player taps the locate button.
      _followPaused = next;
    });
    _syncPlayer();
    if (next) {
      map.easeCamera({
        'pitch': _threeDPitch,
        'zoom': math.max(map.getZoom(), 16.5),
        'padding': _noPadding,
        'duration': 800,
      });
    } else {
      map.easeCamera({'pitch': 0, 'bearing': 0, 'padding': _noPadding, 'duration': 800});
    }
  }

  void _follow3D({int durationMs = 600, double? bearing}) {
    final map = _map;
    final position = _position;
    if (map == null || position == null || _followPaused) return;
    final moving = !position.heading.isNaN && position.speed > 0.7;
    map.easeCamera({
      'center': [position.longitude, position.latitude],
      'zoom': _threeDZoom,
      'pitch': _threeDPitch,
      'bearing': bearing ?? (moving ? position.heading : map.getBearing()),
      'padding': _noPadding,
      'duration': durationMs,
    });
  }

  void _resetNorth() => _map?.easeCamera({'bearing': 0, 'duration': 500});

  void _onMapGesture() {
    if (_followPaused || (_nav == null && !_is3D)) return;
    if (mounted) setState(() => _followPaused = true);
  }

  // ---------------------------------------------------------------------
  // Navigation mode
  // ---------------------------------------------------------------------

  /// "Navigate": the route preview with Walk / Bike / Car, then Start.
  Future<void> _previewNavigation(WebNavTarget target) async {
    var position = _position;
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
          _handlePosition(position);
        } catch (_) {}
        if (_positionSubscription == null) unawaited(_startPlayerTracking());
      }
      if (mounted) setState(() => _isLocating = false);
    }
    if (!mounted) return;
    if (position == null) {
      setState(() => _locationNotice = tr('Allow location for this site in your browser settings to get directions.', 'Benarkan lokasi untuk laman ini dalam tetapan pelayar anda untuk mendapatkan arah.'));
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
      _locations,
      here: from,
      destination: RoutePoint(target.lat, target.lng),
      destinationLocationId: target.location?.id,
    );
    final center = _map?.getCenter();
    _openRouteChoice(
      _GlRouteChoice(
        target: target,
        position: startPosition,
        selection: RouteSelection(options, prefs.lastMode),
        showCarNote: !prefs.carNoteSeen,
        centerBefore: center == null ? null : RoutePoint(center.lat, center.lng),
        zoomBefore: _map?.getZoom(),
        bikeRental: rental == null
            ? null
            : BikeRentalOffer(
                name: rental.location.name,
                metersFromYou: rental.metersFromYou,
                // Straight from the tap, so the screen can be kept on.
                onGoThereFirst: !rental.goThereFirst
                    ? null
                    : () {
                        _closeRouteChoice();
                        _startNavigation(
                          WebNavTarget.forLocation(rental.location, questsAtLocation(rental.location, _mapQuests)),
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

  void _openRouteChoice(_GlRouteChoice choice) {
    choice.selection.addListener(_onRouteChoiceChanged);
    _is3D = false;
    _syncPlayer();
    setState(() {
      _choice = choice;
      _choiceFitted = -1;
      _choiceLabelZoom = null;
      _choicePanelHeight = 0;
      _previewBike = choice.selection.mode == TravelMode.cycling;
    });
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
    // Clears the grey routes, the labels and the trail.
    _syncRouteChoice();
    if (cancelled) {
      final center = choice.centerBefore;
      _map?.easeCamera({
        if (center != null) 'center': [center.lng, center.lat],
        if (choice.zoomBefore != null) 'zoom': choice.zoomBefore,
        'pitch': 0,
        'bearing': 0,
        'padding': _noPadding,
        'duration': 700,
      });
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
    _syncRouteChoice();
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
  void _fitRouteChoice() {
    final choice = _choice;
    final map = _map;
    if (choice == null || map == null || !mounted || !_styleReady) return;
    final selection = choice.selection;
    _choiceFitted = selection.fitVersion;
    _choiceFittedPanel = _choicePanelHeight;
    final (southWest, northEast) = routeBounds(selection.routes, selection.options.from, selection.options.to);
    // Room above for the labels, which stand on top of their routes.
    final top = MediaQuery.viewPaddingOf(context).top + 56;
    try {
      final bounds = [
        [southWest.lng, southWest.lat],
        [northEast.lng, northEast.lat],
      ].jsify()!;
      final options = {
        'padding': {'top': top, 'bottom': _choicePanelHeight + 24, 'left': 40, 'right': 40},
        'maxZoom': 18,
        'bearing': 0,
        'pitch': 0,
        'duration': 700,
      };
      // The labels again, placed for the zoom the camera is going to.
      final zoom = map.cameraForBounds(bounds, options.jsify()! as JSObject)?.zoom;
      if (zoom != null) {
        _choiceLabelZoom = math.min(zoom, 18);
        _syncRouteChoice();
      }
      map.fitBounds(bounds, options.jsify()! as JSObject);
    } catch (_) {
      // Not enough room (a tiny window): the map stays where it is.
    }
  }

  /// Draws the route options: the chosen one as the glowing trail (see
  /// [_trailPoints]), the others as grey lines under it, and a label on each.
  Future<void> _syncRouteChoice() async {
    final map = _map;
    if (map == null || !_styleReady) return;
    final run = ++_choiceDrawRun;
    final selection = _choice?.selection;
    final routes = selection?.routes ?? const <TravelRoute>[];
    final selectedIndex = selection?.selectedIndex ?? -1;
    try {
      map.setGeoJson(_altSource, {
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
      });
      final features = <Map<String, Object?>>[];
      final texts = [for (final route in routes) routeSummary(route)];
      final ends = selection?.options;
      final spots = routes.isEmpty
          ? const <RouteLabelSpot>[]
          : routeLabelSpots(
              routes,
              selectedIndex: selectedIndex,
              sizes: [for (var i = 0; i < routes.length; i++) routeLabelSize(texts[i], selected: i == selectedIndex)],
              metersPerPixel: metersPerPixel(routes.first.points.first.lat, _choiceLabelZoom ?? map.getZoom()),
              from: ends?.from,
              to: ends?.to,
            );
      for (var i = 0; i < routes.length; i++) {
        final selected = i == selectedIndex;
        final text = texts[i];
        final below = spots[i].below;
        final dark = _styleIsDark;
        final image = 'umsq-route-label-${selected ? 1 : 0}${dark ? 1 : 0}${below ? 1 : 0}-$text';
        final ready = await _ensureImage(
          map,
          image,
          () async => (await createRouteLabel(text, selected: selected, dark: dark, pixelRatio: _pixelRatio, below: below)).bytes,
        );
        // A newer change (or the style swapping) meanwhile: that run draws.
        if (!ready || run != _choiceDrawRun) return;
        features.add({
          'type': 'Feature',
          'properties': {'index': i, 'image': image, 'sort': selected ? 1 : 0, 'anchor': below ? 'top' : 'bottom'},
          'geometry': {
            'type': 'Point',
            'coordinates': [spots[i].at.lng, spots[i].at.lat],
          },
        });
      }
      map.setGeoJson(_labelSource, {'type': 'FeatureCollection', 'features': features});
    } catch (_) {
      // The map was closed or its style swapped; the next change redraws.
    }
    await _syncTrail();
    if (selection?.selected != null && _trailTimer == null) _startTrailAnimation();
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

  /// [CampusMapWebScreen.tour]: once the map and the places are both there.
  void _maybeOpenRequestedTour() {
    // A tour left unfinished, once the places are there.
    if (!_savedTourAsked && _contentArrived) {
      _savedTourAsked = true;
      _loadSavedTour();
    }
    final tour = widget.tour;
    if (tour == null || _tourRequestDone || !_contentArrived || !_everStyleLoaded || _map == null || !mounted) return;
    _tourRequestDone = true;
    _openTourPreview(tour);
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
    if (_map == null || _nav != null) return;
    var position = _position;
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
          _handlePosition(position);
        } catch (_) {}
        if (_positionSubscription == null) unawaited(_startPlayerTracking());
      }
      if (mounted) setState(() => _isLocating = false);
    }
    if (!mounted) return;
    if (position == null) {
      setState(() => _locationNotice = tr('Allow location for this site in your browser settings to plan a tour from where you are.', 'Benarkan lokasi untuk laman ini dalam tetapan pelayar anda untuk merancang lawatan dari lokasi anda.'));
      return;
    }
    _closeRouteChoice();
    _closeTour();
    final preview = TourPreview(
      setup: setup,
      origin: RoutePoint(position.latitude, position.longitude),
      locations: _locations,
      quests: _mapQuests,
    );
    final center = _map?.getCenter();
    _tourCenterBefore = center == null ? null : RoutePoint(center.lat, center.lng);
    _tourZoomBefore = _map?.getZoom();
    preview.addListener(_onTourChanged);
    _is3D = false;
    _syncPlayer();
    setState(() {
      _tour = preview;
      _tourFitted = -1;
      _tourPanelHeight = 0;
      _locationNotice = null;
    });
    _syncPins();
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
    _syncTour();
    _syncPins();
    if (cancelled) {
      final center = _tourCenterBefore;
      _map?.easeCamera({
        if (center != null) 'center': [center.lng, center.lat],
        if (_tourZoomBefore != null) 'zoom': _tourZoomBefore,
        'pitch': 0,
        'bearing': 0,
        'padding': _noPadding,
        'duration': 700,
      });
    }
  }

  /// "Start tour", straight from the tap (so the screen can be kept on):
  /// heads for the tour's first stop (or its start) with the tour's travel
  /// mode, using the usual navigation.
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

  List<CampusLocation> get _tourLocations => _locations;

  RoutePoint? get _here {
    final p = _position;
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

  /// A tour left unfinished (paused, or cut short by closing the page).
  Future<void> _loadSavedTour() async {
    final run = await TourRunStore.load(context.read<AuthService>().currentUser?.uid);
    if (run == null || !mounted || _run != null) return;
    _setRun(run);
  }

  /// Where navigation goes for a tour target: its place (with its quests),
  /// or a point (back where the tour started).
  WebNavTarget _tourTarget(TourTarget target) {
    final location = TourRun.locationOf(target, _tourLocations);
    if (location != null) return WebNavTarget.forLocation(location, questsAtLocation(location, _mapQuests));
    return WebNavTarget(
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
    _endNavigation();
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
      quests: questsAtLocation(location, _mapQuests),
      userId: context.read<AuthService>().currentUser?.uid,
      locationsService: _locationsService,
    );
    if (fresh == null || !mounted) return;
    setState(() => _mapQuests = withFreshQuests(_mapQuests, fresh));
  }

  /// The tour whose stop [discovery] is, while its celebration shows.
  TourRun? _tourStopOf(WebDiscovery discovery) {
    final run = _run;
    return run != null && run.atStop && identical(discovery.target, _tourNav) ? run : null;
  }

  void _onTourChanged() {
    if (_tour == null || !mounted) return;
    _syncTour();
    _scheduleTourFit();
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
  void _fitTour() {
    final preview = _tour;
    final map = _map;
    if (preview == null || map == null || !mounted || !_styleReady) return;
    _tourFitted = preview.fitVersion;
    _tourFittedPanel = _tourPanelHeight;
    final (southWest, northEast) = preview.bounds;
    try {
      map.fitBounds(
        [
          [southWest.lng, southWest.lat],
          [northEast.lng, northEast.lat],
        ].jsify()!,
        {
          'padding': {'top': MediaQuery.viewPaddingOf(context).top + 40, 'bottom': _tourPanelHeight + 24, 'left': 40, 'right': 40},
          'maxZoom': 18,
          'bearing': 0,
          'pitch': 0,
          'duration': 700,
        }.jsify()! as JSObject,
      );
    } catch (_) {
      // Not enough room (a tiny window): the map stays where it is.
    }
  }

  /// Draws the tour: its path as the trail (see [_trailPoints]) and a
  /// numbered coin on each stop.
  Future<void> _syncTour() async {
    final map = _map;
    if (map == null || !_styleReady) return;
    final run = ++_tourDrawRun;
    final preview = _tour;
    try {
      final features = <Map<String, Object?>>[];
      for (final m in preview?.markers ?? const <TourMarker>[]) {
        final icon = tourMarkerIcon(m.kind);
        final image = 'umsq-tour-stop-${m.kind.name}-${m.label}';
        final ready = await _ensureImage(
          map,
          image,
          () async => (await createTourStopImage(text: icon == null ? m.label : null, icon: icon, pixelRatio: _pixelRatio)).bytes,
        );
        // A newer change (or the style swapping) meanwhile: that run draws.
        if (!ready || run != _tourDrawRun) return;
        features.add({
          'type': 'Feature',
          'properties': {'image': image, 'sort': -(m.number ?? 0)},
          'geometry': {
            'type': 'Point',
            'coordinates': [m.at.lng, m.at.lat],
          },
        });
      }
      map.setGeoJson(_tourStopSource, {'type': 'FeatureCollection', 'features': features});
    } catch (_) {
      // The map was closed or its style swapped; the next change redraws.
    }
    await _syncTrail();
    if (preview != null && preview.path.length >= 2 && _trailTimer == null) _startTrailAnimation();
  }

  /// Starts navigating to [target] with [route] (from the preview), or
  /// fetches a route for [mode]. With [thenBikeTo], [target] is a bike
  /// rental place and arriving there offers to cycle on to [thenBikeTo].
  Future<void> _startNavigation(
    WebNavTarget target, {
    TravelRoute? route,
    TravelMode mode = TravelMode.walking,
    geo.Position? position,
    WebNavTarget? thenBikeTo,
  }) async {
    // Heading somewhere else pauses the tour.
    final run = _run;
    if (run != null && !run.paused && !identical(target, _tourNav)) {
      run.pause();
      _tourNav = null;
    }
    _endNavigation(resetView: false);
    // Asked for straight from the tap (Start in the route preview): some
    // browsers only keep the screen on when the request comes from the user.
    _wakeLock.acquire();
    setState(() {
      _nav = target;
      _bikeTo = thenBikeTo;
      _travelMode = route?.mode ?? mode;
      _routing = true;
      _locationNotice = null;
    });

    position = _position ?? position;
    if (position == null) {
      final granted = await _ensureLocationPermission();
      if (granted) {
        try {
          position = await geo.Geolocator.getCurrentPosition(
            locationSettings: const geo.LocationSettings(accuracy: geo.LocationAccuracy.high),
          );
          _handlePosition(position);
        } catch (_) {}
        if (_positionSubscription == null) unawaited(_startPlayerTracking());
      }
    }
    if (!mounted || _nav != target) return;
    if (position == null) {
      _wakeLock.release();
      setState(() {
        _nav = null;
        _routing = false;
        _travelMode = TravelMode.walking;
        _bikeTo = null;
        _locationNotice = tr('Allow location for this site in your browser settings to get directions.', 'Benarkan lokasi untuk laman ini dalam tetapan pelayar anda untuk mendapatkan arah.');
      });
      return;
    }

    final from = RoutePoint(position.latitude, position.longitude);
    // Walking includes the campus shortcuts (the best option, no choosing).
    route ??= await bestRoute(_directions, from, RoutePoint(target.lat, target.lng), mode);
    if (!mounted || _nav != target) return;
    if (route == null) {
      _wakeLock.release();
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

    setState(() {
      _routing = false;
      // The phone map's navigation view: tilted, with the game piece.
      _is3D = true;
    });
    final here = _position ?? position;
    _updateNavigation(here);
    _syncTrail();
    _syncTarget();
    _syncPlayer();
    _startTrailAnimation();
    _updatePulse();
    if (_arrived) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const AppIcon(Icons.screen_lock_portrait_rounded, color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(_travelMode.keepScreenOpenText)),
          ],
        ),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 110),
        duration: const Duration(seconds: 4),
      ),
    );

    final next = _progress?.next;
    if (next != null) _cameraBearing = DirectionsService.bearingBetween(RoutePoint(here.latitude, here.longitude), next);
    _followPlayer(durationMs: 1400);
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
    _syncTrail();

    if (check.arrived) {
      _arrive();
      return;
    }

    // Wandered off a real route: ask for a new one (at most every 20 s).
    if (check.offRoute && DateTime.now().difference(_lastReroute) > const Duration(seconds: 20)) {
      _reroute(here, nav);
    }
  }

  /// Driving, close to the place: walking navigation for the last part
  /// (straight from the tap, so the screen stays on).
  void _parkAndWalkNow(WebNavTarget nav) {
    _startNavigation(nav, mode: TravelMode.walking);
  }

  Future<void> _reroute(RoutePoint from, WebNavTarget nav) async {
    _lastReroute = DateTime.now();
    final mode = _route?.mode ?? TravelMode.walking;
    // Walking includes the campus shortcuts again; the best option is taken.
    final route = await bestRoute(_directions, from, RoutePoint(nav.lat, nav.lng), mode);
    // No new car route: keep following the current one.
    if (!mounted || _nav != nav || _arrived || route == null) return;
    _route = route;
    final position = _position;
    if (position != null) _updateNavigation(position);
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
    setState(() => _discovery = WebDiscovery(nav, firstTime));
  }

  /// Stops navigation, clears the route and lets the screen sleep again.
  /// With [resetView], the map turns back to a flat, north-up view.
  void _endNavigation({bool resetView = true}) {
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
    _wakeLock.release();
    _trailTimer?.cancel();
    _trailTimer = null;
    _syncTrail();
    _syncTarget();
    _updatePulse();
    if (!mounted) return;
    if (wasNavigating && resetView) {
      final position = _position;
      _is3D = false;
      _syncPlayer();
      _map?.easeCamera({
        if (position != null) 'center': [position.longitude, position.latitude],
        'zoom': 17,
        'pitch': 0,
        'bearing': 0,
        'padding': _noPadding,
        'duration': 900,
      });
    }
    setState(() {});
  }

  /// The part of the route still ahead (the whole route until the first
  /// position update).
  List<RoutePoint> _trailPoints() {
    final choice = _choice;
    if (choice != null) return choice.selection.selected?.points ?? const [];
    final tour = _tour;
    if (tour != null) return tour.path;
    final route = _route;
    if (_nav == null || route == null) return const [];
    return _progress?.remainingPath ?? route.points;
  }

  /// Shows what's left of the route (nothing when not navigating). The
  /// arrow and coin art goes on the map first.
  Future<void> _syncTrail() async {
    final map = _map;
    if (map == null || !_styleReady) return;
    final points = _trailPoints();
    try {
      if (points.length >= 2) {
        final ready = await _ensureImage(
              map,
              _trailChevronImage,
              () async => (await createTrailChevron(pixelRatio: _pixelRatio)).bytes,
            ) &&
            await _ensureImage(map, _trailCoinImage, () async => (await createTrailCoin(pixelRatio: _pixelRatio)).bytes);
        if (!ready || !mounted) return;
      }
      // The latest path: the player may have moved while the art loaded.
      final latest = _trailPoints();
      map.setGeoJson(
        _trailSource,
        latest.length < 2
            ? _noFeatures
            : {
                'type': 'Feature',
                'properties': <String, Object?>{},
                'geometry': {
                  'type': 'LineString',
                  'coordinates': [
                    for (final p in latest) [p.lng, p.lat],
                  ],
                },
              },
      );
      await _syncShortcutStarts(map);
    } catch (_) {
      // The map was closed or its style swapped; the next update redraws it.
    }
  }

  /// A badge where each shortcut on the shown route starts: the chosen
  /// option while choosing, the part still ahead while navigating.
  Future<void> _syncShortcutStarts(GlMap map) async {
    final choice = _choice;
    final route = choice != null ? choice.selection.selected : (_nav == null ? null : _route);
    final fromIndex = choice != null ? 0 : (_progress?.nextIndex ?? 0);
    final features = shortcutStartFeatures(route, fromIndex: fromIndex);
    final dark = _styleIsDark;
    for (final f in features) {
      final stairs = (f['properties']! as Map)['icon'] == 'stairs';
      final image = 'umsq-shortcut-${stairs ? 'stairs' : 'path'}-${dark ? 1 : 0}';
      final ready = await _ensureImage(
        map,
        image,
        () async => (await createShortcutBadge(stairs: stairs, dark: dark, pixelRatio: _pixelRatio)).bytes,
      );
      if (!ready || !mounted) return;
      (f['properties']! as Map)['image'] = image;
    }
    map.setGeoJson(_shortcutStartSource, {'type': 'FeatureCollection', 'features': features});
  }

  /// Every active campus shortcut as a faint dashed line (kept up to date).
  void _syncShortcutNetwork() {
    final map = _map;
    if (map == null || !_styleReady || !mounted) return;
    try {
      map.setGeoJson(_shortcutLineSource, {
        'type': 'FeatureCollection',
        'features': shortcutNetworkFeatures(CampusPathsService.instance.graph.value),
      });
    } catch (_) {}
  }

  /// The gold rings under the destination, once the route is ready.
  void _syncTarget() {
    final map = _map;
    if (map == null || !_styleReady) return;
    final nav = _nav;
    try {
      map.setGeoJson(
        _targetSource,
        nav == null || _routing
            ? _noFeatures
            : {
                'type': 'Feature',
                'properties': <String, Object?>{},
                'geometry': {
                  'type': 'Point',
                  'coordinates': [nav.lng, nav.lat],
                },
              },
      );
    } catch (_) {}
  }

  /// Slides the arrows towards the destination and gently pulses the glow,
  /// at the phone map's speed (2.4 px every 70 ms), in smaller steps for a
  /// smoother slide. Paused while the map isn't on screen.
  void _startTrailAnimation() {
    _trailTimer?.cancel();
    _trailTimer = Timer.periodic(const Duration(milliseconds: 50), (timer) {
      final map = _map;
      if (map == null || (_nav == null && _choice == null && _tour == null)) {
        timer.cancel();
        if (identical(_trailTimer, timer)) _trailTimer = null;
        return;
      }
      if (!_styleReady || !_animationsAllowed) return;
      // Moving exactly one spacing then wrapping looks like an endless flow.
      // Faster on a bike and in a car.
      final mode = _choice?.selection.mode ?? _tour?.mode ?? _travelMode;
      _trailOffset = (_trailOffset + 2.4 * 50 / 70 * mode.arrowSpeed) % _trailSpacing;
      _trailTick++;
      try {
        map.setLayoutProperty(_trailArrowLayer, 'icon-offset', [_trailOffset, 0].jsify());
        if (_trailTick % 4 == 0) {
          // The phone map's glow: 0.25..0.65, one breath about every 2.6 s.
          final glow = 0.45 + 0.2 * math.sin(_trailTick * 50 / 420);
          map.setPaintProperty(_trailGlowLayer, 'line-opacity', glow.toJS);
        }
      } catch (_) {
        // The style is being swapped; the next step catches up.
      }
    });
  }

  /// The phone map's navigation camera: tilted behind the player, turned
  /// so the next part of the route points up. The player sits a little
  /// below the middle, so more of the way ahead shows; on a bike and in a
  /// car a little further out and lower still (see TravelModeLook).
  void _followPlayer({int durationMs = 600}) {
    final map = _map;
    final position = _position;
    if (map == null || position == null || _nav == null || _route == null || _followPaused) return;

    final next = _progress?.next;
    if (next != null) {
      final bearing = DirectionsService.bearingBetween(RoutePoint(position.latitude, position.longitude), next);
      // Small wobbles in the GPS position shouldn't swing the map around.
      if (_angleBetween(bearing, _cameraBearing).abs() > 4) _cameraBearing = bearing;
    }

    final height = _lastMapSize?.height ?? 700;
    map.easeCamera({
      'center': [position.longitude, position.latitude],
      'zoom': _followZoom + _travelMode.followZoomOffset,
      'pitch': _followPitch,
      'bearing': _cameraBearing,
      // Top padding moves the centre (the player) down by half its height.
      'padding': {'top': height * (0.3 + 2 * _travelMode.lookAheadShare), 'bottom': 0, 'left': 0, 'right': 0},
      'duration': durationMs,
    });
  }

  /// Shows the whole route from higher up; "Follow me" resumes following.
  void _showRouteOverview() {
    final map = _map;
    final nav = _nav;
    final position = _position;
    if (map == null || nav == null || position == null) return;
    setState(() => _followPaused = true);
    final points = [
      RoutePoint(position.latitude, position.longitude),
      RoutePoint(nav.lat, nav.lng),
      ..._trailPoints(),
    ];
    var minLat = points.first.lat, maxLat = points.first.lat;
    var minLng = points.first.lng, maxLng = points.first.lng;
    for (final p in points) {
      minLat = math.min(minLat, p.lat);
      maxLat = math.max(maxLat, p.lat);
      minLng = math.min(minLng, p.lng);
      maxLng = math.max(maxLng, p.lng);
    }
    map.fitBounds(
      [
        [minLng, minLat],
        [maxLng, maxLat],
      ].jsify()!,
      {
        // Room for the banner above and the buttons below.
        'padding': {'top': 150, 'bottom': 170, 'left': 56, 'right': 56},
        'maxZoom': _followZoom,
        // Seen from higher up, still facing the way to go (as on the phone).
        'bearing': _cameraBearing,
        'pitch': 40,
        'duration': 900,
      }.jsify()! as JSObject,
    );
  }

  /// "View Quest" / "View Place" from the nearby card or the celebration.
  void _openTargetCard(WebNavTarget nav) {
    final quest = nav.quest;
    final location = nav.location;
    if (quest != null) {
      _showQuestCard(quest);
    } else if (location != null) {
      _showLocationCard(location);
    }
  }

  /// Signed difference a - b in degrees, between -180 and 180.
  static double _angleBetween(double a, double b) => ((a - b + 540) % 360) - 180;

  static String _hex(Color color) => '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  // ---------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final isDark = context.watch<ThemeService>().isDarkMode;
    // A language change (Settings): put the pin names in the new language.
    final language = context.watch<LanguageService>().code;
    if (language != _pinLanguage) {
      _pinLanguage = language;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncPins();
      });
    }
    if (_map != null && isDark != _styleIsDark) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && isDark != _styleIsDark) _switchStyle(isDark);
      });
    }
    final profile = context.read<AuthService>().userProfile;
    // A profile that loads after the map opened: filter the quests again
    // (student-only quests are hidden from visitors).
    final isStudent = context.select<AuthService, bool>((auth) => auth.userProfile?.userType == UserType.student);
    if (isStudent != _lastIsStudent) {
      _lastIsStudent = isStudent;
      WidgetsBinding.instance.addPostFrameCallback((_) => _data?.refresh());
    }

    // Cards, dialogs and the discovery scene on top: the map stops taking
    // touches, and its animations pause while another screen covers it.
    _routeIsCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    // Bike rental pins: the highlighted badge while a bike is in play.
    if (_bikeBadgeShown != _bikeBadgeWanted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _bikeBadgeShown == _bikeBadgeWanted) return;
        _bikeBadgeShown = _bikeBadgeWanted;
        _syncPins();
      });
    }
    final mapInteractive = _routeIsCurrent && _discovery == null;
    WidgetsBinding.instance.addPostFrameCallback((_) => _setMapPointerEnabled(mapInteractive));

    final completed = _mapQuests.where((quest) => quest.state == 'completed');
    final completedXp = completed.fold(0, (sum, quest) => sum + quest.xpReward);

    final nav = _nav;
    final navigating = nav != null;
    // Driving and close: the park-and-walk card instead of the nearby card.
    final showParkCard = navigating && _parkAndWalk && !_routing && _discovery == null;
    final showNearbyCard = navigating && _nearby && !showParkCard && !_routing && _discovery == null;
    final showCard = showNearbyCard || showParkCard;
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
    final notice = _contentLoadError ??
        (_contentSlow ? tr('Still loading the campus places. Check your internet connection.', 'Tempat kampus masih dimuatkan. Semak sambungan internet anda.') : _locationNotice);

    return Scaffold(
      backgroundColor: colors.scaffoldBackground,
      body: Stack(
        fit: StackFit.expand,
        children: [
          LayoutBuilder(
            key: const ValueKey('umsq-gl-map'),
            builder: (context, constraints) {
              _onMapResized(constraints.biggest);
              return HtmlElementView.fromTagName(tagName: 'div', onElementCreated: _onMapElementCreated);
            },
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
                            // Only when the map was pushed on top of another screen.
                            if (Navigator.of(context).canPop()) ...[
                              WebPointerShield(
                                child: FloatingActionButton(
                                  heroTag: 'umsquest_map_back',
                                  mini: true,
                                  backgroundColor: colors.cardBackground,
                                  foregroundColor: AppColors.brandGreen,
                                  onPressed: () => Navigator.of(context).pop(),
                                  child: const AppIcon(Icons.arrow_back),
                                ),
                              ),
                              const SizedBox(height: 10),
                            ],
                            if (run == null)
                              WebPointerShield(child: MapToursButton(onPressed: _openTours))
                            else if (run.paused)
                              WebPointerShield(child: MapResumeTourButton(run: run, onPressed: _resumeTour)),
                          ],
                        ),
                        const SizedBox(width: 12),
                        // Shrinks rather than overflows on a 320 px phone with large text.
                        Expanded(
                          child: Align(
                            alignment: Alignment.topRight,
                            child: _mapQuests.isEmpty
                                ? null
                                : FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.topRight,
                                    child: WebPointerShield(
                                      child: ExplorationProgressCard(
                                        colors: colors,
                                        completed: completed.length,
                                        total: _mapQuests.length,
                                        xp: completedXp,
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                    if (notice != null) ...[
                      const SizedBox(height: 8),
                      WebPointerShield(child: MapInfoBanner(colors: colors, message: notice)),
                    ],
                  ],
                ),
              ),
            ),

          // Navigation banner: where to go, how far, which way.
          if (nav != null)
            Positioned(
              top: 12,
              left: 12,
              right: 12,
              child: SafeArea(
                child: WebPointerShield(child: Column(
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
                )),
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
                child: WebPointerShield(
                  child: NavDistanceCard(
                    distance: formatDistance(_progress!.remainingMeters),
                    time: formatTravelTime(_progress!.remainingMeters, _route!.metersPerSecond),
                    straightLine: _route!.isStraightLine,
                    icon: _travelMode.icon,
                  ),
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
                child: WebPointerShield(
                  child: PlayerPlaceChip(
                    photoBase64: profile.photoBase64,
                    initial: profile.displayName.isNotEmpty ? profile.displayName[0].toUpperCase() : 'E',
                    avatarColor: AppColors.avatarFill(isStudent: profile.userType == UserType.student),
                    place: _nearPlace!,
                  ),
                ),
              ),
            ),

          // Bottom-right: compass (when turned), 3D / route overview, and
          // my location / follow me.
          if (!showCard && !choosing && !tourCard)
            Positioned(
              right: 16,
              bottom: bottomGap,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (!navigating)
                    ValueListenableBuilder<double>(
                      valueListenable: _bearing,
                      builder: (context, bearing, _) {
                        final turned = _angleBetween(bearing, 0).abs() > 1;
                        if (!turned) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: WebPointerShield(child: _CompassButton(bearing: bearing, colors: colors, onPressed: _resetNorth)),
                        );
                      },
                    ),
                  // 64 above the big button's bottom edge, as before.
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: WebPointerShield(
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
                              onPressed: _toggle3D,
                              tooltip: _is3D ? tr('Switch to 2D map view', 'Tukar ke paparan peta 2D') : tr('Switch to 3D view', 'Tukar ke paparan 3D'),
                              child: AppIcon(_is3D ? Icons.map_outlined : Icons.view_in_ar),
                            ),
                    ),
                  ),
                  WebPointerShield(
                    child: FloatingActionButton(
                      heroTag: 'umsquest_recenter',
                      backgroundColor: colors.cardBackground,
                      foregroundColor: AppColors.brandGreen,
                      onPressed: _isLocating ? null : _recenterOnUser,
                      tooltip: navigating || _is3D ? tr('Follow me', 'Ikut saya') : tr('My location', 'Lokasi saya'),
                      child: _isLocating
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : AppIcon(navigating ? Icons.navigation_rounded : Icons.my_location),
                    ),
                  ),
                ],
              ),
            ),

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
                    child: WebPointerShield(child: TourStopCard(
                      run: run,
                      locations: _tourLocations,
                      quests: switch (TourRun.locationOf(run.current, _tourLocations)) {
                        final location? => questsAtLocation(location, _mapQuests),
                        null => const [],
                      },
                      busy: _tourBusy,
                      onDoQuest: _doTourQuest,
                      onNext: () => _tourHeadOn((r) => r.next()),
                      onPause: _pauseTour,
                    )),
                  ),
                ),
              ),
            ),

          // Close to the place: what's here and a button to play it.
          if (nav != null && showNearbyCard)
            Positioned(
              left: 12,
              right: 12,
              bottom: 16,
              child: SafeArea(
                top: false,
                child: WebPointerShield(
                  child: buildWebNearbyCard(nav, directMeters: _directMeters, onPressed: () => _openTargetCard(nav)),
                ),
              ),
            ),

          // Driving and close: park, then walk the last part.
          if (nav != null && showParkCard)
            Positioned(
              left: 12,
              right: 12,
              bottom: 16,
              child: SafeArea(
                top: false,
                child: WebPointerShield(
                  child: ParkAndWalkCard(
                    name: nav.name,
                    distance: formatDistance(_directMeters ?? 0),
                    onWalk: () => _parkAndWalkNow(nav),
                  ),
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
                  child: WebPointerShield(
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
            ),

          // Choosing a route: the options under the map.
          if (choice != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _buildRouteChoicePanel(choice),
            ),

          // Arrived: the celebration (the map stops taking touches meanwhile).
          if (_discovery != null)
            Positioned.fill(
              child: buildWebDiscoveryOverlay(
                _discovery!,
                tourRun: _tourStopOf(_discovery!),
                onDoQuest: () {
                  _endNavigation();
                  _doTourQuest();
                },
                onPrimary: () {
                  final target = _discovery!.target;
                  _endNavigation();
                  _openTargetCard(target);
                },
                onContinue: _endNavigation,
                // At the bike rental place: cycle on to where the player was going.
                bikeOnTo: _bikeTo,
                onBikeOn: () {
                  final to = _bikeTo;
                  if (to != null) _startNavigation(to, mode: TravelMode.cycling);
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildRouteChoicePanel(_GlRouteChoice choice) {
    return Align(
      alignment: Alignment.bottomCenter,
      // Wide windows: a panel of phone width, centred.
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: WebPointerShield(
          child: RoutePreviewPanel(
            key: ObjectKey(choice),
            selection: choice.selection,
            destinationName: choice.target.name,
            destinationIcon: choice.target.icon,
            showCarNote: choice.showCarNote,
            bikeRental: choice.bikeRental,
            // Straight from the Start tap, so the screen can be kept on.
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
      ),
    );
  }

  Widget _buildBanner(WebNavTarget nav) {
    final playable = nav.playableQuests;
    final direct = _directMeters;
    final route = _route;
    final progress = _progress;
    final position = _position;

    String title;
    String subtitle;
    if (_routing || route == null || progress == null) {
      title = tr('Head to ${nav.name}', 'Menuju ke ${nav.name}');
      subtitle = tr('Finding a ${_travelMode.routeNoun}...', 'Mencari ${_travelMode.routeNoun}...');
    } else if (_parkAndWalk) {
      title = tr('You’re close', 'Anda sudah dekat');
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
      // Relative to the way the map is facing now (the player can turn it).
      arrow = DirectionsService.bearingBetween(RoutePoint(position.latitude, position.longitude), progress.next) -
          _bearing.value;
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
      menuActions: [
        NavigationBannerAction(
          icon: Icons.open_in_new_rounded,
          label: tr('Open in Google Maps', 'Buka dalam Google Maps'),
          // Straight from the menu tap, so the browser allows the new tab.
          onTap: () => openWalkingDirections(nav.lat, nav.lng),
        ),
      ],
    );
  }
}

/// One pin on the map: a place (with its quests) or a quest of its own.
class _GlPin {
  const _GlPin({
    required this.key,
    required this.lat,
    required this.lng,
    required this.style,
    required this.image,
    this.bikeImage,
    this.location,
    this.quest,
  });

  /// `location:ID` or `quest:ID`, carried by the map feature for taps.
  final String key;
  final double lat;
  final double lng;

  /// The place's or quest's name, in the app's current language.
  String get name => location?.name ?? quest?.name ?? '';

  final PinStyle style;

  /// The map image id of its pin art.
  final String image;

  /// Bike rental places: the pin art with the highlighted bike badge.
  final String? bikeImage;
  final CampusLocation? location;
  final CampusQuest? quest;
}

/// Shown while the map is turned away from north: the needle points north,
/// and a tap turns the map back.
class _CompassButton extends StatelessWidget {
  const _CompassButton({required this.bearing, required this.colors, required this.onPressed});

  final double bearing;
  final AppColors colors;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton(
      heroTag: 'umsquest_compass',
      mini: true,
      backgroundColor: colors.cardBackground,
      onPressed: onPressed,
      tooltip: tr('Face north', 'Hadap utara'),
      child: Transform.rotate(
        angle: -bearing * math.pi / 180,
        child: const _CompassNeedle(),
      ),
    );
  }
}

class _CompassNeedle extends StatelessWidget {
  const _CompassNeedle();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(width: 22, height: 22, child: CustomPaint(painter: _NeedlePainter()));
  }
}

class _NeedlePainter extends CustomPainter {
  const _NeedlePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final half = size.height / 2;
    const w = 5.0;
    final north = Path()
      ..moveTo(c.dx, c.dy - half)
      ..lineTo(c.dx + w, c.dy)
      ..lineTo(c.dx - w, c.dy)
      ..close();
    final south = Path()
      ..moveTo(c.dx, c.dy + half)
      ..lineTo(c.dx + w, c.dy)
      ..lineTo(c.dx - w, c.dy)
      ..close();
    canvas.drawPath(north, Paint()..color = const Color(0xFFE53935));
    canvas.drawPath(south, Paint()..color = const Color(0xFF9CA3AF));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// The open route selection: where to, from where, and the options.
class _GlRouteChoice {
  _GlRouteChoice({
    required this.target,
    required this.position,
    required this.selection,
    required this.showCarNote,
    this.centerBefore,
    this.zoomBefore,
    this.bikeRental,
  });

  final WebNavTarget target;
  final geo.Position position;
  final RouteSelection selection;
  final bool showCarNote;

  /// Where the camera was, for Cancel.
  final RoutePoint? centerBefore;
  final double? zoomBefore;
  final BikeRentalOffer? bikeRental;
}
