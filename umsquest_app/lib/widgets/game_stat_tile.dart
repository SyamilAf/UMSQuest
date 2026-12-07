import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/game_motion.dart';
import 'count_up_text.dart';
import 'event_bits.dart' show formatCount;
import 'game_pressable.dart';
import 'app_icon.dart';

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
/// Without [onTap] it is a still tile: raised, but it doesn't press (a
/// number with nowhere to go: Rewards' counts, another player's popup).
/// [horizontal] puts the coin beside the figure, for two tiles to a row.
///
/// Put tiles in a row inside an IntrinsicHeight with stretch so they share
/// the tallest one's height; the figure and label shrink rather than wrap.
class GameStatTile extends StatelessWidget {
  const GameStatTile({
    super.key,
    required this.icon,
    required this.label,
    required this.gem,
    this.onTap,
    this.value,
    this.horizontal = false,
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
  final VoidCallback? onTap;
  final int? value;
  final bool horizontal;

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
    final Gradient lit;
    final Color valueColor;
    final Color labelColor;
    if (onDark) {
      rim = Colors.white.withValues(alpha: 0.24);
      edge = Colors.black.withValues(alpha: 0.24);
      lit = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Colors.white.withValues(alpha: 0.2), Colors.white.withValues(alpha: 0.08)],
      );
      valueColor = Colors.white;
      labelColor = Colors.white.withValues(alpha: 0.88);
    } else {
      rim = Color.lerp(wash, ink, colors.isDark ? 0.35 : 0.3)!;
      edge = Color.lerp(wash, ink, colors.isDark ? 0.5 : 0.45)!;
      lit = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color.lerp(wash, Colors.white, colors.isDark ? 0.05 : 0.6)!, wash],
      );
      valueColor = ink;
      labelColor = colors.textPrimary;
    }

    final semantics = semanticLabel ?? (value == null ? label : '$label ${formatCount(value)}');
    final figure = value == null
        ? null
        : CountUpText(
            value,
            format: formatCount,
            style: TextStyle(color: valueColor, fontWeight: FontWeight.w900, fontSize: 20, height: 1.1, letterSpacing: -0.3),
          );
    final labelText = Text(
      label,
      maxLines: 1,
      style: TextStyle(color: labelColor, fontWeight: FontWeight.w800, fontSize: value == null ? 12 : 11.5),
    );
    final Widget content = horizontal
        ? Row(
            children: [
              GameCoin(icon: icon, gem: gem, gold: gold),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (figure != null) FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: figure),
                    // Beside a coin there's less room: the label wraps to a
                    // second line rather than shrinking out of reach.
                    Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: labelColor, fontWeight: FontWeight.w800, fontSize: 11.5, height: 1.15),
                    ),
                  ],
                ),
              ),
            ],
          )
        : Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              GameCoin(icon: icon, gem: gem, gold: gold),
              SizedBox(height: value == null ? 5 : 6),
              if (figure != null) ...[
                FittedBox(fit: BoxFit.scaleDown, child: figure),
                const SizedBox(height: 1),
              ],
              FittedBox(fit: BoxFit.scaleDown, child: labelText),
            ],
          );

    Widget face(BuildContext context, bool pressed) => AnimatedContainer(
        duration: GameMotion.of(context, GameMotion.press),
        curve: GameMotion.arrive,
        // It sinks onto its edge while pressed; its height never changes.
        margin: EdgeInsets.only(top: pressed ? 3 : 0, bottom: pressed ? 0 : 3),
        padding: horizontal ? const EdgeInsets.fromLTRB(10, 10, 8, 8) : EdgeInsets.fromLTRB(4, 10, 4, value == null ? 9 : 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: rim, width: 1.2),
          gradient: lit,
          boxShadow: [BoxShadow(color: edge, offset: Offset(0, pressed ? 1 : 4))],
        ),
        child: content,
      );

    final onTap = this.onTap;
    if (onTap == null) return Semantics(container: true, label: semantics, excludeSemantics: true, child: face(context, false));
    return GamePressable(onTap: onTap, semanticLabel: semantics, builder: face);
  }
}

/// A round 3D coin: [gem] lit from the top left, a white ring, a darker
/// edge under it and a gloss on its top, with a white icon ([gold]: treasure
/// gold with a treasure-ink icon). [gem] is deepened until the white icon
/// keeps 3:1. [text] instead of an icon puts a number on the coin (a
/// leaderboard place). Decoration: hidden from screen readers.
class GameCoin extends StatelessWidget {
  const GameCoin({super.key, this.icon, this.text, required this.gem, this.gold = false, this.size = 38})
      : assert(icon != null || text != null);

  final IconData? icon;
  final String? text;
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
            if (text case final text?)
              Padding(
                padding: EdgeInsets.all(size * 0.12),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    text,
                    maxLines: 1,
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      color: gold ? AppColors.treasureInk : Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: size * 0.42,
                      height: 1,
                      shadows: gold ? null : [Shadow(color: Colors.black.withValues(alpha: 0.3), offset: const Offset(0, 1))],
                    ),
                  ),
                ),
              )
            else
              AppIcon(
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

/// A raised pill with a small [GameCoin] (DESIGN.md, "Stat tile"): a
/// reward on a quest history row ("+50 XP"), when a badge was earned, the
/// dashboard's streak. A wash lit from the top, a rim and an edge in [ink]
/// under it; still (it doesn't press).
class GameCoinPill extends StatelessWidget {
  const GameCoinPill({
    super.key,
    required this.icon,
    required this.label,
    required this.gem,
    required this.ink,
    required this.wash,
    this.coinSize = 22,
    this.fontSize = 12,
  });

  final IconData icon;
  final String label;
  final Color gem;
  final Color ink;
  final Color wash;
  final double coinSize;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final small = coinSize < 24;
    return Container(
      margin: EdgeInsets.only(bottom: small ? 2 : 3),
      padding: EdgeInsets.fromLTRB(3, 3, small ? 9 : 12, small ? 1 : 0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Color.lerp(wash, ink, 0.3)!, width: 1.2),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.lerp(wash, Colors.white, colors.isDark ? 0.05 : 0.6)!, wash],
        ),
        boxShadow: [BoxShadow(color: Color.lerp(wash, ink, 0.45)!, offset: Offset(0, small ? 2 : 3))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GameCoin(icon: icon, gem: gem, size: coinSize),
          SizedBox(width: small ? 4 : 6),
          Flexible(
            child: Padding(
              padding: EdgeInsets.only(bottom: small ? 2 : 3),
              child: Text(label, style: TextStyle(color: ink, fontWeight: FontWeight.w900, fontSize: fontSize)),
            ),
          ),
        ],
      ),
    );
  }
}
