import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/game_haptics.dart';
import '../theme/game_motion.dart';
import 'campus_artwork.dart';
import 'game_entrance.dart';
import 'game_pressable.dart';
import 'game_sparkle.dart';

/// The game's card (DESIGN.md, "Game card"): the card colour lit a little
/// from above, a layered border (the Dew Line outside, a thin highlight
/// along the top inside) and a soft glow in its [accent] colour, or the
/// neutral lift when it has none. With [onTap] it's a [GamePressable]: it
/// squashes while held and the glow tightens.
///
/// The three intensity levels (DESIGN.md, "The Intensity Levels Rule"):
/// - [GameCard.hero], Level 1, the one hero per screen: the header gradient
///   (it follows the App Theme reward) with its contour pattern, 26 px
///   corners, the hero glow, a gloss across the top, two still sparkles,
///   and the screen's only entrance animation.
/// - [GameCard], Level 2: the glossy game card.
/// - [GameCard.calm], Level 3: a flat card for settings, history and
///   notifications. The card colour on a hairline, no gloss or glow; a tap
///   gives the plain highlight and a selection haptic, not the squash.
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
    this.borderColor,
    this.edge,
  })  : hero = false,
        calm = false,
        color = null,
        played = null,
        entrance = false;

  /// [played]: in a list that builds lazily, the screen's set of things that
  /// already arrived, so the hero's entrance plays once per visit.
  const GameCard.hero({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.fromLTRB(18, 20, 18, 18),
    this.semanticLabel,
    this.played,
    this.entrance = true,
  })  : hero = true,
        calm = false,
        accent = null,
        color = null,
        borderColor = null,
        edge = null,
        radius = 26;

  /// [color] and [borderColor] default to the card colour and the Dew Line
  /// (an unread notification passes its green tint and border).
  const GameCard.calm({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(14),
    this.radius = 18,
    this.color,
    this.borderColor,
    this.semanticLabel,
  })  : hero = false,
        calm = true,
        accent = null,
        played = null,
        edge = null,
        entrance = false;

  final Widget child;
  final VoidCallback? onTap;

  /// The colour of the glow under the card (an icon tile's colour, a
  /// quest theme's colour). Null: the neutral lift.
  final Color? accent;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool hero;
  final bool calm;
  final Color? color;

  /// The card's edge: the Dew Line by default. A game card given a colour
  /// draws it 1.5px wide (the player's own leaderboard row in gold).
  final Color? borderColor;

  /// A Level 2 card that stands on an edge (the nav tiles' and stat tiles'
  /// 3D look): a 4px edge in this colour mixed into the card border, and a
  /// rim of the same, which drops to 1px as the card sinks 3px when
  /// pressed. Null: the plain glossy card.
  final Color? edge;
  final Set<Object>? played;

  /// The hero's arrival (fade and rise). Off for a hero that animates its
  /// own content in (the leaderboard podium).
  final bool entrance;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    if (calm) return _calm(context);
    final card = onTap == null
        ? _surface(context, false)
        : GamePressable(
            onTap: onTap,
            semanticLabel: semanticLabel,
            builder: _surface,
          );
    // Only the hero arrives with an entrance (The Sparkle and Motion Budget).
    if (!hero || !entrance) return card;
    return GameEntrance(index: 0, id: const _HeroId(), played: played, child: card);
  }

  Widget _calm(BuildContext context) {
    final colors = AppColors.of(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(color: borderColor ?? colors.cardBorder),
    );
    final onTap = this.onTap;
    final body = Padding(padding: padding, child: child);
    final card = Material(
      color: color ?? colors.cardBackground,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? body
          : InkWell(
              onTap: () {
                GameHaptics.select();
                onTap();
              },
              child: body,
            ),
    );
    final label = semanticLabel;
    if (label == null) return card;
    return Semantics(button: onTap != null, label: label, excludeSemantics: true, onTap: onTap, child: card);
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
              // The trail-map contour lines, like the header's.
              Positioned.fill(child: CampusContours(seed: 41, color: Colors.white.withValues(alpha: 0.07))),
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
    final edgeTone = edge;
    final rim = edgeTone == null ? null : Color.lerp(colors.cardBorder, edgeTone, colors.isDark ? 0.35 : 0.3)!;
    return AnimatedContainer(
      duration: duration,
      curve: GameMotion.arrive,
      // A card on an edge sinks onto it while pressed; its height never
      // changes.
      margin: rim == null ? null : EdgeInsets.only(top: pressed ? 3 : 0, bottom: pressed ? 0 : 3),
      decoration: BoxDecoration(
        borderRadius: shape,
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors.cardGloss),
        border: Border.all(
          color: borderColor ?? rim ?? colors.cardBorder,
          width: borderColor != null ? 1.5 : (rim != null ? 1.2 : 1),
        ),
        boxShadow: [
          if (rim != null) BoxShadow(color: borderColor ?? rim, offset: Offset(0, pressed ? 1 : 4)),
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

/// The id a hero's entrance is remembered by in a screen's played set.
class _HeroId {
  const _HeroId();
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
