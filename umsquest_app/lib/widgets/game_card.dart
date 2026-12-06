import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/game_motion.dart';
import 'game_pressable.dart';
import 'game_sparkle.dart';

/// The game's card (DESIGN.md, "Game card"): the card colour lit a little
/// from above, a layered border (the Dew Line outside, a thin highlight
/// along the top inside) and a soft glow in its [accent] colour, or the
/// neutral lift when it has none. With [onTap] it's a [GamePressable]: it
/// squashes while held and the glow tightens.
///
/// [GameCard.hero] is the one hero per screen: the header gradient (it
/// follows the App Theme reward), 26 px corners, the hero glow, a gloss
/// across the top and a few still sparkles.
///
/// No blur filters: depth is plain shadows and gradients, so long lists
/// stay smooth on mid-range phones and the iPhone PWA.
class GameCard extends StatelessWidget {
  const GameCard({
    super.key,
    required this.child,
    this.onTap,
    this.accent,
    this.padding = const EdgeInsets.all(16),
    this.radius = 22,
    this.semanticLabel,
  }) : hero = false;

  const GameCard.hero({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.fromLTRB(18, 20, 18, 18),
    this.semanticLabel,
  })  : hero = true,
        accent = null,
        radius = 26;

  final Widget child;
  final VoidCallback? onTap;

  /// The colour of the glow under the card (an icon tile's colour, a
  /// quest theme's colour). Null: the neutral lift.
  final Color? accent;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool hero;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    if (onTap == null) return _surface(context, false);
    return GamePressable(
      onTap: onTap,
      semanticLabel: semanticLabel,
      builder: _surface,
    );
  }

  Widget _surface(BuildContext context, bool pressed) {
    final colors = AppColors.of(context);
    final shape = BorderRadius.circular(radius);
    final duration = GameMotion.of(context, GameMotion.press);

    if (hero) {
      final glowColor = AppColors.headerGradientEnd;
      return AnimatedContainer(
        duration: duration,
        curve: GameMotion.arrive,
        decoration: BoxDecoration(
          borderRadius: shape,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.headerGradientStart, AppColors.headerGradientEnd],
          ),
          boxShadow: [
            BoxShadow(
              color: glowColor.withValues(alpha: 0.35),
              blurRadius: pressed ? 12 : 24,
              offset: Offset(0, pressed ? 4 : 10),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: shape,
          child: Stack(
            children: [
              // Gloss: light falling on the top of the card.
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: 90,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.white.withValues(alpha: 0.12), Colors.white.withValues(alpha: 0)],
                      ),
                    ),
                  ),
                ),
              ),
              _TopHighlight(color: Colors.white.withValues(alpha: 0.28), inset: radius),
              const Positioned(top: 14, right: 18, child: GameSparkle(size: 12)),
              Positioned(top: 34, right: 40, child: GameSparkle(size: 7, color: Colors.white.withValues(alpha: 0.7))),
              Padding(padding: padding, child: child),
            ],
          ),
        ),
      );
    }

    final accent = this.accent;
    return AnimatedContainer(
      duration: duration,
      curve: GameMotion.arrive,
      decoration: BoxDecoration(
        borderRadius: shape,
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors.cardGloss),
        border: Border.all(color: colors.cardBorder),
        boxShadow: [
          if (accent != null)
            colors.glowOf(accent, pressed: pressed)
          else
            BoxShadow(color: colors.shadow, blurRadius: pressed ? 6 : 14, offset: Offset(0, pressed ? 2 : 5)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius - 1),
        child: Stack(
          children: [
            Padding(padding: padding, child: child),
            _TopHighlight(color: colors.cardHighlight, inset: radius),
          ],
        ),
      ),
    );
  }
}

/// The 1 px line of light just inside a card's top edge.
class _TopHighlight extends StatelessWidget {
  const _TopHighlight({required this.color, required this.inset});

  final Color color;
  final double inset;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 0,
      left: inset * 0.6,
      right: inset * 0.6,
      height: 1,
      child: IgnorePointer(child: ColoredBox(color: color)),
    );
  }
}
