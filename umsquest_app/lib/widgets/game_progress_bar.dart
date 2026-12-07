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
/// - [glossy]: a sunken track and a raised fill lit from the top with a
///   gloss along it, at any size (the leaderboard rows, 8 px).
/// - [chunky] (14 px, always glossy) for a hero number's bar (Profile's
///   level, the dashboard hero's XP).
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
    this.chunky = false,
    this.glossy = false,
  });

  final double value;
  final Color? color;
  final bool slim;
  final bool onDark;
  final String? semanticsLabel;

  /// False: the fill is simply there (rows built as a list scrolls, which
  /// would otherwise fill again each time they come into view).
  final bool animate;
  final bool chunky;
  final bool glossy;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final target = value.isNaN ? 0.0 : value.clamp(0.0, 1.0);
    final height = chunky ? 14.0 : (slim ? 5.0 : 8.0);
    final track = onDark ? Colors.white.withValues(alpha: 0.2) : colors.progressTrack;
    final fill = color ?? AppColors.brandGreenBright;
    final raised = chunky || glossy;

    return Semantics(
      label: semanticsLabel,
      value: '${(target * 100).round()}%',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: SizedBox(
          height: height,
          child: Container(
            // A glossy track is sunken: darker along its top edge.
            decoration: BoxDecoration(
              color: track,
              gradient: raised
                  ? LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color.lerp(track, Colors.black, colors.isDark ? 0.25 : 0.1)!, track],
                      stops: const [0, 0.5],
                    )
                  : null,
            ),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: animate ? 0 : target, end: target),
              duration: animate ? GameMotion.of(context, GameMotion.reward) : Duration.zero,
              curve: GameMotion.arrive,
              builder: (context, shown, _) => Align(
                alignment: AlignmentDirectional.centerStart,
                child: FractionallySizedBox(
                  widthFactor: shown,
                  heightFactor: 1,
                  child: raised
                      ? DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color.lerp(fill, Colors.white, 0.3)!, fill, Color.lerp(fill, Colors.black, 0.15)!],
                            ),
                          ),
                          // The gloss along its top.
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: Container(
                              height: (height * 0.28).clamp(2.0, 4.0),
                              margin: EdgeInsets.fromLTRB(height * 0.36, height * 0.14, height * 0.36, 0),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.4),
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          ),
                        )
                      : DecoratedBox(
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
