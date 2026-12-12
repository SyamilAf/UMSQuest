import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../map/open_campus_map.dart';
import '../models/campus_location.dart';
import '../models/campus_tour.dart';
import '../models/localized_text.dart';
import '../services/auth_service.dart';
import '../services/locations_service.dart';
import '../services/tour_preview.dart';
import '../services/tours_service.dart';
import '../theme/app_colors.dart';
import '../utils/friendly_error.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_layout.dart';
import '../widgets/campus_artwork.dart';
import '../widgets/campus_theme.dart';
import '../widgets/game_button.dart';
import '../widgets/game_card.dart';
import '../widgets/game_entrance.dart';
import '../widgets/game_header.dart';
import '../widgets/game_stat_tile.dart';
import '../widgets/tour_builder_sheet.dart';
import '../widgets/tour_run_overlays.dart';
import '../widgets/travel_mode_look.dart';

/// Campus Tours: "Build my tour" (the screen's hero), then the curated tours
/// from the admin portal. Choosing either shows the tour on the map: from
/// the dashboard this opens the map; from the map ([forMap]) it goes back
/// to it with the choice.
class ToursScreen extends StatefulWidget {
  const ToursScreen({super.key, this.forMap = false, @visibleForTesting this.debugData});

  /// Opened from the map's Tours button: pop with the [TourSetup].
  final bool forMap;

  /// Tests: shown instead of what Firestore and the device hold.
  final ({List<CampusTour> tours, List<CampusLocation> locations, TourRun? saved})? debugData;

  @override
  State<ToursScreen> createState() => _ToursScreenState();
}

class _ToursScreenState extends State<ToursScreen> {
  List<CampusTour>? _tours;
  List<CampusLocation>? _locations;
  String? _error;
  final Set<Object> _played = {};

  /// A tour this player paused (or left unfinished).
  TourRun? _saved;

  @override
  void initState() {
    super.initState();
    _load();
    _loadSaved();
  }

  Future<void> _loadSaved() async {
    if (widget.debugData case final data?) {
      setState(() => _saved = data.saved);
      return;
    }
    final run = await TourRunStore.load(context.read<AuthService>().currentUser?.uid);
    if (mounted) setState(() => _saved = run);
  }

  /// Ends the paused tour (it won't count as finished).
  void _endSaved() {
    _saved?.abandon();
    setState(() => _saved = null);
  }

  Future<void> _load({bool refresh = false}) async {
    if (widget.debugData case final data?) {
      setState(() {
        _tours = data.tours;
        _locations = data.locations;
      });
      return;
    }
    setState(() => _error = null);
    try {
      final results = await Future.wait([
        LocationsService().fetchAllLocations(),
        ToursService.instance.fetchTours(refresh: refresh),
      ]);
      if (!mounted) return;
      setState(() {
        _locations = results[0] as List<CampusLocation>;
        _tours = results[1] as List<CampusTour>;
      });
    } catch (error) {
      debugPrint('Tours could not load: $error');
      if (mounted) setState(() => _error = friendlyError(error));
    }
  }

  /// Highlights the app can use (published, picked for tours).
  Set<String> get _highlightIds => {
        for (final l in _locations ?? const <CampusLocation>[])
          if (l.isVisibleToPlayers && l.touristHighlight) l.id,
      };

  Future<void> _choose(TourSetup setup) async {
    if (widget.forMap) {
      Navigator.of(context).pop(setup);
      return;
    }
    await openCampusMap(context, tour: setup);
    // Back from the map: the tour may be paused, finished or ended.
    if (mounted) _loadSaved();
  }

