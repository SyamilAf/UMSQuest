import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/game_motion.dart';

/// Rank decoration drawn in code (DESIGN.md, "The Real Avatar Rule"): a
/// crown, a laurel and the podium pedestals. They sit around or beside a
/// player's avatar and never cover the photo, the initial or the frame.
/// No image assets.

/// A treasure-gold crown for rank #1. With [shine] a soft band of light
/// crosses it once, [shineDelay] after it appears (no loop; nothing with
/// reduce motion).
class CrownMark extends StatefulWidget {
  const CrownMark({super.key, this.size = 22, this.shine = false, this.shineDelay = Duration.zero});

  /// The crown's height; it is 1.3 times as wide.
  final double size;
  final bool shine;
  final Duration shineDelay;

  @override
  State<CrownMark> createState() => _CrownMarkState();
}

class _CrownMarkState extends State<CrownMark> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  Timer? _timer;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || !widget.shine) return;
    _started = true;
    if (GameMotion.reduced(context)) return;
    _timer = Timer(widget.shineDelay, () {
      if (mounted) _controller.forward(from: 0);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size(widget.size * 1.3, widget.size),
          painter: _CrownPainter(_controller),
        ),
      ),
    );
  }
}

class _CrownPainter extends CustomPainter {
  _CrownPainter(this.shine) : super(repaint: shine);

  final Animation<double> shine;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final ball = h * 0.09;
    final body = Path()
      ..moveTo(w * 0.06, h * 0.78)
      ..lineTo(w * 0.1, h * 0.26)
      ..lineTo(w * 0.32, h * 0.54)
      ..lineTo(w * 0.5, h * 0.12)
      ..lineTo(w * 0.68, h * 0.54)
      ..lineTo(w * 0.9, h * 0.26)
      ..lineTo(w * 0.94, h * 0.78)
      ..close();
    final band = RRect.fromRectAndRadius(Rect.fromLTRB(w * 0.06, h * 0.72, w * 0.94, h * 0.98), Radius.circular(h * 0.08));
    final crown = Path()
      ..addPath(body, Offset.zero)
      ..addRRect(band)
      ..addOval(Rect.fromCircle(center: Offset(w * 0.1, h * 0.24), radius: ball))
      ..addOval(Rect.fromCircle(center: Offset(w * 0.5, h * 0.1), radius: ball))
      ..addOval(Rect.fromCircle(center: Offset(w * 0.9, h * 0.24), radius: ball));

    final bounds = Offset.zero & size;
    canvas.drawPath(
      crown,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.treasureGoldLight, AppColors.treasureGold, AppColors.treasureGoldDeep],
        ).createShader(bounds),
    );
    canvas.drawPath(
      crown,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, h * 0.05)
        ..color = AppColors.treasureInk.withValues(alpha: 0.35),
    );
    // A jewel in the band.
    canvas.drawCircle(Offset(w * 0.5, h * 0.85), h * 0.075, Paint()..color = Colors.white.withValues(alpha: 0.85));

    final t = shine.value;
    if (t > 0 && t < 1) {
      canvas.save();
      canvas.clipPath(crown);
      final x = -w + w * 3 * Curves.easeInOut.transform(t);
      final rect = Rect.fromLTWH(x - w * 0.4, 0, w * 0.8, h);
      canvas.drawRect(
        bounds,
        Paint()
          ..shader = LinearGradient(
            colors: [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: 0.75), Colors.white.withValues(alpha: 0)],
            transform: const GradientRotation(math.pi / 8),
          ).createShader(rect),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _CrownPainter oldDelegate) => false;
}

/// Two laurel branches curving up around the centre of the box, like an
/// engraving on a medal.
class LaurelPainter extends CustomPainter {
  const LaurelPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final stem = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.2, size.shortestSide * 0.025)
      ..strokeCap = StrokeCap.round;
    final centre = Offset(size.width / 2, size.height * 0.52);
    final radius = size.shortestSide * 0.42;
    final leaf = size.shortestSide * 0.1;
    for (final side in [-1.0, 1.0]) {
      // From the bottom, round the side, to the top.
      const from = math.pi * 0.62;
      const sweep = math.pi * 0.72;
      final path = Path();
      for (var i = 0; i <= 24; i++) {
        final a = from + sweep * i / 24;
        final p = centre + Offset(side * -math.cos(a) * radius, math.sin(a) * radius);
        if (i == 0) {
          path.moveTo(p.dx, p.dy);
        } else {
          path.lineTo(p.dx, p.dy);
        }
      }
      canvas.drawPath(path, stem);
      for (var i = 1; i <= 6; i++) {
        final a = from + sweep * i / 7;
        final p = centre + Offset(side * -math.cos(a) * radius, math.sin(a) * radius);
        canvas.save();
        canvas.translate(p.dx, p.dy);
        // Leaves point outwards and up along the branch.
        canvas.rotate(side * (math.pi / 2 - a) + (side < 0 ? math.pi : 0) + side * 0.5);
        canvas.drawOval(Rect.fromCenter(center: Offset(leaf * 0.7, 0), width: leaf * 1.6, height: leaf * 0.7), paint);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(covariant LaurelPainter oldDelegate) => oldDelegate.color != color;
}

/// A podium pedestal: a block in the medal colour, lit from the top, with a
/// laurel and the big place number engraved in Treasure Ink. [open] draws a
/// faint empty one for a place nobody holds yet.
class Pedestal extends StatelessWidget {
  const Pedestal({super.key, required this.rank, required this.height, this.open = false});

  final int rank;
  final double height;
  final bool open;

  @override
  Widget build(BuildContext context) {
    final color = AppColors.rankMedal(rank) ?? AppColors.rankSilver;
    final light = Color.lerp(color, Colors.white, 0.45)!;
    final deep = Color.lerp(color, Colors.black, 0.18)!;
    final numberSize = rank == 1 ? 40.0 : (rank == 2 ? 32.0 : 28.0);
    final block = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [light, color, deep], stops: const [0, 0.35, 1]),
      ),
      child: Stack(
        children: [
          // The lit top edge of the block.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 7,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                color: Colors.white.withValues(alpha: 0.35),
              ),
            ),
          ),
          if (height >= 44)
            Positioned(
              left: 0,
              right: 0,
              top: 10,
              height: math.min(height - 14, numberSize * 1.6),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(child: CustomPaint(painter: LaurelPainter(color: AppColors.treasureInk.withValues(alpha: 0.28)))),
                  Text(
                    '$rank',
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(color: AppColors.treasureInk, fontSize: numberSize, fontWeight: FontWeight.w900, height: 1),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: open ? Opacity(opacity: 0.35, child: block) : block,
      ),
    );
  }
}
