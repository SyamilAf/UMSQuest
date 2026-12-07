import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'campus_theme.dart';
import 'app_icon.dart';

/// The picture on a quest or place card (DESIGN.md, "The Real Pictures
/// Rule"): the cover photo an organiser uploaded, decoded at the size it's
/// shown; without one, the quest or campus theme gradient with a soft
/// code-drawn contour pattern (seeded by [seed], so neighbouring cards
/// differ) and the theme icon. Never an illustration or an asset file.
///
/// [scrim] darkens the bottom so white text over it reads at 4.5:1;
/// [topWash] darkens the top a little for pills.
class CampusArtwork extends StatelessWidget {
  const CampusArtwork({
    super.key,
    required this.theme,
    required this.seed,
    this.photo,
    this.iconSize = 56,
    this.scrim = false,
    this.topWash = false,
  });

  final String theme;

  /// Usually the quest or place id ([seedOf]).
  final int seed;
  final Uint8List? photo;

  /// The theme icon in the corner when there's no photo; 0 hides it.
  final double iconSize;
  final bool scrim;
  final bool topWash;

  /// A stable number from an id, the same on every run and device.
  static int seedOf(String id) => id.codeUnits.fold(7, (hash, unit) => (hash * 31 + unit) & 0x7fffffff);

  @override
  Widget build(BuildContext context) {
    final style = campusThemeStyle(theme);
    final photo = this.photo;
    return LayoutBuilder(builder: (context, constraints) {
      final dpr = MediaQuery.devicePixelRatioOf(context);
      final width = constraints.maxWidth.isFinite ? constraints.maxWidth : 400.0;
      return Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: style.gradient),
            ),
          ),
          if (photo != null)
            Image.memory(
              photo,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              // Decoded once at the size shown, then served from the image
              // cache: cheap on mid-range phones and the iPhone PWA.
              cacheWidth: (width * dpr).round().clamp(64, 1600),
              excludeFromSemantics: true,
            )
          else ...[
            // The rings run past the edges; the clip keeps them on the card.
            ClipRect(child: RepaintBoundary(child: CustomPaint(painter: _ContourPainter(seed)))),
            if (iconSize > 0)
              Positioned(
                right: -iconSize * 0.12,
                bottom: -iconSize * 0.12,
                child: AppIcon(style.icon, size: iconSize, color: Colors.white.withValues(alpha: 0.22)),
              ),
          ],
          if (topWash)
            const Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 52,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: AppColors.photoTopWash),
                ),
              ),
            ),
          if (scrim)
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.38, 1],
                  colors: AppColors.photoScrim,
                ),
              ),
            ),
        ],
      );
    });
  }
}

/// The contour pattern on its own, to lay over a gradient that has no
/// picture (the app header, the reward moment). Painted once; never
/// animated.
class CampusContours extends StatelessWidget {
  const CampusContours({super.key, required this.seed, this.color = AppColors.patternInk});

  final int seed;
  final Color color;

  @override
  Widget build(BuildContext context) {
    // The rings run past the edges; the clip keeps them inside the header.
    return IgnorePointer(
      child: ClipRect(
        child: RepaintBoundary(child: CustomPaint(painter: _ContourPainter(seed, color: color), size: Size.infinite)),
      ),
    );
  }
}

/// Soft topographic contour lines, like a trail map: a few wobbly rings
/// around one or two hill tops just off the card. Painted once; never
/// animated.
class _ContourPainter extends CustomPainter {
  _ContourPainter(this.seed, {this.color = AppColors.patternInk});

  final int seed;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final random = math.Random(seed);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final span = math.max(size.width, size.height);
    final hills = 1 + random.nextInt(2);
    for (var h = 0; h < hills; h++) {
      final centre = Offset(
        size.width * (0.15 + random.nextDouble() * 0.9),
        size.height * (random.nextBool() ? -0.1 - random.nextDouble() * 0.2 : 0.9 + random.nextDouble() * 0.3),
      );
      final lobes = 2 + random.nextInt(3);
      final phase = random.nextDouble() * math.pi * 2;
      final wobble = 0.08 + random.nextDouble() * 0.08;
      for (var ring = 1; ring <= 7; ring++) {
        final radius = span * 0.11 * ring;
        final path = Path();
        const steps = 48;
        for (var i = 0; i <= steps; i++) {
          final a = i / steps * math.pi * 2;
          final r = radius * (1 + wobble * math.sin(a * lobes + phase + ring * 0.35));
          final point = centre + Offset(math.cos(a) * r, math.sin(a) * r * 0.82);
          if (i == 0) {
            path.moveTo(point.dx, point.dy);
          } else {
            path.lineTo(point.dx, point.dy);
          }
        }
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ContourPainter oldDelegate) => oldDelegate.seed != seed || oldDelegate.color != color;
}
