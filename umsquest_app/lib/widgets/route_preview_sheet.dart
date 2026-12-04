import 'package:flutter/material.dart';

import '../services/directions_service.dart';
import '../services/route_options.dart';
import '../services/travel_mode_prefs.dart';
import '../theme/app_colors.dart';
import 'travel_mode_look.dart';

export 'travel_mode_look.dart';

/// A bike rental place to show under Bike in the route preview.
class BikeRentalOffer {
  const BikeRentalOffer({required this.name, required this.metersFromYou, this.onGoThereFirst});

  final String name;
  final double metersFromYou;

  /// Walk to the rental place first. Null: just the "Need a bike?" hint.
  final VoidCallback? onGoThereFirst;
}

/// The route preview after "Navigate": Walk / Bike / Car with their times
/// and distances, then Start. Shared by the phone map and the web maps.
///
/// [onStart] (and the rental's "Go there first") run straight from the tap
/// (the sheet has just closed), so the web map can keep the screen awake:
/// browsers only allow that from a tap. The chosen mode is remembered for
/// next time. [onModeChanged] hears the selected mode, from the first one
/// on; the returned future completes when the sheet has closed.
Future<void> showRoutePreviewSheet(
  BuildContext context, {
  required String destinationName,
  required IconData destinationIcon,
  required RouteOptions options,
  required TravelModePrefs prefs,
  required void Function(TravelMode mode, TravelRoute route) onStart,
  BikeRentalOffer? bikeRental,
  ValueChanged<TravelMode>? onModeChanged,
}) {
  final goThereFirst = bikeRental?.onGoThereFirst;
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (sheetContext) => RoutePreviewSheet(
      destinationName: destinationName,
      destinationIcon: destinationIcon,
      options: options,
      initialMode: prefs.lastMode,
      showCarNote: !prefs.carNoteSeen,
      bikeRental: bikeRental == null
          ? null
          : BikeRentalOffer(
              name: bikeRental.name,
              metersFromYou: bikeRental.metersFromYou,
              onGoThereFirst: goThereFirst == null
                  ? null
                  : () {
                      Navigator.of(sheetContext).pop();
                      goThereFirst();
                      // The trip is by bike, even though this part is on foot.
                      TravelModePrefs.saveStarted(TravelMode.cycling);
                    },
            ),
      onModeChanged: onModeChanged,
      onStart: (mode, route) {
        Navigator.of(sheetContext).pop();
        onStart(mode, route);
        TravelModePrefs.saveStarted(mode);
      },
    ),
  );
}

class RoutePreviewSheet extends StatefulWidget {
  const RoutePreviewSheet({
    super.key,
    required this.destinationName,
    required this.destinationIcon,
    required this.options,
    required this.initialMode,
    required this.showCarNote,
    required this.onStart,
    this.bikeRental,
    this.onModeChanged,
  });

  final String destinationName;
  final IconData destinationIcon;
  final RouteOptions options;
  final TravelMode initialMode;

  /// The one-time "don't use your phone while driving" note.
  final bool showCarNote;

  /// The bike rental place to mention under Bike, if one is tagged.
  final BikeRentalOffer? bikeRental;
  final void Function(TravelMode mode, TravelRoute route) onStart;
  final ValueChanged<TravelMode>? onModeChanged;

  @override
  State<RoutePreviewSheet> createState() => _RoutePreviewSheetState();
}

class _RoutePreviewSheetState extends State<RoutePreviewSheet> {
  late TravelMode _mode = widget.initialMode;

  void _select(TravelMode mode) {
    if (mode == _mode) return;
    setState(() => _mode = mode);
    widget.onModeChanged?.call(mode);
  }

