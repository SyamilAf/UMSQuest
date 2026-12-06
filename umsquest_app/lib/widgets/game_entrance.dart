import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/game_motion.dart';

/// The first items of a list arriving (DESIGN.md, "List entrance"): each
/// fades in and rises 12 px, 40 ms after the one before, the first six
/// only. It plays once, when the item is first built, not on refresh or
/// while scrolling. With reduce motion the item is simply there.
///
/// In a list that builds lazily as it scrolls, pass the screen's [played]
/// set and an [id] per item: an item that already arrived during this visit
/// is simply there when it scrolls back into view.
class GameEntrance extends StatefulWidget {
  const GameEntrance({super.key, required this.index, required this.child, this.id, this.played});

  final int index;
  final Widget child;
  final Object? id;
  final Set<Object>? played;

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
    final played = widget.played;
    final id = widget.id;
    // Set.add is false when the item already arrived once.
    final alreadyPlayed = played != null && id != null && !played.add(id);
    if (alreadyPlayed || GameMotion.reduced(context) || widget.index >= GameEntrance._maxAnimated) {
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
