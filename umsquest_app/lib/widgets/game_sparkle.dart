import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/game_motion.dart';

/// A small code-drawn four-point star (the discovery twinkle's shape), for
/// the Level 1 hero (at most five on a screen) and celebrations (DESIGN.md,
/// "Sparkles"). Still: sparkles only move in celebrations.
class GameSparkle extends StatelessWidget {
  const GameSparkle({super.key, this.size = 12, this.color = AppColors.treasureGold});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(size: Size.square(size), painter: _SparklePainter(color)),
    );
  }
}

class _SparklePainter extends CustomPainter {
  _SparklePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final star = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(star, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _SparklePainter oldDelegate) => oldDelegate.color != color;
}

/// A soft diagonal shine that sweeps across [child] once when it appears,
/// and once more when the player comes back to its screen, then rests: it
/// never loops (DESIGN.md, "Shine"). For something new or unclaimed; keep
/// at most two on a screen. With reduce motion it doesn't move: [child] is
/// shown as it is (pass [reducedOutline] to add a still gold outline
/// instead).
class GameShine extends StatefulWidget {
  const GameShine({super.key, required this.child, required this.borderRadius, this.reducedOutline = false});

  final Widget child;
  final BorderRadius borderRadius;
  final bool reducedOutline;

  @override
  State<GameShine> createState() => _GameShineState();
}

class _GameShineState extends State<GameShine> with SingleTickerProviderStateMixin {
  /// One 0.9 s sweep, a moment after the screen settles. Before and after
  /// it nothing runs: no frames, no battery.
  static const _delay = Duration(milliseconds: 600);
  static const _sweep = Duration(milliseconds: 900);

  late final AnimationController _controller = AnimationController(vsync: this, duration: _sweep);
  Timer? _timer;

  /// Whether this screen was the top one last time we looked: it sweeps
  /// again when the player comes back to it.
  bool _wasCurrent = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (GameMotion.reduced(context)) {
      _timer?.cancel();
      _controller.reset();
      return;
    }
    final isCurrent = ModalRoute.isCurrentOf(context) ?? true;
    if (isCurrent && !_wasCurrent) {
      _timer?.cancel();
      _timer = Timer(_delay, () {
        if (mounted) _controller.forward(from: 0);
      });
    }
    _wasCurrent = isCurrent;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (GameMotion.reduced(context)) {
      if (!widget.reducedOutline) return widget.child;
      return DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: widget.borderRadius,
          border: Border.all(color: AppColors.treasureGold, width: 2),
        ),
        child: widget.child,
      );
    }
    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: ClipRRect(
                borderRadius: widget.borderRadius,
                child: AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    final t = _controller.value;
                    if (t == 0 || t == 1) return const SizedBox.shrink();
                    return CustomPaint(painter: _ShinePainter(Curves.easeInOut.transform(t)));
                  },
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ShinePainter extends CustomPainter {
  _ShinePainter(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    // A band 40% as wide as the child, tilted, crossing from left to right.
    final band = size.width * 0.4 + size.height;
    final x = -band + (size.width + band * 2) * t;
    final rect = Rect.fromLTWH(x - band / 2, 0, band, size.height);
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        transform: const GradientRotation(math.pi / 10),
        colors: [AppColors.shine.withValues(alpha: 0), AppColors.shine, AppColors.shine.withValues(alpha: 0)],
      ).createShader(rect);
    canvas.drawRect(Offset.zero & size, paint);
  }

  @override
  bool shouldRepaint(covariant _ShinePainter oldDelegate) => oldDelegate.t != t;
}
