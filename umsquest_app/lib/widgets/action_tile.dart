import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/game_motion.dart';
import 'game_pressable.dart';

/// A quick-action tile (DESIGN.md, "Quick-action tile"): a glossy 64 px
/// tile with its icon in the action's own [color] over a soft round glow of
/// that colour, and the label under it. Squashes when pressed and the glow
/// brightens. Shrinks with the space it's given on a 320 px phone.
class ActionTile extends StatelessWidget {
  const ActionTile({super.key, required this.icon, required this.label, required this.color, required this.onTap});

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return GamePressable(
      onTap: onTap,
      semanticLabel: label,
      builder: (context, pressed) => LayoutBuilder(builder: (context, constraints) {
        final side = constraints.maxWidth.clamp(48.0, 64.0);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: GameMotion.of(context, GameMotion.press),
              curve: GameMotion.arrive,
              width: side,
              height: side,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors.cardGloss),
                border: Border.all(color: colors.cardBorder),
                boxShadow: [colors.glowOf(color, pressed: pressed)],
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // The icon's own glow.
                  AnimatedContainer(
                    duration: GameMotion.of(context, GameMotion.press),
                    width: side * 0.72,
                    height: side * 0.72,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [color.withValues(alpha: pressed ? 0.30 : 0.20), color.withValues(alpha: 0)],
                      ),
                    ),
                  ),
                  Icon(icon, color: color, size: side * 0.42),
                  Positioned(
                    top: 0,
                    left: 12,
                    right: 12,
                    height: 1,
                    child: ColoredBox(color: colors.cardHighlight),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, maxLines: 1, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: colors.textPrimary)),
            ),
          ],
        );
      }),
    );
  }
}
