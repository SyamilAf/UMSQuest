import 'package:flutter/services.dart';

/// The game's shared haptics, using Flutter's built-in [HapticFeedback]
/// only (no plugin, so it ships as a Shorebird patch). One small set of
/// meanings, used the same way everywhere. Where the device or browser has
/// no haptics these do nothing.
abstract final class GameHaptics {
  /// Tabs, toggles, picking an option.
  static void select() => HapticFeedback.selectionClick();

  /// The main game button.
  static void press() => HapticFeedback.lightImpact();

  /// A discovery, a completed quest, a reward or badge unlocked.
  static void reward() => HapticFeedback.mediumImpact();
}
