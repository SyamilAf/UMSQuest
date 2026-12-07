import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/game_motion.dart';
import 'game_pressable.dart';

/// A card that opens another screen (DESIGN.md, "Nav tile"; Level 2): the
/// Profile's Quest History and My Badges. It stands on a soft edge in its
/// [tone] that drops when pressed (with the press squash and a selection
/// haptic), so it reads as something to tap; a raised icon tile in [tone],
/// the title and a line under it, then [trailing] (a chevron in a tinted
/// circle unless given). [below] goes under the row, inside the card (the
/// badge strip).
class GameNavTile extends StatelessWidget {
  const GameNavTile({
    super.key,
    required this.icon,
    required this.tone,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.trailing,
    this.below,
    this.semanticLabel,
  });

  final IconData icon;

  /// The tile's colour: its icon tile, edge and chevron. Deepened or
  /// lightened where needed so the icons keep 3:1.
  final Color tone;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget? below;
  final VoidCallback onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final ink = AppColors.readableOn(tone, colors.cardBackground, minContrast: 3);
    final edge = Color.lerp(colors.cardBorder, tone, colors.isDark ? 0.35 : 0.3)!;
    final subtitle = this.subtitle;
    final below = this.below;

    return GamePressable(
      onTap: onTap,
      semanticLabel: semanticLabel ?? (subtitle == null ? title : '$title. $subtitle'),
      builder: (context, pressed) => AnimatedContainer(
        duration: GameMotion.of(context, GameMotion.press),
        curve: GameMotion.arrive,
        margin: EdgeInsets.only(top: pressed ? 3 : 0, bottom: pressed ? 0 : 3),
        padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
        decoration: BoxDecoration(
          color: colors.cardBackground,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: edge, width: 1.2),
          boxShadow: [
            // The edge it stands on, and a soft shadow under that.
            BoxShadow(color: edge, offset: Offset(0, pressed ? 1 : 4)),
            BoxShadow(color: colors.shadow, offset: const Offset(0, 8), blurRadius: 16),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                GameIconTile(icon: icon, tone: tone),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5, height: 1.2, color: colors.textPrimary),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(subtitle, style: TextStyle(color: colors.textSecondary, fontSize: 12.5, fontWeight: FontWeight.w600)),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                trailing ??
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: tone.withValues(alpha: colors.isDark ? 0.22 : 0.12)),
                      child: Icon(Icons.chevron_right_rounded, size: 20, color: ink),
                    ),
              ],
            ),
            if (below != null) ...[const SizedBox(height: 12), below],
          ],
        ),
      ),
    );
  }
}

/// A raised square icon tile in [tone] with a white icon: lit from the top
/// and standing on a darker edge. [tone] is deepened until the white icon
/// keeps 3:1.
class GameIconTile extends StatelessWidget {
  const GameIconTile({super.key, required this.icon, required this.tone, this.size = 42});

  final IconData icon;
  final Color tone;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fill = AppColors.readableOn(tone, Colors.white, minContrast: 3);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        margin: const EdgeInsets.only(bottom: 3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * 0.32),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.lerp(fill, Colors.white, 0.22)!, fill],
          ),
          boxShadow: [BoxShadow(color: Color.lerp(fill, Colors.black, 0.4)!, offset: const Offset(0, 3))],
        ),
        child: Icon(icon, color: Colors.white, size: size * 0.5),
      ),
    );
  }
}