  @override
  void initState() {
    super.initState();
    // After this frame: the map may redraw its pins for the first mode.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onModeChanged?.call(_mode);
    });
    for (final mode in TravelMode.values) {
      if (!widget.options.isLoaded(mode)) {
        widget.options.whenLoaded(mode).then((_) {
          if (mounted) setState(() {});
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final options = widget.options;
    final loaded = options.isLoaded(_mode);
    final route = options.routeFor(_mode);

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
        child: Container(
          decoration: BoxDecoration(
            color: colors.cardBackground,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          // Start stays in view; everything above it scrolls on short phones.
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 16),
                          decoration: BoxDecoration(color: colors.divider, borderRadius: BorderRadius.circular(2)),
                        ),
                      ),
                      Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(color: colors.cardBackgroundSubtle, shape: BoxShape.circle),
                            child: Icon(widget.destinationIcon, color: AppColors.brandGreen, size: 22),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Route to',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: colors.textSecondary,
                                  ),
                                ),
                                Text(
                                  widget.destinationName,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: colors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      // All three chips as tall as the tallest.
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final mode in TravelMode.values) ...[
                              if (mode != TravelMode.values.first) const SizedBox(width: 8),
                              Expanded(
                                child: _ModeChip(
                                  mode: mode,
                                  selected: mode == _mode,
                                  loaded: options.isLoaded(mode),
                                  route: options.routeFor(mode),
                                  colors: colors,
                                  onTap: () => _select(mode),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      ..._notes(colors, loaded, route),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                child: ElevatedButton.icon(
                  onPressed: route == null ? null : () => widget.onStart(_mode, route),
                  icon: loaded
                      ? const Icon(Icons.navigation_rounded, color: Colors.white, size: 20)
                      : const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.brandGreen,
                    disabledBackgroundColor: AppColors.brandGreen.withValues(alpha: loaded ? 0.35 : 0.7),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  label: Text(
                    loaded ? 'Start' : 'Finding a ${_mode.routeNoun}...',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The notes under the chips for the chosen mode.
  List<Widget> _notes(AppColors colors, bool loaded, TravelRoute? route) {
    final notes = <Widget>[];
    if (route != null && route.isStraightLine) {
      notes.add(
        _Note(
          icon: Icons.straighten_rounded,
          text: 'No mapped path found, so this shows a direct line.',
          background: colors.cardBackgroundSubtle,
          foreground: colors.textSecondary,
        ),
      );
    }
    final rental = widget.bikeRental;
    if (_mode == TravelMode.cycling && rental != null) {
      final goThereFirst = rental.onGoThereFirst;
      notes.add(
        goThereFirst == null
            ? _Note(
                icon: Icons.pedal_bike_rounded,
                text: 'Need a bike? You can rent one at ${rental.name}.',
                background: colors.successBackground,
                foreground: colors.successText,
              )
            : _Note(
                icon: Icons.pedal_bike_rounded,
                text: 'Bike rental: ${rental.name}, ${formatDistance(rental.metersFromYou)} from you',
                background: colors.successBackground,
                foreground: colors.successText,
                action: TextButton.icon(
                  onPressed: goThereFirst,
                  icon: const Icon(Icons.directions_walk_rounded, size: 18),
                  label: const Text('Go there first', style: TextStyle(fontWeight: FontWeight.w800)),
                  style: TextButton.styleFrom(
                    foregroundColor: colors.successText,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(0, 36),
                  ),
                ),
              ),
      );
    }
    if (_mode == TravelMode.driving && loaded && route == null) {
      notes.add(
        _Note(
          icon: Icons.wrong_location_outlined,
          text: 'No car route found to here.',
          background: colors.warningBackground,
          foreground: colors.warningText,
          action: TextButton(
            onPressed: () => _select(TravelMode.walking),
            style: TextButton.styleFrom(
              foregroundColor: colors.warningText,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              minimumSize: const Size(0, 36),
            ),
            child: const Text('Walk instead', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ),
      );
    }
    if (_mode == TravelMode.driving && widget.showCarNote) {
      notes.add(
        _Note(
          icon: Icons.phonelink_erase_rounded,
          text: 'Don’t use your phone while driving. Ask a passenger to navigate.',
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

class _ModeChip extends StatelessWidget {
  const _ModeChip({
    required this.mode,
    required this.selected,
    required this.loaded,
    required this.route,
    required this.colors,
    required this.onTap,
  });

  final TravelMode mode;
  final bool selected;
  final bool loaded;
  final TravelRoute? route;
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
            'No route',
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
                        Icon(mode.icon, size: 20, color: selected ? Colors.white : AppColors.brandGreen),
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

class _Note extends StatelessWidget {
  const _Note({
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
              Icon(icon, size: 18, color: foreground),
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
