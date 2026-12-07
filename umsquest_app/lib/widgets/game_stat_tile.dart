import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/game_motion.dart';
import 'count_up_text.dart';
import 'event_bits.dart' show formatCount;
import 'game_pressable.dart';

/// A raised tile with a 3D coin (DESIGN.md, "Stat tile"): Profile's stats,
/// the dashboard hero's stats and its shortcuts. A wash of [gem] lit from
/// the top, with a rim and an edge in its ink that drop when pressed (with
/// the press squash and a selection haptic); a [GameCoin], then [value]
/// counting up once in the ink (when given) and [label].
///
/// [wash] and [ink] default to ones made from [gem], so any colour works
/// (the App Theme's, an action's). [onDark] is for the header gradient (the
/// dashboard hero): a translucent white tile, white figures, the coin
/// keeping its colour.
///
/// Put tiles in a row inside an IntrinsicHeight with stretch so they share
/// the tallest one's height; the figure and label shrink rather than wrap.
class GameStatTile extends StatelessWidget {
  const GameStatTile({
    super.key,
    required this.icon,
    required this.label,
    required this.gem,
    required this.onTap,
    this.value,
    this.gold = false,
    this.wash,
    this.ink,
    this.onDark = false,
    this.semanticLabel,
  });

  final IconData icon;
  final String label;

  /// The coin's colour, with a white icon on it.
  final Color gem;
  final VoidCallback onTap;
  final int? value;

  /// A treasure-gold coin with a treasure-ink icon (badges).
  final bool gold;
  final Color? wash;
  final Color? ink;
  final bool onDark;

  /// What a screen reader hears; the label and the value if not given.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final value = this.value;
    final wash = this.wash ?? (colors.isDark ? Color.lerp(gem, colors.cardBackground, 0.78)! : Color.lerp(gem, Colors.white, 0.88)!);
    final ink = this.ink ?? AppColors.readableOn(gem, wash);

    final Color rim;
    final Color edge;
    final Gradient face;
    final Color valueColor;
    final Color labelColor;
    if (onDark) {
      rim = Colors.white.withValues(alpha: 0.24);
      edge = Colors.black.withValues(alpha: 0.24);
      face = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Colors.white.withValues(alpha: 0.2), Colors.white.withValues(alpha: 0.08)],
      );
      valueColor = Colors.white;
      labelColor = Colors.white.withValues(alpha: 0.88);
    } else {
      rim = Color.lerp(wash, ink, colors.isDark ? 0.35 : 0.3)!;
      edge = Color.lerp(wash, ink, colors.isDark ? 0.5 : 0.45)!;
      face = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color.lerp(wash, Colors.white, colors.isDark ? 0.05 : 0.6)!, wash],
      );
      valueColor = ink;
      labelColor = colors.textPrimary;
    }

    return GamePressable(
      onTap: onTap,
      semanticLabel: semanticLabel ?? (value == null ? label : '$label ${formatCount(value)}'),
      builder: (context, pressed) => AnimatedContainer(
        duration: GameMotion.of(context, GameMotion.press),
        curve: GameMotion.arrive,
        // It sinks onto its edge while pressed; its height never changes.
        margin: EdgeInsets.only(top: pressed ? 3 : 0, bottom: pressed ? 0 : 3),
        padding: EdgeInsets.fromLTRB(4, 10, 4, value == null ? 9 : 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: rim, width: 1.2),
          gradient: face,
          boxShadow: [BoxShadow(color: edge, offset: Offset(0, pressed ? 1 : 4))],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            GameCoin(icon: icon, gem: gem, gold: gold),
            SizedBox(height: value == null ? 5 : 6),
            if (value != null) ...[
              FittedBox(
                fit: BoxFit.scaleDown,
                child: CountUpText(
                  value,
                  format: formatCount,
                  style: TextStyle(color: valueColor, fontWeight: FontWeight.w900, fontSize: 20, height: 1.1, letterSpacing: -0.3),
                ),
              ),
              const SizedBox(height: 1),
            ],
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(color: labelColor, fontWeight: FontWeight.w800, fontSize: value == null ? 12 : 11.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A round 3D coin: [gem] lit from the top left, a white ring, a darker
/// edge under it and a gloss on its top, with a white icon ([gold]: treasure
/// gold with a treasure-ink icon). [gem] is deepened until the white icon
/// keeps 3:1. Decoration: hidden from screen readers.
class GameCoin extends StatelessWidget {
  const GameCoin({super.key, required this.icon, required this.gem, this.gold = false, this.size = 38});

  final IconData icon;
  final Color gem;
  final bool gold;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fill = AppColors.readableOn(gem, Colors.white, minContrast: 3);
    final edge = gold ? AppColors.treasureGoldDeep : Color.lerp(fill, Colors.black, 0.4)!;
    final ring = size < 30 ? 1.5 : 2.0;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        margin: EdgeInsets.only(bottom: size < 30 ? 2 : 3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withValues(alpha: 0.9), width: ring),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gold
                ? const [AppColors.treasureGoldLight, AppColors.treasureGold, AppColors.treasureGoldDeep]
                : [Color.lerp(fill, Colors.white, 0.3)!, fill, Color.lerp(fill, Colors.black, 0.15)!],
          ),
          boxShadow: [BoxShadow(color: edge, offset: Offset(0, size < 30 ? 2 : 3))],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // The gloss on its top.
            Positioned(
              top: size * 0.08,
              child: Container(
                width: size * 0.5,
                height: size * 0.22,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            Icon(
              icon,
              size: size * 0.53,
              color: gold ? AppColors.treasureInk : Colors.white,
              shadows: gold ? null : [Shadow(color: Colors.black.withValues(alpha: 0.25), offset: const Offset(0, 1))],
            ),
          ],
        ),
      ),
    );
  }
}