  Future<void> _build() async {
    final setup = await showTourBuilderSheet(context);
    if (setup != null && mounted) await _choose(setup);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final locationsLoaded = _locations != null;
    final highlights = _highlightIds;
    final tours = [
      for (final t in _tours ?? const <CampusTour>[])
        if (t.stopIds.any(highlights.contains)) t,
    ];
    final padding = AppLayout.pagePadding(context);

    return Scaffold(
      backgroundColor: colors.scaffoldBackground,
      body: Column(
        children: [
          GameHeader(
            title: tr('Campus Tours', 'Lawatan Kampus'),
            subtitle: tr('The best of UMS, planned around your time', 'Yang terbaik di UMS, dirancang mengikut masa anda'),
            onBack: () => Navigator.of(context).pop(),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _load(refresh: true),
              child: ListView(
                padding: EdgeInsets.fromLTRB(padding, 20, padding, 32),
                children: [
                  ResponsivePage(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_saved case final saved?) ...[
                          _ResumeCard(
                            run: saved,
                            locations: _locations ?? const [],
                            onResume: () => _choose(const TourSetup.resume()),
                            onEnd: _endSaved,
                          ),
                          const SizedBox(height: 16),
                        ],
                        _BuildHero(
                          // Until the places load, and when none are picked for tours.
                          ready: locationsLoaded && highlights.isNotEmpty,
                          loaded: locationsLoaded || _error != null,
                          played: _played,
                          onBuild: _build,
                        ),
                        const SizedBox(height: 28),
                        Text(
                          tr('Curated tours', 'Lawatan pilihan'),
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: colors.textPrimary),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tr('Picked by the UMS team. We put the stops in order from where you are.', 'Dipilih oleh pasukan UMS. Kami menyusun hentian dari lokasi anda.'),
                          style: TextStyle(fontSize: 13, height: 1.35, color: colors.textSecondary),
                        ),
                        const SizedBox(height: 12),
                        if (_error != null)
                          _CalmNote(
                            colors: colors,
                            icon: Icons.cloud_off_rounded,
                            text: tr('Couldn’t load the tours. $_error', 'Lawatan tidak dapat dimuatkan. $_error'),
                            action: GameButton.compact(label: tr('Try again', 'Cuba lagi'), onPressed: () => _load(refresh: true)),
                          )
                        else if (_tours == null || !locationsLoaded)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 24),
                            child: Center(child: CircularProgressIndicator()),
                          )
                        else if (tours.isEmpty)
                          _CalmNote(
                            colors: colors,
                            icon: Icons.map_rounded,
                            text: tr('No curated tours yet. Build your own above.', 'Belum ada lawatan pilihan. Bina lawatan anda sendiri di atas.'),
                          )
                        else
                          for (var i = 0; i < tours.length; i++) ...[
                            if (i > 0) const SizedBox(height: 12),
                            GameEntrance(
                              index: i + 1,
                              id: tours[i].id,
                              played: _played,
                              child: _TourCard(
                                tour: tours[i],
                                stops: tours[i].stopIds.where(highlights.contains).length,
                                onTap: () => _choose(TourSetup.curated(tours[i])),
                              ),
                            ),
                          ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A paused tour: how far it got, Resume or End (Level 2, under no hero
/// of its own: Build my tour stays the screen's hero).
class _ResumeCard extends StatelessWidget {
  const _ResumeCard({required this.run, required this.locations, required this.onResume, required this.onEnd});

  final TourRun run;
  final List<CampusLocation> locations;
  final VoidCallback onResume;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final done = tr('${run.stopsDone} of ${run.stopCount} stops done', '${run.stopsDone} daripada ${run.stopCount} hentian selesai');
    final where = run.atStop
        ? tr('At ${tourTargetName(run.current, locations)}', 'Di ${tourTargetName(run.current, locations)}')
        : tr('Next: ${tourTargetName(run.current, locations)}', 'Seterusnya: ${tourTargetName(run.current, locations)}');
    return GameCard(
      accent: AppColors.brandGreen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              GameCoin(icon: Icons.pause_rounded, gem: AppColors.brandGreen, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Paused tour', 'Lawatan dijeda'),
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: colors.accentText),
                    ),
                    Text(
                      run.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, height: 1.2, color: colors.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text('$done · $where', style: TextStyle(fontSize: 13, height: 1.35, color: colors.textSecondary)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Side by side when they fit; stacked on a narrow phone with
          // large text, so no label breaks inside a word.
          LayoutBuilder(builder: (context, constraints) {
            final resume = GameButton(label: tr('Resume', 'Sambung'), icon: Icons.play_arrow_rounded, onPressed: onResume);
            final end = GameButton.secondary(label: tr('End tour', 'Tamatkan'), onPressed: onEnd);
            if (constraints.maxWidth / MediaQuery.textScalerOf(context).scale(1) < 300) {
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [resume, const SizedBox(height: 8), end]);
            }
            return Row(children: [Expanded(child: resume), const SizedBox(width: 8), Expanded(child: end)]);
          }),
        ],
      ),
    );
  }
}

/// The screen's one hero: build your own tour.
class _BuildHero extends StatelessWidget {
  const _BuildHero({required this.ready, required this.loaded, required this.played, required this.onBuild});

  final bool ready;
  final bool loaded;
  final Set<Object> played;
  final VoidCallback onBuild;

  @override
  Widget build(BuildContext context) {
    final white = Colors.white.withValues(alpha: 0.88);
    return GameCard.hero(
      played: played,
      child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
                    ),
                    child: const AppIcon(Icons.route_rounded, color: Colors.white, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      tr('Your own tour', 'Lawatan anda sendiri'),
                      style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900, height: 1.15),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                !loaded || ready
                    ? tr(
                        'Tell us how long you have and what you like. We’ll choose the stops and the best order from where you are.',
                        'Beritahu kami berapa lama masa anda dan apa yang anda minati. Kami akan memilih hentian dan susunan terbaik dari lokasi anda.',
                      )
                    : tr('Tours open once the UMS team picks the campus highlights.', 'Lawatan dibuka sebaik sahaja pasukan UMS memilih tarikan kampus.'),
                style: TextStyle(color: white, fontSize: 13.5, height: 1.4, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 16),
              GameButton.hero(
                label: tr('Build my tour', 'Bina lawatan saya'),
                icon: Icons.route_rounded,
                onPressed: ready ? onBuild : null,
                loading: !loaded,
              ),
            ],
      ),
    );
  }
}

/// A curated tour: its cover photo (or theme artwork), name, description,
/// how many stops and how to get around.
class _TourCard extends StatelessWidget {
  const _TourCard({required this.tour, required this.stops, required this.onTap});

