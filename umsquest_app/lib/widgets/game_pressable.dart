import 'package:flutter/material.dart';

import '../theme/game_haptics.dart';
import '../theme/game_motion.dart';

/// How every tappable card and tile answers a touch (DESIGN.md, "Press
/// feedback"): it squashes to 0.97 while held, [builder] gets `pressed` so
/// the card can tighten its glow, and a tap gives a selection haptic.
///
/// With reduce motion on there's no squash; the builder still sees
/// `pressed`, so the glow change shows at once.
class GamePressable extends StatefulWidget {
  const GamePressable({
    super.key,
    required this.onTap,
    required this.builder,
    this.semanticLabel,
  });

  /// Null makes it inert (no squash, no haptic).
  final VoidCallback? onTap;
  final Widget Function(BuildContext context, bool pressed) builder;

  /// When set, screen readers hear this one label for the whole card
  /// instead of each piece of text inside it.
  final String? semanticLabel;

  @override
  State<GamePressable> createState() => _GamePressableState();
}

class _GamePressableState extends State<GamePressable> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value && mounted) setState(() => _pressed = value);
  }

  void _handleTap() {
    final onTap = widget.onTap;
    if (onTap == null) return;
    GameHaptics.select();
    onTap();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final pressed = enabled && _pressed;
    final reduced = GameMotion.reduced(context);

    Widget child = AnimatedScale(
      scale: pressed && !reduced ? 0.97 : 1,
      duration: GameMotion.of(context, GameMotion.press),
      curve: GameMotion.arrive,
      child: widget.builder(context, pressed),
    );

    child = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => _setPressed(true) : null,
      onTapUp: enabled ? (_) => _setPressed(false) : null,
      onTapCancel: enabled ? () => _setPressed(false) : null,
      onTap: enabled ? _handleTap : null,
      child: child,
    );

    if (enabled) {
      child = MouseRegion(cursor: SystemMouseCursors.click, child: child);
    }

    final label = widget.semanticLabel;
    return Semantics(
      button: enabled,
      label: label,
      excludeSemantics: label != null,
      onTap: enabled ? _handleTap : null,
      child: child,
    );
  }
}
