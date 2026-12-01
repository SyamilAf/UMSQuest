import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart' as geo;
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../config/mapbox_config.dart';
import '../map/map_pin_rules.dart';
import '../map/web_links.dart';
import '../models/campus_location.dart';
import '../models/campus_quest.dart';
import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../services/locations_service.dart';
import '../services/quest_progress_service.dart';
import '../services/quests_service.dart';
import '../services/theme_service.dart';
import '../theme/app_colors.dart';
import '../widgets/location_info_card.dart';
import '../widgets/map_marker_art.dart';
import '../widgets/map_overlays.dart';
import '../widgets/navigation_overlays.dart';
import '../widgets/quest_info_card.dart';

/// The campus map in the web build (the Android/iOS app keeps the Mapbox
/// CampusMapScreen). Opened through openCampusMap(), never directly.
///
/// The same campus Mapbox styles are shown as raster tiles through
/// flutter_map, with the same pins (map_marker_art.dart), the same pin
/// rules (map_pin_rules.dart) and the same LocationInfoCard/QuestInfoCard.
/// "Navigate" opens Google Maps walking directions in a new tab instead of
/// the app's 2.5D navigation, which is mobile-only.
class CampusMapWebScreen extends StatefulWidget {
  const CampusMapWebScreen({super.key, this.focusLocationId});

  /// Opens with the map centred on this location and its info card shown
  /// (e.g. from a "New location" notification).
  final String? focusLocationId;

  @override
  State<CampusMapWebScreen> createState() => _CampusMapWebScreenState();
}

class _CampusMapWebScreenState extends State<CampusMapWebScreen> with SingleTickerProviderStateMixin {
  // Universiti Malaysia Sabah, Kota Kinabalu campus (same view as mobile).
  static const LatLng _umsCenter = LatLng(6.0358, 116.1225);
  static const double _initialZoom = 15.5;

  // The size createPinImage draws a pin at (logical pixels); its tip sits
  // pinAnchorOffset above the bottom of the image.
  static const double _pinWidth = 64;
  static const double _pinHeight = 70;
  static const double _pinTip = _pinHeight - pinAnchorOffset;
  static const double _labelWidth = 130;

  // createPlayerImage's size (logical pixels), centred on the player.
  static const double _playerSize = 96;

  final MapController _mapController = MapController();
  final Completer<void> _mapReady = Completer<void>();

  final LocationsService _locationsService = LocationsService();
  final QuestsService _questsService = QuestsService();
  final QuestProgressService _progressService = QuestProgressService();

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

