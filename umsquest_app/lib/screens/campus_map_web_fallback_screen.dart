import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui show Path;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart' as geo;
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../config/mapbox_config.dart';
import '../map/map_pin_rules.dart';
import '../map/web_links.dart';
import '../map/web_map_data.dart';
import '../map/web_nav_target.dart';
import '../map/web_trail_layer.dart';
import '../map/web_wake_lock.dart';
import '../models/campus_location.dart';
import '../models/campus_quest.dart';
import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../services/campus_paths_service.dart';
import '../services/directions_service.dart';
import '../services/discovery_service.dart';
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
import '../widgets/game_stat_tile.dart';
import '../widgets/tour_preview_panel.dart';
import '../widgets/tour_run_overlays.dart';
import 'tours_screen.dart';
import '../utils/friendly_error.dart';
import '../widgets/app_icon.dart';
import '../models/localized_text.dart';

/// The FLAT web campus map, used only when the 3D map (CampusMapWebScreen,
/// Mapbox GL JS) can't run: no WebGL, or GL JS didn't load. Shown by
/// CampusMapWebScreen itself, never opened directly.
///
/// The same campus Mapbox styles are shown as raster tiles through
/// flutter_map, with the same pins (map_marker_art.dart), the same pin
/// rules (map_pin_rules.dart) and the same LocationInfoCard/QuestInfoCard.
///
/// Navigation happens inside this map, like on the phone app: the same
/// walking route (DirectionsService, with its straight-line fallback), the
/// same "nearby" (70 m), arrival (25 m) and reroute (40 m off the route)
/// rules, the same banner, cards and "Location Discovered!" scene, and a
/// glowing trail with sliding chevrons. The map is flat (flutter_map has no
/// tilt), but it follows the player and turns so the way ahead points up.
/// Google Maps is still offered from the banner's menu.
class CampusMapWebFallbackScreen extends StatefulWidget {
  const CampusMapWebFallbackScreen({super.key, this.focusLocationId, this.tour});

  /// Opens with the map centred on this location and its info card shown
  /// (e.g. from a "New location" notification).
  final String? focusLocationId;

  /// Opens with this tour's preview (Campus Tours on the dashboard).
  final TourSetup? tour;

  @override
  State<CampusMapWebFallbackScreen> createState() => _CampusMapWebFallbackScreenState();
}

class _CampusMapWebFallbackScreenState extends State<CampusMapWebFallbackScreen> with TickerProviderStateMixin {
  // Universiti Malaysia Sabah, Kota Kinabalu campus (same view as mobile).
  static const LatLng _umsCenter = LatLng(6.0358, 116.1225);
  static const double _initialZoom = 15.5;

  /// Close enough to see the paths around the player on a flat map.
  static const double _followZoom = 18;

  // The size createPinImage draws a pin at (logical pixels); its tip sits
  // pinAnchorOffset above the bottom of the image.
  static const double _pinWidth = 64;
  static const double _pinHeight = 70;
  static const double _pinTip = _pinHeight - pinAnchorOffset;
  static const double _labelWidth = 130;

  // createPlayerImage's size (logical pixels), centred on the player.
  static const double _playerSize = 96;

  // Same distances as the mobile map.

  final MapController _mapController = MapController();
  final Completer<void> _mapReady = Completer<void>();

  final LocationsService _locationsService = LocationsService();

  /// Places and quests, kept up to date while the map is open.
  WebMapData? _data;
  bool _contentArrived = false;

  /// No places yet after a while: say so, rather than an empty map.
  Timer? _slowContentTimer;
  bool _contentSlow = false;
  bool _focusDone = false;
  int _pinsRun = 0;
  bool? _lastIsStudent;

  /// Pin art, drawn once per icon and style.
  final Map<String, Uint8List> _pinImages = {};

  List<CampusLocation> _locations = [];

  /// Every quest with a place on the map, including those shown on a
  /// landmark's pin rather than their own.
  List<CampusQuest> _mapQuests = [];
  List<_Pin> _pins = [];

