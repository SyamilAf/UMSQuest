import 'package:flutter/material.dart';

import '../theme/game_motion.dart';

/// A number that counts up to [value] in one beat when it first shows and
/// whenever it changes (DESIGN.md, "Count-up"), never on a plain rebuild.
/// With reduce motion it shows the final number at once. Screen readers get
/// the final number only through the caller's own label.
class CountUpText extends StatelessWidget {
  const CountUpText(this.value, {super.key, this.style, this.maxLines = 1, this.format});

  final int value;
  final TextStyle? style;
  final int maxLines;

  /// How a number is written ("1,250"); plain digits by default.
  final String Function(int)? format;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value.toDouble()),
      duration: GameMotion.of(context, GameMotion.reward),
      curve: GameMotion.arrive,
      builder: (context, shown, _) => Text(format?.call(shown.round()) ?? '${shown.round()}', maxLines: maxLines, style: style),
    );
  }
}
