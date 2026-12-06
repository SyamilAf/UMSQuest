import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/game_motion.dart';

/// The game's one progress bar (DESIGN.md, "Progress"): a rounded track
/// with a fill that grows to [value] (0 to 1) in one beat when it first
/// shows and whenever it changes, so earning progress is something you see
/// happen. With reduce motion on it shows the value at once.
///
/// - Regular (8 px) for a card's main progress (XP to the next level,
///   badges collected, a reward's cost).
/// - [slim] (5 px) for a row in a list (leaderboard, badge progress) and
///   thin strips (the quiz, the album).
/// - [onDark] on the header gradient: a translucent white track.
///
/// The fill is the progress green unless [color] says otherwise (a badge's
/// rarity, the top three's gold, white on a coloured card).
class GameProgressBar extends StatelessWidget {
  const GameProgressBar({
    super.key,
    required this.value,
    this.color,
    this.slim = false,
    this.onDark = false,
    this.semanticsLabel,
    this.animate = true,
  });

  final double value;
  final Color? color;
  final bool slim;
  final bool onDark;
  final String? semanticsLabel;

  /// False: the fill is simply there (rows built as a list scrolls, which
  /// would otherwise fill again each time they come into view).
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final target = value.isNaN ? 0.0 : value.clamp(0.0, 1.0);
    final height = slim ? 5.0 : 8.0;
    final track = onDark ? Colors.white.withValues(alpha: 0.2) : colors.progressTrack;
    final fill = color ?? AppColors.brandGreenBright;

    return Semantics(
      label: semanticsLabel,
      value: '${(target * 100).round()}%',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: SizedBox(
          height: height,
          child: ColoredBox(
            color: track,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: animate ? 0 : target, end: target),
              duration: animate ? GameMotion.of(context, GameMotion.reward) : Duration.zero,
              curve: GameMotion.arrive,
              builder: (context, shown, _) => Align(
                alignment: AlignmentDirectional.centerStart,
                child: FractionallySizedBox(
                  widthFactor: shown,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(999)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