  /// Drives the pulsing rings under pins with a playable quest -- the same
  /// sine pulse as the mobile map (one cycle about every 4.8 seconds).
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4833),
  );

  StreamSubscription<geo.Position>? _positionSubscription;
  geo.Position? _position;
  Uint8List? _playerImage;
  String? _nearPlace;

  bool _isLocating = false;
  String? _locationNotice;
  String? _contentLoadError;

  // Navigation mode.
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
  _FbRouteChoice? _choice;
  double _choicePanelHeight = 0;
  int _choiceFitted = -1;
  double _choiceFittedPanel = 0;
  /// The zoom the route overview was fitted at: where the labels go
  /// depends on how big they are next to the routes.
  double? _choiceLabelZoom;
  Timer? _choiceFitTimer;
  final LayerHitNotifier<int> _routeHits = ValueNotifier(null);

  /// Campus Tours: the planned tour as a flat overview (its path as the
  /// trail, every stop numbered), from choosing a tour until Start or Cancel.
  TourPreview? _tour;
  double _tourPanelHeight = 0;
  int _tourFitted = -1;
  double _tourFittedPanel = 0;
  Timer? _tourFitTimer;
  LatLng? _tourCenterBefore;
  double? _tourZoomBefore;
  bool _tourRequestDone = false;

  /// The tour being played (or paused), and the navigation it started: only
  /// arriving there counts as reaching the tour's stop.
  TourRun? _run;
  WebNavTarget? _tourNav;
  bool _tourBusy = false;
  bool _savedTourAsked = false;

  /// The bike badge stands out while Bike is selected in the route preview,
  /// while cycling, and while walking to a bike rental place first.
  bool get _bikeBadgeWanted => _previewBike || _travelMode == TravelMode.cycling || _bikeTo != null;
  RouteProgress? _progress;
  double? _directMeters;
  bool _routing = false;
  bool _nearby = false;
  bool _arrived = false;

  /// The player moved the map themselves (or opened the route overview);
  /// the camera stops following until "Follow me".
  bool _followPaused = false;
  WebDiscovery? _discovery;
  DateTime _lastReroute = DateTime.fromMillisecondsSinceEpoch(0);

  /// The compass direction at the top of the screen while navigating.
  double _cameraBearing = 0;

  // The trail's animation clock (seconds), ticking only while navigating.
  late final Ticker _trailTicker = createTicker(_onTrailTick);
  final ValueNotifier<double> _trailClock = ValueNotifier<double>(0);
  TrailArt? _trailArt;

  // Smooth camera moves (flutter_map has no fly-to animation of its own).
  late final AnimationController _cameraAnimation = AnimationController(vsync: this)..addListener(_onCameraFrame);
  LatLng _cameraFrom = _umsCenter;
  LatLng _cameraTo = _umsCenter;
  double _zoomFrom = _initialZoom;
  double _zoomTo = _initialZoom;
  double _rotationFrom = 0;
  double _rotationTurn = 0;

  @override
  void initState() {
    super.initState();
    // Admin-drawn walking shortcuts, kept up to date for walking routes.
    CampusPathsService.instance.start();
    // Pin art is drawn at the screen's pixel density, read from the context
    // once the first frame is up.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _startContent();
      _startPlayerTracking();
    });
  }

  @override
  void dispose() {
    _data?.dispose();
    _slowContentTimer?.cancel();
    _wakeLock.release();
    _trailTicker.dispose();
    _trailClock.dispose();
    _choiceFitTimer?.cancel();
    _choice?.selection.dispose();
    _routeHits.dispose();
    _tourFitTimer?.cancel();
    _tour?.dispose();
    // Leaving the map mid-tour pauses it (saved, to resume later).
    _run?.removeListener(_onRunChanged);
    _run?.pause();
    _trailArt?.dispose();
    _cameraAnimation.dispose();
    _pulse.dispose();
    _positionSubscription?.cancel();
    _mapController.dispose();
    super.dispose();
  }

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

  /// Builds the pins for the latest places and quests. Runs again every
  /// time they change; an older run that finishes late is ignored.
  Future<void> _showContent(WebMapContent content) async {
    if (!mounted) return;
    final run = ++_pinsRun;
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    final locations = content.locations;
    final quests = content.mapQuests;

    // Each distinct pin is drawn once and reused.
    Future<Uint8List> pinImage(IconData icon, PinStyle style, [PinBikeBadge bike = PinBikeBadge.none]) async {
      final key = '${icon.codePoint}|${style.name}|${bike.name}';
      return _pinImages[key] ??=
          await createPinImage(icon: icon, style: style, pixelRatio: pixelRatio, bikeBadge: bike);
    }

    final pins = <_Pin>[];
    try {
      // Places: each pin carries the state of the quests that happen there.
      final shownOnLandmark = <String>{};
      for (final location in locations) {
        final here = questsAtLocation(location, quests);
        shownOnLandmark.addAll(here.map((q) => q.id));
        final style = pinStyleForPlace(location, here);
        // Bike rental places (tagged "Bike Rental") get a bike badge.
        final rental = isBikeRental(location);
        pins.add(_Pin(
          point: LatLng(location.latitude, location.longitude),
          name: location.name,
          style: style,
          image: await pinImage(location.categoryInfo.icon, style, rental ? PinBikeBadge.small : PinBikeBadge.none),
          bikeImage: rental ? await pinImage(location.categoryInfo.icon, style, PinBikeBadge.highlighted) : null,
          location: location,
        ));
      }

      // Quests that aren't at any listed place keep their own pin.
      for (final quest in quests.where((q) => !shownOnLandmark.contains(q.id))) {
        final style = pinStyleForStates([quest.state]);
        pins.add(_Pin(
          point: LatLng(quest.latitude, quest.longitude),
          name: quest.name,
          style: style,
          image: await pinImage(questPinIcon(quest.mode), style),
          quest: quest,
        ));
      }
    } catch (error) {
      if (mounted && run == _pinsRun) setState(() => _contentLoadError = tr('Could not draw the map pins. ${friendlyError(error)}', 'Pin peta tidak dapat dilukis. ${friendlyError(error)}'));
      return;
    }

    if (!mounted || run != _pinsRun) return;
    _slowContentTimer?.cancel();
    setState(() {
      _contentArrived = true;
      _contentSlow = false;
      _locations = locations;
      _mapQuests = quests;
      _pins = pins;
      final position = _position;
      if (position != null) _nearPlace = nearPlaceLabel(position.latitude, position.longitude, locations);
    });
    if (pins.any((pin) => pinPulseColor(pin.style) != null)) {
      if (!_pulse.isAnimating) _pulse.repeat();
    } else if (_nav == null) {
      _pulse.stop();
    }

    if (!_focusDone) {
      _focusDone = true;
      await _focusRequestedLocation();
    }
    _maybeOpenRequestedTour();
  }

  /// Centres on [CampusMapWebFallbackScreen.focusLocationId] and opens its card.
  Future<void> _focusRequestedLocation() async {
    final id = widget.focusLocationId;
    if (id == null || !mounted) return;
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
    await _mapReady.future;
    if (!mounted) return;
    _mapController.move(LatLng(location.latitude, location.longitude), 17.5);
    _showLocationCard(location);
  }

  void _onPinTap(_Pin pin) {
    // Choosing a route or looking at a tour: pins don't open cards.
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

      if (!mounted) return;
      _playerImage ??= await createPlayerImage(pixelRatio: MediaQuery.devicePixelRatioOf(context));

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
    if (_nav != null) {
      _updateNavigation(position);
      if (identical(_nav, _tourNav)) _run?.addPosition(RoutePoint(position.latitude, position.longitude));
      _followPlayer();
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

  Future<void> _recenterOnUser() async {
    // While navigating, recenter means "follow me again".
    if (_nav != null && _position != null) {
      setState(() => _followPaused = false);
      _followPlayer(duration: const Duration(milliseconds: 700));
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
      await _mapReady.future;
      if (mounted) _mapController.move(LatLng(position.latitude, position.longitude), 17);
    } catch (error) {
      if (mounted) setState(() => _locationNotice = tr('Could not find your location. ${friendlyError(error)}', 'Lokasi anda tidak dapat ditemui. ${friendlyError(error)}'));
    } finally {
      if (mounted) setState(() => _isLocating = false);
    }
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
    _openRouteChoice(
      _FbRouteChoice(
        target: target,
        position: startPosition,
        selection: RouteSelection(options, prefs.lastMode),
        showCarNote: !prefs.carNoteSeen,
        centerBefore: _mapReady.isCompleted ? _mapController.camera.center : null,
        zoomBefore: _mapReady.isCompleted ? _mapController.camera.zoom : null,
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

  void _openRouteChoice(_FbRouteChoice choice) {
    choice.selection.addListener(_onRouteChoiceChanged);
    setState(() {
      _choice = choice;
      _choiceFitted = -1;
      _choiceLabelZoom = null;
      _choicePanelHeight = 0;
      _previewBike = choice.selection.mode == TravelMode.cycling;
    });
    _prepareTrailArt();
    _startTrailAnimation();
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
    if (cancelled) {
      if (_trailTicker.isActive) _trailTicker.stop();
      final center = choice.centerBefore;
      if (center != null) {
        _animateCamera(
          center: center,
          zoom: choice.zoomBefore ?? _mapController.camera.zoom,
          rotation: 0,
          duration: const Duration(milliseconds: 700),
        );
      }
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
    // Redraws the routes and labels (they're built from the selection).
    setState(() => _previewBike = choice.selection.mode == TravelMode.cycling);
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

  /// North up, every route (or the player and the place while they load)
  /// between the top of the screen and the panel.
  void _fitRouteChoice() {
    final choice = _choice;
    if (choice == null || !mounted || !_mapReady.isCompleted) return;
    final selection = choice.selection;
    _choiceFitted = selection.fitVersion;
    _choiceFittedPanel = _choicePanelHeight;
    final (southWest, northEast) = routeBounds(selection.routes, selection.options.from, selection.options.to);
    // Room above for the labels, which stand on top of their routes.
    final top = MediaQuery.viewPaddingOf(context).top + 56;
    final fitted = CameraFit.bounds(
      bounds: LatLngBounds(LatLng(southWest.lat, southWest.lng), LatLng(northEast.lat, northEast.lng)),
      padding: EdgeInsets.fromLTRB(40, top, 40, _choicePanelHeight + 24),
      maxZoom: 18,
    ).fit(_mapController.camera.withRotation(0));
    // The labels again, placed for this zoom.
    setState(() => _choiceLabelZoom = fitted.zoom);
    _animateCamera(center: fitted.center, zoom: fitted.zoom, rotation: 0, duration: const Duration(milliseconds: 700));
  }

  /// The other route options: grey lines under the trail, tappable.
  List<Widget> _routeChoiceLines() {
    final selection = _choice?.selection;
    if (selection == null) return const [];
    final dark = context.read<ThemeService>().isDarkMode;
    final routes = selection.routes;
    final others = [
      for (var i = 0; i < routes.length; i++)
        if (i != selection.selectedIndex)
          Polyline<int>(
            points: [for (final p in routes[i].points) LatLng(p.lat, p.lng)],
            color: RouteLineColors.line(dark),
            strokeWidth: 6,
            borderColor: RouteLineColors.casing(dark),
            borderStrokeWidth: 2,
            strokeCap: StrokeCap.round,
            strokeJoin: StrokeJoin.round,
            hitValue: i,
          ),
    ];
    if (others.isEmpty) return const [];
    return [
      // Kept out of the semantics tree: as a tap target it would be a button
      // the size of the map, in front of the panel for a screen reader. The
      // route cards are the accessible way to pick a route.
      ExcludeSemantics(
        child: GestureDetector(
          onTap: () {
            final hit = _routeHits.value;
            if (hit != null && hit.hitValues.isNotEmpty) selection.selectRoute(hit.hitValues.first);
          },
          child: PolylineLayer<int>(polylines: others, hitNotifier: _routeHits, minimumHitbox: 16),
        ),
      ),
    ];
  }

  /// "6 min · 450 m" on each route; tapping one picks that route.
  Widget? _routeChoiceLabels() {
    final selection = _choice?.selection;
    if (selection == null || selection.routes.isEmpty) return null;
    final dark = context.read<ThemeService>().isDarkMode;
    final routes = selection.routes;
    final texts = [for (final route in routes) routeSummary(route)];
    final spots = routeLabelSpots(
      routes,
      selectedIndex: selection.selectedIndex,
      sizes: [for (var i = 0; i < routes.length; i++) routeLabelSize(texts[i], selected: i == selection.selectedIndex)],
      // flutter_map's zoom is for 256 px tiles.
      metersPerPixel: metersPerPixel(routes.first.points.first.lat, _choiceLabelZoom ?? _mapController.camera.zoom, tileSize: 256),
      from: selection.options.from,
      to: selection.options.to,
    );
    final order = [
      for (var i = 0; i < routes.length; i++)
        if (i != selection.selectedIndex) i,
      // The chosen route's label last, on top.
      if (selection.selectedIndex < routes.length) selection.selectedIndex,
    ];
    return MarkerLayer(
      markers: [
        for (final i in order)
          Marker(
            point: LatLng(spots[i].at.lat, spots[i].at.lng),
            width: 150,
            height: 40,
            // Stands on its point (or hangs under it), the tail touching the route.
            alignment: spots[i].below ? Alignment.bottomCenter : Alignment.topCenter,
            child: Align(
              alignment: spots[i].below ? Alignment.topCenter : Alignment.bottomCenter,
              child: GestureDetector(
                onTap: () => selection.selectRoute(i),
                child: _RouteLabelBubble(
                  text: texts[i],
                  selected: i == selection.selectedIndex,
                  dark: dark,
                  below: spots[i].below,
                ),
              ),
            ),
          ),
      ],
    );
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
    unawaited(_prepareTrailArt());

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
    _startTrailAnimation();
    // The gold ring under the destination pulses with the pins' rings.
    if (!_pulse.isAnimating) _pulse.repeat();

    setState(() => _routing = false);
    final here = _position ?? position;
    _updateNavigation(here);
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
    _followPlayer(duration: const Duration(milliseconds: 1400));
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
    // The trail starts where the player is, so it shrinks as they walk.
    setState(() {
      _progress = progress;
      _directMeters = direct;
      if (check.nearby) _nearby = true;
      if (check.parkAndWalk) _parkAndWalk = true;
    });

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
  /// With [resetView], the map turns back to north-up around the player.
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
    if (_trailTicker.isActive) _trailTicker.stop();
    _wakeLock.release();
    if (!_pins.any((pin) => pinPulseColor(pin.style) != null)) _pulse.stop();
    if (!mounted) return;
    if (wasNavigating && resetView && _mapReady.isCompleted) {
      final position = _position;
      _animateCamera(
        center: position == null ? _mapController.camera.center : LatLng(position.latitude, position.longitude),
        zoom: 17,
        rotation: 0,
        duration: const Duration(milliseconds: 900),
      );
    }
    setState(() {});
  }

  /// Shows the whole route; "Follow me" resumes following.
  void _showRouteOverview() {
    final nav = _nav;
    final position = _position;
    if (nav == null || position == null || !_mapReady.isCompleted) return;
    setState(() => _followPaused = true);
    final camera = _mapController.camera;
    final fitted = CameraFit.coordinates(
      coordinates: [
        LatLng(position.latitude, position.longitude),
        LatLng(nav.lat, nav.lng),
        ..._trailPoints(),
      ],
      // Room for the banner above and the buttons below.
      padding: const EdgeInsets.fromLTRB(56, 150, 56, 170),
      maxZoom: _followZoom,
    ).fit(camera);
    _animateCamera(
      center: fitted.center,
      zoom: fitted.zoom,
      rotation: camera.rotation,
      duration: const Duration(milliseconds: 900),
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

  /// The part of the route still ahead (the whole route until the first
  /// position update), for the trail.
  List<LatLng> _trailPoints() {
    final choice = _choice;
    if (choice != null) {
      return [for (final p in choice.selection.selected?.points ?? const <RoutePoint>[]) LatLng(p.lat, p.lng)];
    }
    final tour = _tour;
    if (tour != null) return [for (final p in tour.path) LatLng(p.lat, p.lng)];
    final route = _route;
    if (_nav == null || route == null) return const [];
    final points = _progress?.remainingPath ?? route.points;
    return [for (final p in points) LatLng(p.lat, p.lng)];
  }

  Future<void> _prepareTrailArt() async {
    if (_trailArt != null) return;
    final art = await TrailArt.create(MediaQuery.devicePixelRatioOf(context));
    if (!mounted || _trailArt != null) {
      art.dispose();
      return;
    }
    setState(() => _trailArt = art);
  }

  void _startTrailAnimation() {
    if (_trailTicker.isActive) _trailTicker.stop();
    _trailClock.value = 0;
    _trailTicker.start();
  }

  /// About 30 updates a second is plenty for the sliding chevrons and the
  /// glow, and kinder to phone batteries than every frame.
  void _onTrailTick(Duration elapsed) {
    final seconds = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    if ((seconds - _trailClock.value).abs() >= 1 / 30) _trailClock.value = seconds;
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

  /// [CampusMapWebFallbackScreen.tour]: once the places are there.
  void _maybeOpenRequestedTour() {
    // A tour left unfinished, once the places are there.
    if (!_savedTourAsked && _contentArrived) {
      _savedTourAsked = true;
      _loadSavedTour();
    }
    final tour = widget.tour;
    if (tour == null || _tourRequestDone || !_contentArrived || !mounted) return;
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
    if (_nav != null) return;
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
    _tourCenterBefore = _mapReady.isCompleted ? _mapController.camera.center : null;
    _tourZoomBefore = _mapReady.isCompleted ? _mapController.camera.zoom : null;
    preview.addListener(_onTourChanged);
    setState(() {
      _tour = preview;
      _tourFitted = -1;
      _tourPanelHeight = 0;
      _locationNotice = null;
    });
    _prepareTrailArt();
    _startTrailAnimation();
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
    if (cancelled) {
      if (_trailTicker.isActive) _trailTicker.stop();
      final center = _tourCenterBefore;
      if (center != null) {
        _animateCamera(
          center: center,
          zoom: _tourZoomBefore ?? _mapController.camera.zoom,
          rotation: 0,
          duration: const Duration(milliseconds: 700),
        );
      }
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
    // Redraws the stops and the path (they're built from the preview).
    setState(() {});
    _scheduleTourFit();
  }

  void _scheduleTourFit() {
    final preview = _tour;
    if (preview == null || preview.loading || _tourPanelHeight == 0) return;
    if (preview.fitVersion == _tourFitted && (_tourPanelHeight - _tourFittedPanel).abs() < 8) return;
    _tourFitTimer?.cancel();
    _tourFitTimer = Timer(const Duration(milliseconds: 120), _fitTour);
  }

  /// North up: the player, every stop and the path between the top of the
  /// screen and the panel.
  void _fitTour() {
    final preview = _tour;
    if (preview == null || !mounted || !_mapReady.isCompleted) return;
    _tourFitted = preview.fitVersion;
    _tourFittedPanel = _tourPanelHeight;
    final (southWest, northEast) = preview.bounds;
    final fitted = CameraFit.bounds(
      bounds: LatLngBounds(LatLng(southWest.lat, southWest.lng), LatLng(northEast.lat, northEast.lng)),
      padding: EdgeInsets.fromLTRB(40, MediaQuery.viewPaddingOf(context).top + 40, 40, _tourPanelHeight + 24),
      maxZoom: 18,
    ).fit(_mapController.camera.withRotation(0));
    _animateCamera(center: fitted.center, zoom: fitted.zoom, rotation: 0, duration: const Duration(milliseconds: 700));
  }

  // ---------------------------------------------------------------------
  // Camera
  // ---------------------------------------------------------------------

  /// Keeps the player on screen with the way ahead pointing up. The player
  /// sits in the lower part of the screen, so more of the route shows.
  void _followPlayer({Duration duration = const Duration(milliseconds: 600)}) {
    final position = _position;
    if (position == null || _nav == null || _route == null || _followPaused || !_mapReady.isCompleted) return;

    final next = _progress?.next;
    if (next != null) {
      final bearing = DirectionsService.bearingBetween(RoutePoint(position.latitude, position.longitude), next);
      // Small wobbles in the GPS position shouldn't swing the map around.
      if (_angleBetween(bearing, _cameraBearing).abs() > 4) _cameraBearing = bearing;
    }

    // On a bike and in a car: a little further out, the player lower still.
    final zoom = _followZoom + _travelMode.followZoomOffset;
    final height = _mapController.camera.nonRotatedSize.height;
    final metersPerPixel = 156543.03392 * math.cos(position.latitude * math.pi / 180) / math.pow(2, zoom);
    final ahead = height * (0.2 + _travelMode.lookAheadShare) * metersPerPixel;
    final radians = _cameraBearing * math.pi / 180;
    final center = LatLng(
      position.latitude + ahead * math.cos(radians) / 111320,
      position.longitude + ahead * math.sin(radians) / (111320 * math.cos(position.latitude * math.pi / 180)),
    );
    _animateCamera(center: center, zoom: zoom, rotation: -_cameraBearing, duration: duration);
  }

  /// [rotation] is flutter_map's (clockwise degrees); a compass bearing B at
  /// the top of the screen is rotation -B.
  void _animateCamera({
    required LatLng center,
    required double zoom,
    required double rotation,
    required Duration duration,
  }) {
    if (!_mapReady.isCompleted) return;
    final camera = _mapController.camera;
    _cameraFrom = camera.center;
    _cameraTo = center;
    _zoomFrom = camera.zoom;
    _zoomTo = zoom;
    _rotationFrom = camera.rotation;
    _rotationTurn = _angleBetween(rotation, camera.rotation); // the short way round
    _cameraAnimation
      ..duration = duration
      ..forward(from: 0);
  }

  void _onCameraFrame() {
    final t = Curves.easeInOut.transform(_cameraAnimation.value);
    _mapController.moveAndRotate(
      LatLng(
        _cameraFrom.latitude + (_cameraTo.latitude - _cameraFrom.latitude) * t,
        _cameraFrom.longitude + (_cameraTo.longitude - _cameraFrom.longitude) * t,
      ),
      _zoomFrom + (_zoomTo - _zoomFrom) * t,
      _rotationFrom + _rotationTurn * t,
    );
  }

  /// Signed difference a - b in degrees, between -180 and 180.
  static double _angleBetween(double a, double b) => ((a - b + 540) % 360) - 180;

  static const _gestureSources = {
    MapEventSource.dragStart,
    MapEventSource.onDrag,
    MapEventSource.multiFingerGestureStart,
    MapEventSource.onMultiFinger,
    MapEventSource.doubleTap,
    MapEventSource.doubleTapHold,
    MapEventSource.scrollWheel,
    MapEventSource.keyboard,
  };

  /// Moving the map by hand while navigating stops the camera following,
  /// so it doesn't snap back on the next position update.
  void _onMapEvent(MapEvent event) {
    if (_nav == null || _followPaused || !_gestureSources.contains(event.source)) return;
    _cameraAnimation.stop();
    setState(() => _followPaused = true);
  }

  // ---------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------

  /// Raster tiles of a campus style, e.g. mapbox://styles/{owner}/{styleId}.
  static String _tileUrl(String styleUri) {
    final style = styleUri.replaceFirst('mapbox://styles/', '');
    // The web build's own (domain-restricted) token; see MapboxConfig.
    return 'https://api.mapbox.com/styles/v1/$style/tiles/256/{z}/{x}/{y}@2x?access_token=${MapboxConfig.webAccessToken}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final isDark = context.watch<ThemeService>().isDarkMode;
    final styleUri = isDark ? MapboxConfig.campusStyleUriDark : MapboxConfig.campusStyleUri;
    final profile = context.read<AuthService>().userProfile;
    // A profile that loads after the map opened: filter the quests again
    // (student-only quests are hidden from visitors).
    final isStudent = context.select<AuthService, bool>((auth) => auth.userProfile?.userType == UserType.student);
    if (isStudent != _lastIsStudent) {
      _lastIsStudent = isStudent;
      WidgetsBinding.instance.addPostFrameCallback((_) => _data?.refresh());
    }

    final completed = _mapQuests.where((quest) => quest.state == 'completed');
    final completedXp = completed.fold(0, (sum, quest) => sum + quest.xpReward);
    final position = _position;
    final playerImage = _playerImage;

    final nav = _nav;
    final navigating = nav != null;
    // Driving and close: the park-and-walk card instead of the nearby card.
    final showParkCard = navigating && _parkAndWalk && !_routing && _discovery == null;
    final showNearbyCard = navigating && _nearby && !showParkCard && !_routing && _discovery == null;
    final showCard = showNearbyCard || showParkCard;
    final trail = _trailPoints();
    final trailArt = _trailArt;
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
    final routeLabels = _routeChoiceLabels();
    // A tour's numbered stops stand alone: the pins step aside meanwhile.
    final pins = tour == null ? _pins : const <_Pin>[];

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _umsCenter,
              initialZoom: _initialZoom,
              minZoom: 3,
              maxZoom: 20,
              backgroundColor: colors.scaffoldBackground,
              // No rotating by hand: the web map has no compass to turn it
              // back. Navigation turns it, and turns it back afterwards.
              interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
              onMapEvent: _onMapEvent,
              onMapReady: () {
                if (!_mapReady.isCompleted) _mapReady.complete();
              },
            ),
            children: [
              TileLayer(
                key: ValueKey(styleUri),
                urlTemplate: _tileUrl(styleUri),
                tileDimension: 256,
                maxNativeZoom: 22,
              ),
              // Campus shortcuts, drawn like walkways under every route: a
              // green edge, the pale path on it, and stairs as rungs.
              ValueListenableBuilder<ShortcutGraph?>(
                valueListenable: CampusPathsService.instance.graph,
                builder: (context, graph, _) {
                  final shortcuts = [
                    for (final f in shortcutNetworkFeatures(graph))
                      (
                        type: (f['properties']! as Map)['type'],
                        points: [
                          for (final c in (f['geometry']! as Map)['coordinates'] as List)
                            LatLng((c as List)[1] as double, c[0] as double),
                        ],
                      ),
                  ];
                  return PolylineLayer(
                    polylines: [
                      for (final s in shortcuts)
                        Polyline(
                          points: s.points,
                          color: ShortcutArt.edge(isDark).withValues(alpha: ShortcutArt.edgeOpacity(isDark)),
                          strokeWidth: ShortcutArt.edgeWidth,
                          strokeCap: StrokeCap.round,
                          strokeJoin: StrokeJoin.round,
                        ),
                      for (final s in shortcuts)
                        if (s.type == 'stairs')
                          Polyline(
                            points: s.points,
                            color: ShortcutArt.path(isDark),
                            strokeWidth: ShortcutArt.pathWidth,
                            strokeCap: StrokeCap.butt,
                            pattern: StrokePattern.dashed(
                              segments: [for (final d in ShortcutArt.steps) d * ShortcutArt.pathWidth],
                            ),
                          )
                        else
                          Polyline(
                            points: s.points,
                            color: ShortcutArt.path(isDark, covered: s.type == 'covered_walkway'),
                            strokeWidth: ShortcutArt.pathWidth,
                            strokeCap: StrokeCap.round,
                            strokeJoin: StrokeJoin.round,
                          ),
                    ],
                  );
                },
              ),
              // Choosing a route: the other options, grey, under the trail.
              ..._routeChoiceLines(),
              // The glowing trail, under everything else.
              if (trail.length >= 2) ...[
                RepaintBoundary(
                  child: ValueListenableBuilder<double>(
                    valueListenable: _trailClock,
                    builder: (context, seconds, _) =>
                        PolylineLayer(polylines: trailGlowLines(trail, trailGlowOpacity(seconds))),
                  ),
                ),
                PolylineLayer(polylines: trailCoreLines(trail)),
                if (trailArt != null)
                  RepaintBoundary(
                    child: TrailArrowsLayer(
                      points: trail,
                      clock: _trailClock,
                      art: trailArt,
                      speed: (choice?.selection.mode ?? tour?.mode ?? _travelMode).arrowSpeed,
                    ),
                  ),
              ],
              // Pulsing rings on the ground under pins with a playable quest,
              // and the gold glow under the destination.
              MarkerLayer(
                markers: [
                  for (final pin in pins)
                    if (pinPulseColor(pin.style) case final color?)
                      Marker(
                        point: pin.point,
                        width: 60,
                        height: 60,
                        child: IgnorePointer(child: _PulseRing(animation: _pulse, color: color)),
                      ),
                  if (nav != null && !_routing)
                    Marker(
                      point: LatLng(nav.lat, nav.lng),
                      width: 100,
                      height: 100,
                      child: IgnorePointer(child: _TargetRings(animation: _pulse)),
                    ),
                ],
              ),
              MarkerLayer(
                // Pins and names stay upright when navigation turns the map.
                rotate: true,
                markers: [
                  for (final pin in pins)
                    Marker(
                      point: pin.point,
                      // Centred on the pin's tip, with room for the name below.
                      width: _labelWidth,
                      height: _pinTip * 2,
                      child: _PinMarker(
                        pin: pin,
                        // Bike rental pins stand out while a bike is in play.
                        image: _bikeBadgeWanted ? (pin.bikeImage ?? pin.image) : pin.image,
                        isDark: isDark,
                        onTap: () => _onPinTap(pin),
                      ),
                    ),
                ],
              ),
              // Where each shortcut on the route starts (the chosen option,
              // or the part still ahead while navigating): above the pins (a
              // shortcut often starts right by a place), under the player.
              if (trail.length >= 2)
                MarkerLayer(
                  rotate: true,
                  markers: [
                    for (final start in shortcutStarts(
                      choice != null ? choice.selection.selected : _route,
                      fromIndex: choice != null ? 0 : (_progress?.nextIndex ?? 0),
                    ))
                      Marker(
                        point: LatLng(start.at.lat, start.at.lng),
                        width: 28,
                        height: 28,
                        child: IgnorePointer(child: ShortcutBadge(stairs: start.stairs, dark: isDark)),
                      ),
                  ],
                ),
              // A tour: a numbered coin on each stop, the first on top.
              if (tour != null)
                MarkerLayer(
                  rotate: true,
                  markers: [
                    for (final m in tour.markers.reversed)
                      Marker(
                        point: LatLng(m.at.lat, m.at.lng),
                        width: 40,
                        height: 40,
                        child: IgnorePointer(
                          child: Center(
                            child: GameCoin(
                              icon: tourMarkerIcon(m.kind),
                              text: tourMarkerIcon(m.kind) == null ? m.label : null,
                              gem: AppColors.brandGreen,
                              size: 32,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              if (position != null && playerImage != null)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: LatLng(position.latitude, position.longitude),
                      width: _playerSize,
                      height: _playerSize,
                      child: IgnorePointer(
                        // The arrow turns to face the way the player walks
                        // (north while standing still; along the route
                        // while navigating). It turns with the map.
                        child: Transform.rotate(
                          angle: _playerHeading(position) * math.pi / 180,
                          child: Image.memory(
                            playerImage,
                            width: _playerSize,
                            height: _playerSize,
                            fit: BoxFit.contain,
                            gaplessPlayback: true,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ?routeLabels,
              Align(
                alignment: Alignment.bottomCenter,
                child: _MapAttribution(colors: colors),
              ),
            ],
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
                            child: _mapQuests.isEmpty
                                ? null
                                : FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.topRight,
                                    child: ExplorationProgressCard(
                                      colors: colors,
                                      completed: completed.length,
                                      total: _mapQuests.length,
                                      xp: completedXp,
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                    if (_contentLoadError != null || _contentSlow || _locationNotice != null) ...[
                      const SizedBox(height: 8),
                      MapInfoBanner(
                        colors: colors,
                        message: _contentLoadError ??
                            (_contentSlow
                                ? tr('Still loading the campus places. Check your internet connection.', 'Tempat kampus masih dimuatkan. Semak sambungan internet anda.')
                                : _locationNotice!),
                      ),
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
            if (navigating)
              Positioned(
                right: 16,
                bottom: bottomGap + 64,
                child: FloatingActionButton(
                  heroTag: 'umsquest_route_overview',
                  mini: true,
                  backgroundColor: colors.cardBackground,
                  foregroundColor: AppColors.brandGreen,
                  onPressed: _showRouteOverview,
                  tooltip: tr('See the whole route', 'Lihat seluruh laluan'),
                  child: const AppIcon(Icons.alt_route_rounded),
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
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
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
                        final location? => questsAtLocation(location, _mapQuests),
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
          if (nav != null && showNearbyCard)
            Positioned(
              left: 12,
              right: 12,
              bottom: 16,
              child: SafeArea(top: false, child: _buildNearbyCard(nav)),
            ),

          // Driving and close: park, then walk the last part.
          if (nav != null && showParkCard)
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
              child: Align(
                alignment: Alignment.bottomCenter,
                // Wide windows: a panel of phone width, centred.
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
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
            ),

          // Arrived: the celebration.
          if (_discovery != null) Positioned.fill(child: _buildDiscovery(_discovery!)),
        ],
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

  Widget _buildNearbyCard(WebNavTarget nav) =>
      buildWebNearbyCard(nav, directMeters: _directMeters, onPressed: () => _openTargetCard(nav));

  Widget _buildDiscovery(WebDiscovery discovery) => buildWebDiscoveryOverlay(
        discovery,
        tourRun: _tourStopOf(discovery),
        onDoQuest: () {
          _endNavigation();
          _doTourQuest();
        },
        onPrimary: () {
          _endNavigation();
          _openTargetCard(discovery.target);
        },
        onContinue: _endNavigation,
        // At the bike rental place: cycle on to where the player was going.
        bikeOnTo: _bikeTo,
        onBikeOn: () {
          final to = _bikeTo;
          if (to != null) _startNavigation(to, mode: TravelMode.cycling);
        },
      );
}

/// One pin on the map: a place (with its quests) or a quest of its own.
class _Pin {
  const _Pin({
    required this.point,
    required this.name,
    required this.style,
    required this.image,
    this.bikeImage,
    this.location,
    this.quest,
  });

  final LatLng point;
  final String name;
  final PinStyle style;
  final Uint8List image;

  /// Bike rental places: the pin art with the highlighted bike badge.
  final Uint8List? bikeImage;
  final CampusLocation? location;
  final CampusQuest? quest;
}

/// The pin image with its tip on the box's centre (the exact coordinate),
/// and the place's name underneath, like the mobile map's pins.
class _PinMarker extends StatelessWidget {
  const _PinMarker({required this.pin, required this.image, required this.isDark, required this.onTap});

  final _Pin pin;
  final Uint8List image;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const left = (_CampusMapWebFallbackScreenState._labelWidth - _CampusMapWebFallbackScreenState._pinWidth) / 2;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: left,
          top: 0,
          child: GestureDetector(
            onTap: onTap,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: Image.memory(
                image,
                width: _CampusMapWebFallbackScreenState._pinWidth,
                height: _CampusMapWebFallbackScreenState._pinHeight,
                fit: BoxFit.contain,
                gaplessPlayback: true,
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: _CampusMapWebFallbackScreenState._pinTip + 6,
          child: IgnorePointer(child: _PinLabel(text: pin.name, isDark: isDark)),
        ),
      ],
    );
  }
}

/// The place name under a pin, with a halo so it reads on any map colour
/// (same colours as the mobile map's pin labels).
class _PinLabel extends StatelessWidget {
  const _PinLabel({required this.text, required this.isDark});

  final String text;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    const base = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, height: 1.15);
    final halo = isDark ? const Color(0xFF10201A) : Colors.white;
    final fill = isDark ? Colors.white : const Color(0xFF0F4D38);
    Text label(TextStyle style) =>
        Text(text, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: style);
    return Stack(
      children: [
        label(base.copyWith(
          foreground: Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..strokeJoin = StrokeJoin.round
            ..color = halo,
        )),
        label(base.copyWith(color: fill)),
      ],
    );
  }
}

/// The soft ring that pulses on the ground under quest pins.
class _PulseRing extends StatelessWidget {
  const _PulseRing({required this.animation, required this.color});

  final Animation<double> animation;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final scale = (math.sin(animation.value * 2 * math.pi) + 1) / 2; // 0..1
        final radius = 16 + scale * 12; // grows/shrinks between 16 and 28
        final opacity = 0.35 - scale * 0.2; // fades out as it grows
        return Center(
          child: Container(
            width: radius * 2,
            height: radius * 2,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: opacity)),
          ),
        );
      },
    );
  }
}

/// Under the destination pin: a soft golden glow with a pulsing gold ring
/// on top (the mobile map's destination rings).
class _TargetRings extends StatelessWidget {
  const _TargetRings({required this.animation});

  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: 92,
          height: 92,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                const Color(0xFFFFD45C).withValues(alpha: 0.5),
                const Color(0xFFFFD45C).withValues(alpha: 0.25),
                const Color(0xFFFFD45C).withValues(alpha: 0),
              ],
              stops: const [0, 0.55, 1],
            ),
          ),
        ),
        AnimatedBuilder(
          animation: animation,
          builder: (context, _) {
            final scale = (math.sin(animation.value * 2 * math.pi) + 1) / 2; // 0..1
            final radius = 16 + scale * 12;
            final opacity = 0.35 - scale * 0.2;
            return Container(
              width: radius * 2,
              height: radius * 2,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFFFFC83D).withValues(alpha: opacity),
                border: Border.all(color: const Color(0xFFF2B705), width: 2.5),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// Credit for the map tiles, required by Mapbox's terms.
class _MapAttribution extends StatelessWidget {
  const _MapAttribution({required this.colors});

  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => openInNewTab('https://www.mapbox.com/about/maps/'),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          margin: const EdgeInsets.only(bottom: 4),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: colors.cardBackground.withValues(alpha: 0.8),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text('© Mapbox © OpenStreetMap', style: TextStyle(fontSize: 10, color: colors.textSecondary)),
        ),
      ),
    );
  }
}

/// The open route selection: where to, from where, and the options.
class _FbRouteChoice {
  _FbRouteChoice({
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
  final LatLng? centerBefore;
  final double? zoomBefore;
  final BikeRentalOffer? bikeRental;
}

/// The "6 min · 450 m" bubble on a route (the same look as the GL map's
/// label art): trail green for the chosen route, a plain card otherwise.
class _RouteLabelBubble extends StatelessWidget {
  const _RouteLabelBubble({required this.text, required this.selected, required this.dark, this.below = false});

  final String text;
  final bool selected;
  final bool dark;

  /// Hangs under its point: the tail on top, pointing up.
  final bool below;

  @override
  Widget build(BuildContext context) {
    final background = selected ? const Color(0xFF0B6B49) : (dark ? const Color(0xFF1B2C25) : Colors.white);
    final border = selected ? const Color(0xFF2BC07E) : (dark ? const Color(0xFF3B4F47) : const Color(0xFFCBD5E1));
    final foreground = selected ? Colors.white : (dark ? const Color(0xFFEFF7F2) : const Color(0xFF1F2937));
    final tail = CustomPaint(size: const Size(12, 6), painter: _BubbleTail(background, up: below));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (below) tail,
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: border, width: 1.2),
            boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 3, offset: Offset(0, 1))],
          ),
          child: Text(
            text,
            maxLines: 1,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.1,
              fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
              color: foreground,
            ),
          ),
        ),
        if (!below) tail,
      ],
    );
  }
}

class _BubbleTail extends CustomPainter {
  const _BubbleTail(this.color, {this.up = false});

  final Color color;
  final bool up;

  @override
  void paint(Canvas canvas, Size size) {
    final path = up
        ? (ui.Path()
          ..moveTo(0, size.height)
          ..lineTo(size.width / 2, 0)
          ..lineTo(size.width, size.height)
          ..close())
        : (ui.Path()
          ..moveTo(0, 0)
          ..lineTo(size.width / 2, size.height)
          ..lineTo(size.width, 0)
          ..close());
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_BubbleTail old) => old.color != color || old.up != up;
}
