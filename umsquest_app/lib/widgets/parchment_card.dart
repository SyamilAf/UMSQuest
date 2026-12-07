import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/game_motion.dart';
import 'game_pressable.dart';

/// A parchment card (DESIGN.md, "Parchment card"): the quest details'
/// warm panel, framed for the Profile screens (Quest History, My Badges,
/// Edit Profile). A 2px brass rim (the parchment border warmed with
/// treasure gold), the parchment with light on its top, standing on a
/// soft edge, and two small code-drawn leaf sprigs on its corners.
///
/// With [onTap] it is pressable: it sinks onto its edge and squashes, with
/// a selection haptic. [glow] adds a soft coloured halo under it (a
/// badge's rarity). Painted once; nothing animates but the press.
class ParchmentCard extends StatelessWidget {
  const ParchmentCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(14),
    this.radius = 20,
    this.glow,
    this.leaves = true,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? glow;
  final bool leaves;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final onTap = this.onTap;
    if (onTap == null) {
      final card = _face(context, false);
      final label = semanticLabel;
      return label == null ? card : Semantics(container: true, label: label, child: card);
    }
    return GamePressable(
      onTap: onTap,
      semanticLabel: semanticLabel,
      builder: _face,
    );
  }

  Widget _face(BuildContext context, bool pressed) {
    final colors = AppColors.of(context);
    final rim = colors.isDark
        ? [Color.lerp(colors.panelWarmBorder, AppColors.treasureGold, 0.3)!, colors.panelWarmBorder, Color.lerp(colors.panelWarmBorder, AppColors.treasureGoldDeep, 0.2)!]
        : [Color.lerp(colors.panelWarmBorder, AppColors.treasureGoldLight, 0.5)!, Color.lerp(colors.panelWarmBorder, AppColors.treasureGoldDeep, 0.35)!, colors.panelWarmBorder];
    final edge = Color.lerp(colors.panelWarmBorder, Colors.black, colors.isDark ? 0.25 : 0.18)!;
    final glow = this.glow;

    final card = AnimatedContainer(
      duration: GameMotion.of(context, GameMotion.press),
      curve: GameMotion.arrive,
      // The card sinks onto its edge while pressed; its height never changes.
      margin: EdgeInsets.only(top: pressed ? 3 : 0, bottom: pressed ? 0 : 3),
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: rim),
        boxShadow: [
          BoxShadow(color: edge, offset: Offset(0, pressed ? 1 : 4)),
          if (glow != null) BoxShadow(color: glow.withValues(alpha: colors.isDark ? 0.32 : 0.26), offset: const Offset(0, 8), blurRadius: 18),
          BoxShadow(color: colors.shadow, offset: const Offset(0, 10), blurRadius: 18),
        ],
      ),
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius - 2),
          color: colors.panelWarm,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.lerp(colors.panelWarm, Colors.white, colors.isDark ? 0.04 : 0.7)!, colors.panelWarm],
            stops: const [0, 0.45],
          ),
        ),
        child: child,
      ),
    );
    if (!leaves) return card;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        card,
        Positioned(top: -10, right: -8, child: LeafSprig(size: 42, colors: colors)),
        Positioned(bottom: -6, left: -9, child: LeafSprig(size: 36, colors: colors, flip: true)),
      ],
    );
  }
}

/// A small sprig of three leaves on a curved stem, drawn in code (no image
/// asset): the vines on the mockup's card corners. [flip] mirrors it for
/// the opposite corner. Decoration only: hidden from screen readers and
/// taps.
class LeafSprig extends StatelessWidget {
  const LeafSprig({super.key, required this.size, required this.colors, this.flip = false});

  final double size;
  final AppColors colors;
  final bool flip;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Transform.flip(
          flipX: flip,
          flipY: flip,
          child: CustomPaint(
            size: Size.square(size),
            painter: _SprigPainter(deep: colors.leafDeep, light: colors.leafLight),
          ),
        ),
      ),
    );
  }
}

class _SprigPainter extends CustomPainter {
  const _SprigPainter({required this.deep, required this.light});

  final Color deep;
  final Color light;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    // The stem curves from the corner (top right) down and to the left.
    final stem = Path()
      ..moveTo(s * 0.92, s * 0.08)
      ..quadraticBezierTo(s * 0.62, s * 0.18, s * 0.38, s * 0.62);
    canvas.drawPath(
      stem,
      Paint()
        ..color = deep
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.06
        ..strokeCap = StrokeCap.round,
    );
    // Three leaves along it: (base, angle, length, colour).
    _leaf(canvas, Offset(s * 0.8, s * 0.12), -0.5, s * 0.34, light);
    _leaf(canvas, Offset(s * 0.62, s * 0.22), 2.3, s * 0.46, deep);
    _leaf(canvas, Offset(s * 0.5, s * 0.38), 0.95, s * 0.44, light);
    _leaf(canvas, Offset(s * 0.4, s * 0.58), 2.0, s * 0.38, deep);
  }

  void _leaf(Canvas canvas, Offset base, double angle, double length, Color color) {
    final tip = base + Offset(math.cos(angle), math.sin(angle)) * length;
    final normal = Offset(-math.sin(angle), math.cos(angle)) * (length * 0.4);
    final mid = Offset.lerp(base, tip, 0.5)!;
    final leaf = Path()
      ..moveTo(base.dx, base.dy)
      ..quadraticBezierTo(mid.dx + normal.dx, mid.dy + normal.dy, tip.dx, tip.dy)
      ..quadraticBezierTo(mid.dx - normal.dx, mid.dy - normal.dy, base.dx, base.dy)
      ..close();
    canvas.drawPath(leaf, Paint()..color = color);
    // The midrib.
    canvas.drawLine(
      base,
      Offset.lerp(base, tip, 0.8)!,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.35)
        ..strokeWidth = length * 0.05,
    );
  }

  @override
  bool shouldRepaint(_SprigPainter oldDelegate) => oldDelegate.deep != deep || oldDelegate.light != light;
}