  final CampusTour tour;
  final int stops;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final description = tour.description;
    final thumb = AppLayout.isCompact(context) ? 76.0 : 92.0;
    return GameCard(
      accent: campusThemeStyle(tour.campusTheme).gradient.first,
      padding: const EdgeInsets.all(12),
      onTap: onTap,
      semanticLabel: '${tour.name}. ${stops == 1 ? tr('1 stop', '1 hentian') : tr('$stops stops', '$stops hentian')}, ${tour.travelMode.label}',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              width: thumb,
              height: thumb,
              child: CampusArtwork(
                theme: tour.campusTheme,
                seed: CampusArtwork.seedOf(tour.id),
                photo: tour.coverThumbBytes,
                iconSize: 30,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tour.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, height: 1.2, color: colors.textPrimary),
                ),
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, height: 1.35, color: colors.textSecondary),
                  ),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _Pill(icon: Icons.flag_rounded, text: stops == 1 ? tr('1 stop', '1 hentian') : tr('$stops stops', '$stops hentian'), colors: colors),
                    _Pill(icon: tour.travelMode.icon, text: tour.travelMode.label, colors: colors),
                    _Pill(icon: tour.themeIcon, text: tour.themeLabel, colors: colors),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.text, required this.colors});

  final IconData icon;
  final String text;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: colors.cardBackgroundSubtle, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(icon, size: 14, color: colors.accentText),
          const SizedBox(width: 4),
          Flexible(
            child: Text(text, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: colors.textPrimary)),
          ),
        ],
      ),
    );
  }
}

/// A calm line for an empty or failed list (Level 3).
class _CalmNote extends StatelessWidget {
  const _CalmNote({required this.colors, required this.icon, required this.text, this.action});

  final AppColors colors;
  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return GameCard.calm(
      child: Row(
        children: [
          AppIcon(icon, size: 22, color: colors.textSecondary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, style: TextStyle(fontSize: 13.5, height: 1.35, color: colors.textPrimary)),
          ),
          if (action != null) ...[const SizedBox(width: 8), action!],
        ],
      ),
    );
  }
}
