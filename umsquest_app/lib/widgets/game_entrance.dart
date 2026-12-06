import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/game_motion.dart';

/// The first items of a list arriving (DESIGN.md, "List entrance"): each
/// fades in and rises 12 px, 40 ms after the one before, the first six
/// only. It plays once, when the item is first built, not on refresh or
/// while scrolling. With reduce motion the item is simply there.
class GameEntrance extends StatefulWidget {
  const GameEntrance({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  static const _maxAnimated = 6;
  static const _stagger = Duration(milliseconds: 40);

  @override
  State<GameEntrance> createState() => _GameEntranceState();
}

class _GameEntranceState extends State<GameEntrance> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: GameMotion.state);
  Timer? _delay;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (GameMotion.reduced(context) || widget.index >= GameEntrance._maxAnimated) {
      _controller.value = 1;
      return;
    }
    _delay = Timer(GameEntrance._stagger * widget.index, () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _delay?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curve = CurvedAnimation(parent: _controller, curve: GameMotion.arrive);
    return FadeTransition(
      opacity: curve,
      child: AnimatedBuilder(
        animation: curve,
        builder: (context, child) => Transform.translate(offset: Offset(0, 12 * (1 - curve.value)), child: child),
        child: widget.child,
      ),
    );
  }
}
