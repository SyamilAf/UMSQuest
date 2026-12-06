import 'package:flutter/widgets.dart';

/// The game's shared motion rules (DESIGN.md, "Game Components and Motion").
/// Every animation in the player app takes its duration and curve from
/// here, and asks [reduced] before it moves anything, so the whole app
/// moves the same way and honours the system "reduce motion" setting.
abstract final class GameMotion {
  /// Presses and toggles.
  static const press = Duration(milliseconds: 120);

  /// State changes, sheets, cards appearing.
  static const state = Duration(milliseconds: 250);

  /// One beat of a reward or celebration. Longer celebrations are a
  /// sequence of beats, never one slow animation.
  static const reward = Duration(milliseconds: 400);

  /// A full-screen reward moment as a whole: the pop, the words rising in
  /// and one confetti burst settling, as overlapping beats of about
  /// [reward] each.
  static const celebration = Duration(milliseconds: 1400);

  /// The fade used instead of movement when reduce motion is on.
  static const reducedFade = Duration(milliseconds: 150);

  /// Things arriving: decelerate in.
  static const arrive = Curves.easeOutCubic;

  /// Things leaving: accelerate out.
  static const leave = Curves.easeInCubic;

  /// A gentle overshoot, for reward pops only.
  static const pop = Curves.easeOutBack;

  /// True when the player asked the system to reduce or remove motion.
  /// Movement, scaling and confetti then become an instant change or a
  /// short fade; the information itself always stays on screen.
  static bool reduced(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// [duration], or zero when motion is reduced. For animations that are
  /// pure movement with nothing to fade.
  static Duration of(BuildContext context, Duration duration) => reduced(context) ? Duration.zero : duration;

  /// [duration], or the short [reducedFade] when motion is reduced. For
  /// transitions that should still fade in rather than jump.
  static Duration fadeOr(BuildContext context, Duration duration) => reduced(context) ? reducedFade : duration;
}
