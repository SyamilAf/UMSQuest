import 'package:flutter/material.dart';

import 'package:flutter/rendering.dart';

import '../services/directions_service.dart';
import '../services/route_selection.dart';
import '../services/travel_mode_prefs.dart';
import '../theme/app_colors.dart';
import 'travel_mode_look.dart';
import 'app_icon.dart';
import '../models/localized_text.dart';

export '../services/route_selection.dart';
export 'travel_mode_look.dart';

/// A bike rental place to show under Bike in the route preview.
class BikeRentalOffer {
  const BikeRentalOffer({required this.name, required this.metersFromYou, this.onGoThereFirst});

  final String name;
  final double metersFromYou;

  /// Walk to the rental place first. Null: just the "Need a bike?" hint.
  final VoidCallback? onGoThereFirst;
}

/// The route-selection step after "Navigate", shown at the bottom of the
/// map (not as a sheet, so the routes drawn above it can be tapped): Walk /
/// Bike / Car with their times, a card for each route option, then Start.
/// Shared by the phone map and the web maps; [selection] is shared with the
/// map, so a card tap and a tap on a route line agree.
///
/// [onStart] (and the rental's "Go there first") run straight from the tap,
/// so the web map can keep the screen awake: browsers only allow that from a
/// tap. The chosen mode is remembered for next time. [onHeightChanged]
/// reports the panel's height, so the map can keep the routes above it.
class RoutePreviewPanel extends StatefulWidget {
  const RoutePreviewPanel({
    super.key,
    required this.selection,
    required this.destinationName,
    required this.destinationIcon,
    required this.showCarNote,
    required this.onStart,
    required this.onCancel,
    required this.onRetry,
    this.bikeRental,
    this.onHeightChanged,
  });

  final RouteSelection selection;
  final String destinationName;
  final IconData destinationIcon;

  /// The one-time "don't use your phone while driving" note.
  final bool showCarNote;

  /// The bike rental place to mention under Bike, if one is tagged.
  final BikeRentalOffer? bikeRental;
  final void Function(TravelMode mode, TravelRoute route) onStart;

  /// Back to the normal map.
  final VoidCallback onCancel;

  /// Ask for the routes again after a failed request.
  final VoidCallback onRetry;
  final ValueChanged<double>? onHeightChanged;

  @override
  State<RoutePreviewPanel> createState() => _RoutePreviewPanelState();
}

class _RoutePreviewPanelState extends State<RoutePreviewPanel> {
  RouteSelection get _selection => widget.selection;

  @override
  void initState() {
    super.initState();
    _selection.addListener(_changed);
  }

  @override
  void didUpdateWidget(RoutePreviewPanel old) {
    super.didUpdateWidget(old);
    if (!identical(old.selection, widget.selection)) {
      old.selection.removeListener(_changed);
      widget.selection.addListener(_changed);
    }
  }

