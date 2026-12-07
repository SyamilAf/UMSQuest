import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'app_icon.dart';

/// The base for everything that floats over the campus map (DESIGN.md,
/// "Map cards"): the card colour of the current mode (so at night the map
/// isn't lit by white panels), a hairline border that keeps it apart from
/// dark map tiles, and the map's stronger shadow. Nearby place, park and
/// walk, distance, the "You" chip, notices and the exploration card are
/// all built on it.
class MapCard extends StatelessWidget {
  const MapCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.radius = 22,
  });

  /// A pill (the "You · Near ..." chip).
  const MapCard.pill({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(5, 5, 16, 5)}) : radius = 999;

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: colors.cardBackground,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: colors.cardBorder),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: colors.isDark ? 0.45 : 0.18), blurRadius: 18, offset: const Offset(0, 6))],
      ),
      child: child,
    );
  }
}

/// The sheet that slides up when a map pin is tapped (a quest or a place):
/// the card colour, 24 px top corners, a grab handle, at most 85% of the
/// screen, and it scrolls when the content is taller (short phones, large
/// text).
class MapSheet extends StatelessWidget {
  const MapSheet({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.cardBackground,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(color: colors.divider, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                ...children,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A rounded tile for a place or quest picture on a map card, with the
/// category icon when there's no photo.
class MapThumb extends StatelessWidget {
  const MapThumb({super.key, required this.icon, required this.size, this.image});

  final IconData icon;
  final double size;
  final Widget? image;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: size,
        height: size,
        child: image ??
            ColoredBox(
              color: colors.successBackground,
              child: AppIcon(icon, color: colors.accentText, size: size * 0.44),
            ),
      ),
    );
  }
}
