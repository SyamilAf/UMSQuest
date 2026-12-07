import 'package:flutter/material.dart';
import 'app_icon.dart';

/// A screen's name on a ribbon with folded, notched ends ("Player Profile",
/// "Quest Details"), for the top of a header that sits on a picture or the
/// theme gradient. A translucent dark band with white text, so it reads on
/// any photo or theme.
class GameRibbon extends StatelessWidget {
  const GameRibbon({super.key, required this.label, this.icon, this.onPhoto = false});

  final String label;

  /// A darker band, for a header over a photo, where the picture under it
  /// can be light.
  final bool onPhoto;

  /// Optional, before the label.
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13, letterSpacing: 0.4);
    return CustomPaint(
      painter: _RibbonPainter(
        band: Colors.black.withValues(alpha: onPhoto ? 0.4 : 0.22),
        tails: Colors.black.withValues(alpha: onPhoto ? 0.5 : 0.32),
        edge: Colors.white.withValues(alpha: 0.22),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 7),
        child: icon == null
            ? Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: style)
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppIcon(icon, size: 15, color: Colors.white),
                  const SizedBox(width: 6),
                  Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: style)),
                ],
              ),
      ),
    );
  }
}

class _RibbonPainter extends CustomPainter {
  const _RibbonPainter({required this.band, required this.tails, required this.edge});

  final Color band;
  final Color tails;
  final Color edge;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    const notch = 8.0;
    const fold = 10.0;
    // The tails, a little lower, behind the band's ends.
    final tailPaint = Paint()..color = tails;
    for (final left in [true, false]) {
      final x0 = left ? 0.0 : w;
      final dir = left ? 1.0 : -1.0;
      final tail = Path()
        ..moveTo(x0 + dir * (fold + 4), 4)
        ..lineTo(x0 - dir * 2, 4)
        ..lineTo(x0 + dir * (notch - 2), h / 2 + 4)
        ..lineTo(x0 - dir * 2, h + 4)
        ..lineTo(x0 + dir * (fold + 4), h + 4)
        ..close();
      canvas.drawPath(tail, tailPaint);
    }
    final bandRect = RRect.fromLTRBR(fold, 0, w - fold, h, const Radius.circular(4));
    canvas.drawRRect(bandRect, Paint()..color = band);
    canvas.drawRRect(
      bandRect,
      Paint()
        ..color = edge
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_RibbonPainter oldDelegate) => oldDelegate.band != band || oldDelegate.tails != tails || oldDelegate.edge != edge;
}