  @override
  void dispose() {
    _selection.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _start(TravelRoute route) {
    final mode = _selection.mode;
    widget.onStart(mode, route);
    TravelModePrefs.saveStarted(mode);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final selection = _selection;
    final options = selection.options;
    final mode = selection.mode;
    final loading = selection.loading;
    final route = selection.selected;

    final panel = Material(
      color: colors.cardBackground,
      elevation: 12,
      shadowColor: Colors.black.withValues(alpha: 0.3),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          // The map above keeps at least ~40% of the screen for the routes.
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.6),
          // Start stays in view; everything above it scrolls on short phones.
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 14, 12, 0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(color: colors.cardBackgroundSubtle, shape: BoxShape.circle),
                            child: AppIcon(widget.destinationIcon, color: AppColors.brandGreen, size: 22),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tr('Route to', 'Laluan ke'),
                                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: colors.textSecondary),
                                ),
                                Text(
                                  widget.destinationName,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: colors.textPrimary),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: widget.onCancel,
                            tooltip: tr('Cancel', 'Batal'),
                            icon: AppIcon(Icons.close_rounded, color: colors.textSecondary),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // All three chips as tall as the tallest.
                            IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (final m in TravelMode.values) ...[
                                    if (m != TravelMode.values.first) const SizedBox(width: 8),
                                    Expanded(
                                      child: _ModeChip(
                                        mode: m,
                                        selected: m == mode,
                                        loaded: options.isLoaded(m),
                                        route: options.routeFor(m),
                                        failed: options.alternativesFor(m)?.requestFailed ?? false,
                                        colors: colors,
                                        onTap: () => selection.selectMode(m),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            ..._routeCards(colors, loading),
                            ..._notes(colors, loading, route),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
                child: ElevatedButton.icon(
                  onPressed: route == null ? null : () => _start(route),
                  icon: !loading
                      ? const AppIcon(Icons.navigation_rounded, color: Colors.white, size: 20)
                      : const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.brandGreen,
                    disabledBackgroundColor: AppColors.brandGreen.withValues(alpha: loading ? 0.7 : 0.35),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  label: Text(
                    loading ? tr('Finding ${mode.routeNoun}s...', 'Mencari ${mode.routeNoun}...') : tr('Start', 'Mula'),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final report = widget.onHeightChanged;
    return report == null ? panel : SizeReporter(onHeight: report, child: panel);
  }

  /// One card per route option (fastest first), or a loading row.
  List<Widget> _routeCards(AppColors colors, bool loading) {
    final selection = _selection;
    if (loading) {
      return [const SizedBox(height: 12), _LoadingRoutes(colors: colors, noun: selection.mode.routeNoun)];
    }
    final alternatives = selection.alternatives;
    final routes = selection.routes;
    if (alternatives == null || routes.isEmpty) return const [];
    final single = routes.length == 1;
    return [
      for (var i = 0; i < routes.length; i++) ...[
        SizedBox(height: i == 0 ? 12 : 8),
        _RouteCard(
          route: routes[i],
          // One route: no "Fastest" (there's nothing to compare it with).
          tag: single ? null : alternatives.tagAt(i),
          selected: i == selection.selectedIndex,
          colors: colors,
          onTap: () => selection.selectRoute(i),
        ),
      ],
      if (single && !routes.first.isStraightLine)
        Padding(
          padding: const EdgeInsets.only(top: 6, left: 4),
          child: Text(
            tr('Only one route available', 'Hanya satu laluan tersedia'),
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: colors.textSecondary),
          ),
        ),
    ];
  }

  /// The notes under the routes for the chosen mode.
  List<Widget> _notes(AppColors colors, bool loading, TravelRoute? route) {
    final mode = _selection.mode;
    final failed = !loading && (_selection.alternatives?.requestFailed ?? false);
    final notes = <Widget>[];
    if (failed) {
      notes.add(
        PanelNote(
          icon: Icons.wifi_off_rounded,
          text: route == null
              ? tr('Couldn’t load ${mode.routeNoun}s. Check your internet connection.', 'Tidak dapat memuatkan ${mode.routeNoun}. Semak sambungan internet anda.')
              : tr('Couldn’t load ${mode.routeNoun}s, so this shows a direct line. Check your internet connection.', 'Tidak dapat memuatkan ${mode.routeNoun}, jadi ini menunjukkan garis lurus. Semak sambungan internet anda.'),
          background: colors.errorBackground,
          foreground: colors.errorText,
          action: TextButton(
            onPressed: widget.onRetry,
            style: TextButton.styleFrom(
              foregroundColor: colors.errorText,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              minimumSize: const Size(0, 36),
            ),
            child: Text(tr('Try again', 'Cuba lagi'), style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ),
      );
    } else if (route != null && route.isStraightLine) {
      notes.add(
        PanelNote(
          icon: Icons.straighten_rounded,
          text: tr('No mapped path found, so this shows a direct line.', 'Tiada laluan berpeta ditemui, jadi ini menunjukkan garis lurus.'),
          background: colors.cardBackgroundSubtle,
          foreground: colors.textSecondary,
        ),
      );
    }
    final rental = widget.bikeRental;
    if (mode == TravelMode.cycling && rental != null) {
      final goThereFirst = rental.onGoThereFirst;
      notes.add(
        goThereFirst == null
            ? PanelNote(
                icon: Icons.pedal_bike_rounded,
                text: tr('Need a bike? You can rent one at ${rental.name}.', 'Perlukan basikal? Anda boleh menyewanya di ${rental.name}.'),
                background: colors.successBackground,
                foreground: colors.successText,
              )
            : PanelNote(
                icon: Icons.pedal_bike_rounded,
                text: tr('Bike rental: ${rental.name}, ${formatDistance(rental.metersFromYou)} from you', 'Sewa basikal: ${rental.name}, ${formatDistance(rental.metersFromYou)} dari anda'),
                background: colors.successBackground,
                foreground: colors.successText,
                action: TextButton.icon(
                  onPressed: () {
                    goThereFirst();
                    // The trip is by bike, even though this part is on foot.
                    TravelModePrefs.saveStarted(TravelMode.cycling);
                  },
                  icon: const AppIcon(Icons.directions_walk_rounded, size: 18),
                  label: Text(tr('Go there first', 'Pergi ke sana dahulu'), style: TextStyle(fontWeight: FontWeight.w800)),
                  style: TextButton.styleFrom(
                    foregroundColor: colors.successText,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(0, 36),
                  ),
                ),
              ),
      );
    }
    if (mode == TravelMode.driving && !loading && route == null && !failed) {
      notes.add(
        PanelNote(
          icon: Icons.wrong_location_outlined,
          text: tr('No car route found to here.', 'Tiada laluan kereta ditemui ke sini.'),
          background: colors.warningBackground,
          foreground: colors.warningText,
          action: TextButton(
            onPressed: () => _selection.selectMode(TravelMode.walking),
            style: TextButton.styleFrom(
              foregroundColor: colors.warningText,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              minimumSize: const Size(0, 36),
            ),
            child: Text(tr('Walk instead', 'Berjalan kaki sahaja'), style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ),
      );
    }
    if (mode == TravelMode.driving && widget.showCarNote) {
      notes.add(
        PanelNote(
          icon: Icons.phonelink_erase_rounded,
          text: tr('Don’t use your phone while driving. Ask a passenger to navigate.', 'Jangan gunakan telefon semasa memandu. Minta penumpang untuk menavigasi.'),
          background: colors.warningBackground,
          foreground: colors.warningText,
        ),
      );
    }
    return [
      for (final note in notes) ...[const SizedBox(height: 10), note],
    ];
  }
}

/// "Finding routes..." where the route cards will be.
class _LoadingRoutes extends StatelessWidget {
  const _LoadingRoutes({required this.colors, required this.noun});

  final AppColors colors;
  final String noun;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 52,
      decoration: BoxDecoration(
        color: colors.cardBackgroundSubtle,
        borderRadius: BorderRadius.circular(14),
      ),
      alignment: Alignment.center,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.brandGreen),
          ),
          const SizedBox(width: 10),
          Text(
            tr('Finding ${noun}s...', 'Mencari $noun...'),
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: colors.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// One route option: time, distance and what it's best at.
class _RouteCard extends StatelessWidget {
  const _RouteCard({
    required this.route,
    required this.tag,
    required this.selected,
    required this.colors,
    required this.onTap,
  });

  final TravelRoute route;
  final RouteTag? tag;
  final bool selected;
  final AppColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final time = formatTravelTime(route.distanceMeters, route.metersPerSecond);
    final distance = formatDistance(route.distanceMeters);
    final tagText = route.isStraightLine ? tr('Direct line', 'Garis lurus') : _tagText(tag);
    return Semantics(
      button: true,
      selected: selected,
      label: [?tagText, time, distance, ?route.via].join(', '),
      excludeSemantics: true,
      child: Material(
        color: selected ? colors.cardBackgroundSubtle : colors.cardBackground,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: selected ? AppColors.brandGreen : colors.cardBorder, width: selected ? 2 : 1.2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(
              children: [
                AppIcon(
                  selected ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
                  size: 20,
                  color: selected ? AppColors.brandGreen : colors.iconMuted,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: time,
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: colors.textPrimary),
                            ),
                            TextSpan(
                              text: '  $distance',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: colors.textSecondary),
                            ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      // What the route keeps to ("Footpath", "Along the road",
                      // "Shortcut via ..." with a stairs or path icon).
                      if (route.via != null)
                        Row(
                          children: [
                            if (route.usesShortcuts) ...[
                              AppIcon(
                                route.shortcutParts.any((p) => p.isStairs) ? Icons.stairs_rounded : Icons.route_rounded,
                                size: 14,
                                color: colors.successText,
                              ),
                              const SizedBox(width: 4),
                            ],
                            Flexible(
                              child: Text(
                                route.via!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: route.usesShortcuts ? FontWeight.w700 : FontWeight.w600,
                                  color: route.usesShortcuts ? colors.successText : colors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                if (tagText != null) ...[
                  const SizedBox(width: 8),
                  _TagChip(text: tagText, tag: route.isStraightLine ? null : tag, colors: colors),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String? _tagText(RouteTag? tag) => switch (tag) {
        RouteTag.fastest => tr('Fastest', 'Terpantas'),
        RouteTag.shortest => tr('Shortest', 'Terpendek'),
        RouteTag.alternative => tr('Alternative', 'Alternatif'),
        null => null,
      };
}

class _TagChip extends StatelessWidget {
  const _TagChip({required this.text, required this.tag, required this.colors});

  final String text;
  final RouteTag? tag;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (tag) {
      RouteTag.fastest => (colors.successBackground, colors.successText),
      RouteTag.shortest => colors.isDark
          ? (const Color(0xFF0C2A3B), const Color(0xFF7DD3FC))
          : (const Color(0xFFE0F2FE), const Color(0xFF0369A1)),
      _ => (colors.cardBackgroundSubtle, colors.textSecondary),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(8)),
      child: Text(text, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: foreground)),
    );
  }
}

/// Calls [onHeight] after layout whenever the child's height changes (the
/// map panels report theirs, so the map keeps what it shows above them).
class SizeReporter extends SingleChildRenderObjectWidget {
  const SizeReporter({super.key, required this.onHeight, required super.child});

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) => RenderSizeReporter(onHeight);

  @override
  void updateRenderObject(BuildContext context, RenderSizeReporter renderObject) => renderObject.onHeight = onHeight;
}

class RenderSizeReporter extends RenderProxyBox {
  RenderSizeReporter(this.onHeight);

  ValueChanged<double> onHeight;
  double? _last;

  @override
  void performLayout() {
    super.performLayout();
    final height = size.height;
    if (height == _last) return;
    _last = height;
    WidgetsBinding.instance.addPostFrameCallback((_) => onHeight(height));
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({
    required this.mode,
    required this.selected,
    required this.loaded,
    required this.route,
    required this.failed,
    required this.colors,
    required this.onTap,
  });

  final TravelMode mode;
  final bool selected;
  final bool loaded;
  final TravelRoute? route;

  /// The request failed (offline): not "No route", which would be untrue.
  final bool failed;
  final AppColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = selected ? Colors.white : colors.textPrimary;
    final secondary = selected ? Colors.white.withValues(alpha: 0.85) : colors.textSecondary;
    final route = this.route;

    Widget detail;
    if (!loaded) {
      detail = SizedBox(
        height: 30,
        child: Center(
          child: SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2, color: selected ? Colors.white : AppColors.brandGreen),
          ),
        ),
      );
    } else if (route == null) {
      detail = SizedBox(
        height: 30,
        child: Center(
          child: Text(
            failed ? tr('Unavailable', 'Tidak tersedia') : tr('No route', 'Tiada laluan'),
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: secondary),
          ),
        ),
      );
    } else {
      detail = Column(
        children: [
          Text(
            formatTravelTime(route.distanceMeters, route.metersPerSecond),
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: foreground),
          ),
          Text(
            formatDistance(route.distanceMeters),
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: secondary),
          ),
        ],
      );
    }

    return Semantics(
      button: true,
      selected: selected,
      label: mode.label,
      child: Material(
        color: selected ? AppColors.brandGreen : colors.cardBackgroundSubtle,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: selected ? AppColors.brandGreen : colors.cardBorder, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            // Scales down instead of overflowing on 320 px phones with large text.
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppIcon(mode.icon, size: 20, color: selected ? Colors.white : AppColors.brandGreen),
                        const SizedBox(width: 4),
                        Text(
                          mode.label,
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: foreground),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    detail,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A tinted note in a map panel: an icon, a sentence and an optional action.
class PanelNote extends StatelessWidget {
  const PanelNote({
    super.key,
    required this.icon,
    required this.text,
    required this.background,
    required this.foreground,
    this.action,
  });

  final IconData icon;
  final String text;
  final Color background;
  final Color foreground;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(12, 10, 12, action == null ? 10 : 2),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Row(
            children: [
              AppIcon(icon, size: 18, color: foreground),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(fontSize: 13, height: 1.35, fontWeight: FontWeight.w600, color: foreground),
                ),
              ),
            ],
          ),
          ?action,
        ],
      ),
    );
  }
}