  @override
  void initState() {
    super.initState();
    // Pin art is drawn at the screen's pixel density, read from the context
    // once the first frame is up.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadPins();
      _startPlayerTracking();
    });
  }

  @override
  void dispose() {
    _pulse.dispose();
    _positionSubscription?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------
  // Pins
  // ---------------------------------------------------------------------

  Future<void> _loadPins() async {
    // Read everything that needs the context before the first await.
    final auth = context.read<AuthService>();
    final userId = auth.currentUser?.uid;
    final isStudent = auth.userProfile?.userType == UserType.student;
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);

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
      // Student-only quests hidden from visitors, and quests with no place
      // left off -- the same rules as the mobile map.
      quests = questsForMap(quests, isStudent: isStudent);
    } catch (error) {
      if (mounted) setState(() => _contentLoadError = 'Could not load campus quests: $error');
    }

    // Each distinct pin is drawn once and reused.
    final images = <String, Uint8List>{};
    Future<Uint8List> pinImage(IconData icon, PinStyle style) async {
      final key = '${icon.codePoint}|${style.name}';
      return images[key] ??= await createPinImage(icon: icon, style: style, pixelRatio: pixelRatio);
    }

    final pins = <_Pin>[];

    // Places: each pin carries the state of the quests that happen there.
    final shownOnLandmark = <String>{};
    for (final location in locations) {
      final here = questsAtLocation(location, quests);
      shownOnLandmark.addAll(here.map((q) => q.id));
      final style = pinStyleForStates(here.map((q) => q.state));
      pins.add(_Pin(
        point: LatLng(location.latitude, location.longitude),
        name: location.name,
        style: style,
        image: await pinImage(location.categoryInfo.icon, style),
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

    if (!mounted) return;
    setState(() {
      _locations = locations;
      _mapQuests = quests;
      _pins = pins;
      final position = _position;
      if (position != null) _nearPlace = nearPlaceLabel(position.latitude, position.longitude, locations);
    });
    if (pins.any((pin) => pinPulseColor(pin.style) != null)) _pulse.repeat();

    await _focusRequestedLocation();
  }

  /// Centres on [CampusMapWebScreen.focusLocationId] and opens its card.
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
        const SnackBar(content: Text('That location is no longer on the map.')),
      );
      return;
    }
    await _mapReady.future;
    if (!mounted) return;
    _mapController.move(LatLng(location.latitude, location.longitude), 17.5);
    _showLocationCard(location);
  }

  void _onPinTap(_Pin pin) {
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
          openWalkingDirections(location.latitude, location.longitude);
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
        onNavigate: quest.hasMapPosition
            ? () {
                Navigator.of(sheetContext).pop();
                openWalkingDirections(quest.latitude, quest.longitude);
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
            _locationNotice = 'Location is blocked for this site. You can still explore the map; to see '
                'where you are, allow location for this site in your browser settings.';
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

      await _positionSubscription?.cancel();
      _positionSubscription = geo.Geolocator.getPositionStream(
        locationSettings: const geo.LocationSettings(
          accuracy: geo.LocationAccuracy.high,
          distanceFilter: 3, // metres -- avoids redundant updates while standing still
        ),
      ).listen(_handlePosition, onError: (Object _) {});
    } catch (error) {
      if (mounted) setState(() => _locationNotice = 'Could not enable your location: $error');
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
  }

  Future<void> _recenterOnUser() async {
    setState(() {
      _isLocating = true;
      _locationNotice = null;
    });

    try {
      final granted = await _ensureLocationPermission();
      if (!granted) {
        if (mounted) {
          setState(() {
            _locationNotice = 'Allow location for this site in your browser settings to recenter on your position.';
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
      if (mounted) setState(() => _locationNotice = 'Could not find your location: $error');
    } finally {
      if (mounted) setState(() => _isLocating = false);
    }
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

    final completed = _mapQuests.where((quest) => quest.state == 'completed');
    final completedXp = completed.fold(0, (sum, quest) => sum + quest.xpReward);
    final position = _position;
    final playerImage = _playerImage;

    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _umsCenter,
              initialZoom: _initialZoom,
              minZoom: 3,
              maxZoom: 20,
              backgroundColor: colors.scaffoldBackground,
              // No rotation: the web map has no compass to turn it back.
              interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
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
              // Pulsing rings on the ground under pins with a playable quest.
              MarkerLayer(
                markers: [
                  for (final pin in _pins)
                    if (pinPulseColor(pin.style) case final color?)
                      Marker(
                        point: pin.point,
                        width: 60,
                        height: 60,
                        child: IgnorePointer(child: _PulseRing(animation: _pulse, color: color)),
                      ),
                ],
              ),
              MarkerLayer(
                markers: [
                  for (final pin in _pins)
                    Marker(
                      point: pin.point,
                      // Centred on the pin's tip, with room for the name below.
                      width: _labelWidth,
                      height: _pinTip * 2,
                      child: _PinMarker(
                        pin: pin,
                        isDark: isDark,
                        onTap: () => _onPinTap(pin),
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
                        // (north while standing still).
                        child: Transform.rotate(
                          angle: (position.heading.isNaN ? 0.0 : position.heading) * math.pi / 180,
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
              Align(
                alignment: Alignment.bottomCenter,
                child: _MapAttribution(colors: colors),
              ),
            ],
          ),

          if (_locationNotice != null || _contentLoadError != null)
            Positioned(
              top: 16,
              left: 16,
              right: 16,
              child: SafeArea(
                child: MapInfoBanner(colors: colors, message: _contentLoadError ?? _locationNotice!),
              ),
            ),

          // Only shown when the map was pushed on top of another screen.
          if (Navigator.of(context).canPop())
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

          if (_mapQuests.isNotEmpty)
            Positioned(
              right: 16,
              top: 16,
              child: SafeArea(
                child: ExplorationProgressCard(
                  colors: colors,
                  completed: completed.length,
                  total: _mapQuests.length,
                  xp: completedXp,
                ),
              ),
            ),

          if (_nearPlace != null && profile != null)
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

          Positioned(
            right: 16,
            bottom: 32,
            child: FloatingActionButton(
              heroTag: 'umsquest_recenter',
              backgroundColor: colors.cardBackground,
              foregroundColor: AppColors.brandGreen,
              onPressed: _isLocating ? null : _recenterOnUser,
              tooltip: 'My location',
              child: _isLocating
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.my_location),
            ),
          ),
        ],
      ),
    );
  }
}

/// One pin on the map: a place (with its quests) or a quest of its own.
class _Pin {
  const _Pin({
    required this.point,
    required this.name,
    required this.style,
    required this.image,
    this.location,
    this.quest,
  });

  final LatLng point;
  final String name;
  final PinStyle style;
  final Uint8List image;
  final CampusLocation? location;
  final CampusQuest? quest;
}

/// The pin image with its tip on the box's centre (the exact coordinate),
/// and the place's name underneath, like the mobile map's pins.
class _PinMarker extends StatelessWidget {
  const _PinMarker({required this.pin, required this.isDark, required this.onTap});

  final _Pin pin;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const left = (_CampusMapWebScreenState._labelWidth - _CampusMapWebScreenState._pinWidth) / 2;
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
                pin.image,
                width: _CampusMapWebScreenState._pinWidth,
                height: _CampusMapWebScreenState._pinHeight,
                fit: BoxFit.contain,
                gaplessPlayback: true,
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: _CampusMapWebScreenState._pinTip + 6,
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
