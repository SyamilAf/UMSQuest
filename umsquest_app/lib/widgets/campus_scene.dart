import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// An illustrated, gently animated UMS campus used behind the splash screen
/// and every sign-in / registration screen: sky, Mount Kinabalu, the sea,
/// a UMS building, the mosque, rainforest trees, a quest trail and map
/// pins. Drawn entirely in code, so it needs no image assets and stays
/// sharp on every screen size.
///
/// [horizon] is where the buildings stand, as a fraction of the height
/// (lower on the splash, higher behind the sign-in card). [zoom] scales
/// the landmarks.
class CampusScene extends StatefulWidget {
  const CampusScene({super.key, this.horizon = 0.3, this.zoom = 1.0});

  final double horizon;
  final double zoom;

  @override
  State<CampusScene> createState() => _CampusSceneState();
}

class _CampusSceneState extends State<CampusScene> with SingleTickerProviderStateMixin {
  /// One loop of the animation. Every moving part repeats a whole number of
  /// times per loop, so the loop is seamless.
  static const _period = Duration(seconds: 60);
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    // Start from the wall clock, so moving between sign-in screens doesn't
    // make the clouds jump back to the start.
    final ms = _period.inMilliseconds;
    _controller = AnimationController(vsync: this, duration: _period)
      ..value = (DateTime.now().millisecondsSinceEpoch % ms) / ms;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Respect the phone's "remove animations" accessibility setting.
    if (MediaQuery.of(context).disableAnimations) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: CampusScenePainter(animation: _controller, horizon: widget.horizon, zoom: widget.zoom),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class CampusScenePainter extends CustomPainter {
  CampusScenePainter({required this.animation, required this.horizon, required this.zoom}) : super(repaint: animation);

  final Animation<double> animation;
  final double horizon;
  final double zoom;

  final Map<String, TextPainter> _textCache = {};

  static const _tau = math.pi * 2;

  // ---------------------------------------------------------------- helpers
  static Paint _fill(Color color) => Paint()..color = color;

  static Paint _linear(Offset from, Offset to, List<Color> colors, [List<double>? stops]) =>
      Paint()..shader = ui.Gradient.linear(from, to, colors, stops);

  void _circle(Canvas canvas, double x, double y, double r, Color color) =>
      canvas.drawCircle(Offset(x, y), r, _fill(color));

  void _rect(Canvas canvas, double x, double y, double w, double h, Color color) =>
      canvas.drawRect(Rect.fromLTWH(x, y, w, h), _fill(color));

  void _rrect(Canvas canvas, double x, double y, double w, double h, double r, Paint paint) =>
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)), paint);

  TextPainter _text(String text, double fontSize, Color color, {FontWeight weight = FontWeight.w800, String? fontFamily, String? package}) {
    final key = '$text|$fontSize|${color.toARGB32()}|$fontFamily';
    return _textCache.putIfAbsent(key, () {
      return TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(fontSize: fontSize, color: color, fontWeight: weight, fontFamily: fontFamily, package: package, height: 1),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
    });
  }

  void _textCentered(Canvas canvas, TextPainter tp, double cx, double cy) =>
      tp.paint(canvas, Offset(cx - tp.width / 2, cy - tp.height / 2));

  /// Draws [path] as moving dashes. [phase] slides the dashes along it.
  void _dashed(Canvas canvas, Path path, Paint paint, double dash, double gap, double phase) {
    final pattern = dash + gap;
    for (final metric in path.computeMetrics()) {
      var d = (phase % pattern) - pattern;
      while (d < metric.length) {
        final start = math.max(0.0, d);
        final end = math.min(metric.length, d + dash);
        if (end > start) canvas.drawPath(metric.extractPath(start, end), paint);
        d += pattern;
      }
    }
  }

  // ------------------------------------------------------------------ paint
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;
    final t = animation.value; // 0..1 over one loop
    final g = h * horizon; // ground line: the base of the buildings
    final s = math.min(w / 390, 1.6) * zoom; // size unit
    final lower = h - g;

    canvas.save();
    canvas.clipRect(Offset.zero & size);

    // 1. Sky
    canvas.drawRect(
      Offset.zero & size,
      _linear(Offset.zero, Offset(0, g + 20 * s), const [Color(0xFF8FD3EA), Color(0xFFC9ECF2), Color(0xFFEEF9F1)], const [0, 0.55, 1]),
    );

    // 2. Sun and its glow
    final sun = Offset(w * 0.8, g * 0.42);
    canvas.drawCircle(
      sun,
      150 * s,
      Paint()
        ..shader = ui.Gradient.radial(
          sun,
          150 * s,
          const [Color(0xF2FFF7D6), Color(0x8CFFF4CD), Color(0x00FFF4CD)],
          const [0, 0.25, 1],
        ),
    );
    canvas.drawCircle(sun, 26 * s, _fill(const Color(0xFFFFF8E1)));

    // 3. Clouds drifting to the right
    final span = w + 160 * s;
    double drift(double base, int laps) => ((base + t * span * laps) % span) - 80 * s;
    _cloud(canvas, drift(w * 0.1, 1), g - 175 * s, 1.0 * s, 0.92);
    _cloud(canvas, drift(w * 0.65, 1), g - 215 * s, 0.75 * s, 0.78);
    _cloud(canvas, drift(w * 0.4, 2), g - 120 * s, 0.6 * s, 0.72);

    // Birds
    final birdPaint = Paint()
      ..color = const Color(0x8C285046)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6 * s
      ..strokeCap = StrokeCap.round;
    for (final b in const [
      [0.28, -150.0, 1.0],
      [0.33, -158.0, 0.8],
      [0.62, -138.0, 0.9],
    ]) {
      final bx = w * b[0] + math.sin(t * _tau * 6 + b[0] * 10) * 4 * s;
      final by = g + b[1] * s;
      final wing = 6 * s * b[2];
      final flap = math.sin(t * _tau * 90 + b[0] * 20) * 2 * s;
      canvas.drawPath(
        Path()
          ..moveTo(bx - wing, by - flap)
          ..quadraticBezierTo(bx - wing / 2, by - 3 * s, bx, by)
          ..quadraticBezierTo(bx + wing / 2, by - 3 * s, bx + wing, by - flap),
        birdPaint,
      );
    }

    // 4. Mount Kinabalu in the distance
    _mountain(canvas, w, g, s);

    // 5. The sea on the right, with moving glints
    final seaTop = g - 16 * s;
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.5, seaTop + 4 * s)
        ..quadraticBezierTo(w * 0.62, seaTop, w * 0.75, seaTop)
        ..lineTo(w, seaTop)
        ..lineTo(w, g + 14 * s)
        ..lineTo(w * 0.5, g + 14 * s)
        ..close(),
      _linear(Offset(0, seaTop), Offset(0, g + 14 * s), const [Color(0xFF7CC9D9), Color(0xFF4FB1C4)]),
    );
    final glint = Paint()
      ..color = const Color(0xA6FFFFFF)
      ..strokeWidth = 1.4 * s
      ..strokeCap = StrokeCap.round;
    for (final l in const [
      [0.66, 4.0, 18.0],
      [0.8, 8.0, 26.0],
      [0.9, 2.0, 14.0],
      [0.72, 11.0, 12.0],
    ]) {
      final shift = math.sin(t * _tau * 20 + l[0] * 9) * 3 * s;
      final y = seaTop + l[1] * s;
      canvas.drawLine(Offset(w * l[0] + shift, y), Offset(w * l[0] + shift + l[2] * s, y), glint);
    }

    // 6. Far hills
    canvas.drawPath(
      Path()
        ..moveTo(0, g - 4 * s)
        ..cubicTo(w * 0.15, g - 22 * s, w * 0.3, g - 6 * s, w * 0.45, g - 12 * s)
        ..cubicTo(w * 0.55, g - 16 * s, w * 0.6, g - 2 * s, w * 0.66, g + 2 * s)
        ..lineTo(w * 0.66, g + 20 * s)
        ..lineTo(0, g + 20 * s)
        ..close(),
      _fill(const Color(0xFF94CFA0)),
    );

    // 7. Landmarks
    final hallX = w * 0.40;
    final mosqueX = w * 0.76;
    _hall(canvas, hallX, g + 8 * s, s);
    _mosque(canvas, mosqueX, g + 8 * s, s);
    _palm(canvas, w * 0.60, g + 12 * s, 46 * s, -6 * s, s);
    _palm(canvas, w * 0.95, g + 12 * s, 54 * s, 8 * s, s);

    // 8. The campus lawn
    canvas.drawPath(
      Path()
        ..moveTo(0, g + 4 * s)
        ..cubicTo(w * 0.25, g - 4 * s, w * 0.5, g + 14 * s, w * 0.7, g + 6 * s)
        ..cubicTo(w * 0.85, g, w * 0.95, g + 8 * s, w, g + 4 * s)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      _linear(Offset(0, g), Offset(0, h), const [Color(0xFF7FC593), Color(0xFF5DAE7A), Color(0xFF3F8F62)], const [0, 0.5, 1]),
    );

    // Rainforest at the edges
    _treeCluster(canvas, w * 0.05, g - 2 * s, 22 * s, const Color(0xFF3E9A64), const Color(0xFF4FAE73));
    _treeCluster(canvas, w * 0.14, g + 4 * s, 18 * s, const Color(0xFF358B59), const Color(0xFF57B077));
    _treeCluster(canvas, w * 0.02, g + 14 * s, 20 * s, const Color(0xFF2F7D55), const Color(0xFF3E9A64));
    _treeCluster(canvas, w * 0.98, g + 16 * s, 18 * s, const Color(0xFF2F7D55), const Color(0xFF3E9A64));

    // 9. Walkway up to the hall
    final walk = Path()
      ..moveTo(w * 0.40, h)
      ..cubicTo(w * 0.44, g + lower * 0.55, w * 0.33, g + lower * 0.25, w * 0.392, g + 10 * s)
      ..lineTo(w * 0.408, g + 10 * s)
      ..cubicTo(w * 0.37, g + lower * 0.25, w * 0.54, g + lower * 0.55, w * 0.60, h)
      ..close();
    canvas.drawPath(walk, _linear(Offset(0, g), Offset(0, h), const [Color(0xFFF1E6C8), Color(0xFFE3D0A6)]));
    canvas.drawPath(
      walk,
      Paint()
        ..color = const Color(0x40967846)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * s,
    );

    // Bushes, a big shade tree and a treasure chest
    _bush(canvas, w * 0.29, g + lower * 0.1, 12 * s, const [
      [-0.5, -0.4, 0.0],
      [0.3, -0.7, 1.0],
      [0.8, -0.1, 0.0],
    ]);
    _bush(canvas, w * 0.62, g + lower * 0.16, 11 * s, const [
      [-0.3, -0.6, 1.0],
      [0.5, -0.3, 0.0],
    ]);
    _bush(canvas, w * 0.70, g + lower * 0.5, 18 * s, const [
      [-0.6, -0.5, 0.0],
      [0.1, -0.9, 1.0],
      [0.7, -0.3, 0.0],
    ]);
    final treeBase = g + lower * 0.42;
    _bigTree(canvas, w * 0.06, treeBase, 26 * s, s);
    final chest = Offset(w * 0.25, g + lower * 0.36);
    _chest(canvas, chest.dx, chest.dy, 1.15 * s, t);

    // 10. Quest trails (moving dashes)
    final trail = Paint()
      ..color = const Color(0xE6FFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4 * s
      ..strokeCap = StrokeCap.round;
    final dashPhase = t * 40 * 13 * s; // whole number of patterns per loop
    _dashed(
      canvas,
      Path()
        ..moveTo(w * 0.5, h - 10 * s)
        ..cubicTo(w * 0.58, g + lower * 0.45, w * 0.92, g + lower * 0.3, w * 0.8, g + 24 * s),
      trail,
      6 * s,
      7 * s,
      dashPhase,
    );
    _dashed(
      canvas,
      Path()
        ..moveTo(w * 0.4, g + lower * 0.2)
        ..cubicTo(w * 0.3, g + lower * 0.24, w * 0.16, g + lower * 0.16, w * 0.12, g + 22 * s),
      trail,
      6 * s,
      7 * s,
      dashPhase,
    );

    // 11. Signpost
    _signpost(canvas, w * 0.9, g + lower * 0.36 + 40 * s, s);

    // 12. Map pins bobbing over the landmarks, with twinkles
    double bob(double phase) => math.sin(t * _tau * 30 + phase) * 3 * s;
    _pin(canvas, hallX + 34 * s, g - 96 * s + bob(0), 14 * s, Icons.account_balance_rounded);
    _pin(canvas, mosqueX, g - 100 * s + bob(1.6), 14 * s, Icons.mosque);
    _pin(canvas, w * 0.06, treeBase - 104 * s + bob(3.1), 12 * s, Icons.park_rounded);
    _pin(canvas, chest.dx, chest.dy - 60 * s + bob(4.4), 12 * s, Icons.star_rounded);
    _twinkle(canvas, hallX - 30 * s, g - 108 * s, 5 * s, t, 0);
    _twinkle(canvas, mosqueX - 24 * s, g - 118 * s, 4 * s, t, 2);
    _twinkle(canvas, chest.dx + 26 * s, chest.dy - 30 * s, 5 * s, t, 4);

    // 13. Big leaves framing the bottom corners
    final sway = math.sin(t * _tau * 12) * 0.04;
    const leftLeaves = [
      (-1.1, 120.0, Color(0xFF2F7D55)),
      (-0.7, 140.0, Color(0xFF3B9264)),
      (-0.3, 130.0, Color(0xFF2A6F4C)),
      (-1.5, 100.0, Color(0xFF3B9264)),
    ];
    const rightLeaves = [
      (-2.0, 120.0, Color(0xFF2F7D55)),
      (-2.45, 140.0, Color(0xFF3B9264)),
      (-2.85, 120.0, Color(0xFF2A6F4C)),
      (-1.65, 96.0, Color(0xFF3B9264)),
    ];
    for (final (angle, length, color) in leftLeaves) {
      _leaf(canvas, -6 * s, h + 8 * s, length * s, 26 * s, angle + sway, color, s);
    }
    for (final (angle, length, color) in rightLeaves) {
      _leaf(canvas, w + 6 * s, h + 8 * s, length * s, 26 * s, angle - sway, color, s);
    }

    canvas.restore();
  }

  // ------------------------------------------------------------- elements
  void _cloud(Canvas canvas, double x, double y, double k, double opacity) {
    final bounds = Rect.fromLTWH(x - 20 * k, y - 30 * k, 80 * k, 50 * k);
    canvas.saveLayer(bounds, Paint()..color = Color.fromRGBO(0, 0, 0, opacity));
    const white = Color(0xFFFFFFFF);
    _circle(canvas, x, y, 16 * k, white);
    _circle(canvas, x + 18 * k, y - 8 * k, 20 * k, white);
    _circle(canvas, x + 40 * k, y, 15 * k, white);
    _rrect(canvas, x - 14 * k, y - 2 * k, 70 * k, 16 * k, 8 * k, _fill(white));
    canvas.restore();
  }

  void _mountain(Canvas canvas, double w, double g, double s) {
    final b = g - 6 * s;
    const pts = [
      [0.02, -22.0], [0.10, -38.0], [0.16, -52.0], [0.20, -66.0], [0.225, -74.0], [0.245, -64.0], //
      [0.265, -80.0], [0.29, -70.0], [0.31, -84.0], [0.335, -72.0], [0.36, -76.0], [0.40, -58.0],
      [0.47, -40.0], [0.55, -26.0], [0.62, -18.0], [0.70, -10.0],
    ];
    final path = Path()..moveTo(0, b);
    for (final p in pts) {
      path.lineTo(w * p[0], b + p[1] * s);
    }
    path
      ..lineTo(w * 0.75, b)
      ..close();
    canvas.drawPath(path, _linear(Offset(0, b - 84 * s), Offset(0, b), const [Color(0xFF9EC4CC), Color(0xFFC4E2E2)]));

    // Light on the granite peaks
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.205, b - 62 * s)
        ..lineTo(w * 0.225, b - 74 * s)
        ..lineTo(w * 0.24, b - 66 * s)
        ..lineTo(w * 0.265, b - 80 * s)
        ..lineTo(w * 0.29, b - 70 * s)
        ..lineTo(w * 0.31, b - 84 * s)
        ..lineTo(w * 0.335, b - 72 * s)
        ..lineTo(w * 0.345, b - 64 * s)
        ..lineTo(w * 0.31, b - 70 * s)
        ..lineTo(w * 0.27, b - 66 * s)
        ..lineTo(w * 0.235, b - 60 * s)
        ..close(),
      _fill(const Color(0x8CFFFFFF)),
    );
  }

  /// A UMS hall: wings, main block, clock tower and the UMS sign.
  void _hall(Canvas canvas, double bx, double base, double s) {
    const wall = Color(0xFFEDE8DD);
    const front = Color(0xFFF7F4EC);
    const roof = Color(0xFF2E8B7A);
    const glass = Color(0xFF8FC0D6);

    _rrect(canvas, bx - 78 * s, base - 30 * s, 52 * s, 30 * s, 2 * s, _fill(wall));
    _rrect(canvas, bx + 26 * s, base - 30 * s, 52 * s, 30 * s, 2 * s, _fill(wall));
    _rect(canvas, bx - 80 * s, base - 33 * s, 56 * s, 4 * s, roof);
    _rect(canvas, bx + 24 * s, base - 33 * s, 56 * s, 4 * s, roof);
    for (var i = 0; i < 4; i++) {
      for (var j = 0; j < 2; j++) {
        _rect(canvas, bx - 73 * s + i * 12 * s, base - 25 * s + j * 11 * s, 7 * s, 6 * s, glass);
        _rect(canvas, bx + 31 * s + i * 12 * s, base - 25 * s + j * 11 * s, 7 * s, 6 * s, glass);
      }
    }

    _rrect(canvas, bx - 28 * s, base - 54 * s, 56 * s, 54 * s, 3 * s, _fill(front));
    _rect(canvas, bx - 31 * s, base - 58 * s, 62 * s, 5 * s, roof);
    for (var i = 0; i < 4; i++) {
      for (var j = 0; j < 3; j++) {
        _rect(canvas, bx - 22 * s + i * 12 * s, base - 46 * s + j * 12 * s, 8 * s, 7 * s, glass);
      }
    }

    _rrect(canvas, bx - 10 * s, base - 84 * s, 20 * s, 30 * s, 2 * s, _fill(front));
    _rect(canvas, bx - 6 * s, base - 78 * s, 4 * s, 10 * s, glass);
    _rect(canvas, bx + 2 * s, base - 78 * s, 4 * s, 10 * s, glass);
    canvas.drawPath(
      Path()
        ..moveTo(bx - 15 * s, base - 84 * s)
        ..lineTo(bx, base - 100 * s)
        ..lineTo(bx + 15 * s, base - 84 * s)
        ..close(),
      _fill(roof),
    );

    _rrect(canvas, bx - 15 * s, base - 14 * s, 30 * s, 11 * s, 2 * s, _fill(const Color(0xFF127C58)));
    _textCentered(canvas, _text('UMS', 8 * s, Colors.white), bx, base - 8.5 * s);
  }

  /// The mosque: arched hall, teal dome and a minaret.
  void _mosque(Canvas canvas, double mx, double base, double s) {
    const white = Color(0xFFFBFAF6);
    const trim = Color(0xFFE3DED2);
    const arch = Color(0xFF9CCFD4);
    const gold = Color(0xFFC9A227);
    const teal = Color(0xFF2FA79A);

    _rrect(canvas, mx - 30 * s, base - 24 * s, 60 * s, 24 * s, 2 * s, _fill(white));
    for (var i = 0; i < 5; i++) {
      final x = mx - 24 * s + i * 11 * s;
      canvas.drawPath(
        Path()
          ..moveTo(x, base)
          ..lineTo(x, base - 10 * s)
          ..arcTo(Rect.fromCircle(center: Offset(x + 3.5 * s, base - 10 * s), radius: 3.5 * s), math.pi, math.pi, false)
          ..lineTo(x + 7 * s, base)
          ..close(),
        _fill(arch),
      );
    }
    _rect(canvas, mx - 32 * s, base - 27 * s, 64 * s, 4 * s, trim);

    _rect(canvas, mx - 14 * s, base - 33 * s, 28 * s, 7 * s, const Color(0xFFF3F0E8));
    canvas.drawPath(
      Path()
        ..moveTo(mx - 17 * s, base - 33 * s)
        ..cubicTo(mx - 17 * s, base - 58 * s, mx + 17 * s, base - 58 * s, mx + 17 * s, base - 33 * s)
        ..close(),
      _linear(Offset(mx - 17 * s, 0), Offset(mx + 17 * s, 0), const [teal, Color(0xFF5CC8B8), Color(0xFF1E8577)], const [0, 0.45, 1]),
    );
    _rect(canvas, mx - 0.8 * s, base - 64 * s, 1.6 * s, 10 * s, gold);
    _circle(canvas, mx, base - 64 * s, 2.2 * s, gold);

    final nx = mx + 44 * s;
    _rect(canvas, nx - 4 * s, base - 78 * s, 8 * s, 78 * s, white);
    _rect(canvas, nx - 6 * s, base - 58 * s, 12 * s, 3 * s, trim);
    _rect(canvas, nx - 2 * s, base - 50 * s, 4 * s, 6 * s, arch);
    canvas.drawPath(
      Path()
        ..moveTo(nx - 5 * s, base - 78 * s)
        ..quadraticBezierTo(nx, base - 96 * s, nx + 5 * s, base - 78 * s)
        ..close(),
      _fill(teal),
    );
    _rect(canvas, nx - 0.6 * s, base - 101 * s, 1.2 * s, 6 * s, gold);
  }

  void _palm(Canvas canvas, double x, double base, double height, double lean, double s) {
    canvas.drawPath(
      Path()
        ..moveTo(x, base)
        ..quadraticBezierTo(x + lean * 0.3, base - height * 0.6, x + lean, base - height),
      Paint()
        ..color = const Color(0xFF8A6A47)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 * s
        ..strokeCap = StrokeCap.round,
    );
    final tx = x + lean;
    final ty = base - height;
    final frond = _fill(const Color(0xFF3E9A64));
    for (final a in const [-2.6, -2.0, -1.2, -0.5, 0.2]) {
      final c = math.cos(a);
      final sn = math.sin(a);
      canvas.drawPath(
        Path()
          ..moveTo(tx, ty)
          ..quadraticBezierTo(tx + c * 10 * s, ty + sn * 14 * s - 2 * s, tx + c * 18 * s, ty + sn * 10 * s + 8 * s)
          ..quadraticBezierTo(tx + c * 8 * s, ty + sn * 6 * s + 3 * s, tx, ty)
          ..close(),
        frond,
      );
    }
  }

  void _treeCluster(Canvas canvas, double x, double y, double r, Color dark, Color light) {
    _circle(canvas, x, y, r, dark);
    _circle(canvas, x - r * 0.45, y + r * 0.2, r * 0.7, light);
    _circle(canvas, x + r * 0.5, y + r * 0.25, r * 0.65, light);
  }

  void _bigTree(Canvas canvas, double x, double base, double r, double s) {
    _rect(canvas, x - 3 * s, base - r * 1.2, 6 * s, r * 1.2, const Color(0xFF7A5A3A));
    _circle(canvas, x, base - r * 1.5, r, const Color(0xFF3E9A64));
    _circle(canvas, x - r * 0.6, base - r * 1.15, r * 0.7, const Color(0xFF358B59));
    _circle(canvas, x + r * 0.6, base - r * 1.2, r * 0.72, const Color(0xFF4FAE73));
    _circle(canvas, x + r * 0.1, base - r * 1.95, r * 0.6, const Color(0xFF57B077));
  }

  /// A bush with flowers; each flower is [dx, dy, colour index] in units of r.
  void _bush(Canvas canvas, double x, double y, double r, List<List<double>> flowers) {
    _circle(canvas, x - r * 0.7, y, r * 0.75, const Color(0xFF3E9A64));
    _circle(canvas, x + r * 0.7, y, r * 0.7, const Color(0xFF3E9A64));
    _circle(canvas, x, y - r * 0.35, r, const Color(0xFF4FAE73));
    for (final f in flowers) {
      _circle(canvas, x + f[0] * r, y + f[1] * r, r * 0.13, f[2] == 0 ? const Color(0xFFF7B5C9) : const Color(0xFFFFE08A));
    }
  }

  /// A glowing treasure chest: the rewards waiting on campus.
  void _chest(Canvas canvas, double cx, double cy, double k, double t) {
    final glowCentre = Offset(cx, cy - 10 * k);
    final glow = 0.5 + 0.3 * math.sin(t * _tau * 20);
    canvas.drawCircle(
      glowCentre,
      34 * k,
      Paint()
        ..shader = ui.Gradient.radial(
          glowCentre,
          34 * k,
          [Color.fromRGBO(255, 224, 120, 0.9 * glow), const Color.fromRGBO(255, 224, 120, 0)],
        ),
    );
    _rrect(canvas, cx - 20 * k, cy - 14 * k, 40 * k, 22 * k, 3 * k, _fill(const Color(0xFF8A5A2B)));
    canvas.drawPath(
      Path()
        ..moveTo(cx - 20 * k, cy - 14 * k)
        ..quadraticBezierTo(cx, cy - 32 * k, cx + 20 * k, cy - 14 * k)
        ..close(),
      _fill(const Color(0xFFA86C33)),
    );
    const band = Color(0xFFE7B53C);
    _rect(canvas, cx - 20 * k, cy - 15 * k, 40 * k, 3 * k, band);
    _rect(canvas, cx - 13 * k, cy - 26 * k, 3 * k, 34 * k, band);
    _rect(canvas, cx + 10 * k, cy - 26 * k, 3 * k, 34 * k, band);
    _rrect(canvas, cx - 4 * k, cy - 16 * k, 8 * k, 9 * k, 2 * k, _fill(const Color(0xFFF6D36B)));
  }

  void _signpost(Canvas canvas, double px, double base, double s) {
    _rect(canvas, px - 2.5 * s, base - 70 * s, 5 * s, 70 * s, const Color(0xFF7A5A3A));
    final boards = const ['MASJID UMS', 'BEACH', 'LIBRARY'];
    for (var i = 0; i < boards.length; i++) {
      final y = base - 66 * s + i * 16 * s;
      final bw = 58 * s;
      final bh = 12 * s;
      final x0 = px - bw + 4 * s;
      canvas.drawPath(
        Path()
          ..moveTo(x0, y + bh / 2)
          ..lineTo(x0 + 7 * s, y)
          ..lineTo(x0 + bw, y)
          ..lineTo(x0 + bw, y + bh)
          ..lineTo(x0 + 7 * s, y + bh)
          ..close(),
        _fill(const Color(0xFFA57E55)),
      );
      _textCentered(canvas, _text(boards[i], 6.4 * s, const Color(0xFFFFF8EC)), x0 + bw / 2 + 3 * s, y + bh / 2 + 0.5 * s);
    }
  }

  /// A map pin with an icon, and its shadow on the ground.
  void _pin(Canvas canvas, double x, double y, double r, IconData icon) {
    canvas.drawOval(
      Rect.fromCenter(center: Offset(x, y + r * 2.0), width: r * 1.1, height: r * 0.36),
      _fill(const Color(0x2E000000)),
    );
    final pin = Path()
      ..moveTo(x, y + r * 1.7)
      ..cubicTo(x - r * 0.4, y + r * 1.1, x - r, y + r * 0.6, x - r, y)
      ..arcTo(Rect.fromCircle(center: Offset(x, y), radius: r), math.pi, math.pi, false)
      ..cubicTo(x + r, y + r * 0.6, x + r * 0.4, y + r * 1.1, x, y + r * 1.7)
      ..close();
    canvas.drawPath(pin, _linear(Offset(0, y - r), Offset(0, y + r * 1.7), const [Color(0xFF22A877), Color(0xFF0E6A49)]));
    canvas.drawPath(
      pin,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.14,
    );
    _circle(canvas, x, y, r * 0.62, Colors.white);
    final glyph = _text(
      String.fromCharCode(icon.codePoint),
      r * 0.9,
      const Color(0xFF127C58),
      weight: FontWeight.normal,
      fontFamily: icon.fontFamily,
      package: icon.fontPackage,
    );
    _textCentered(canvas, glyph, x, y);
  }

  /// A four-point sparkle that fades in and out.
  void _twinkle(Canvas canvas, double x, double y, double r, double t, double phase) {
    final v = (math.sin(t * _tau * 24 + phase) + 1) / 2;
    if (v < 0.05) return;
    final k = r * (0.6 + 0.4 * v);
    canvas.drawPath(
      Path()
        ..moveTo(x, y - k)
        ..quadraticBezierTo(x, y, x + k, y)
        ..quadraticBezierTo(x, y, x, y + k)
        ..quadraticBezierTo(x, y, x - k, y)
        ..quadraticBezierTo(x, y, x, y - k)
        ..close(),
      _fill(Color.fromRGBO(255, 236, 150, v)),
    );
  }

  void _leaf(Canvas canvas, double x, double y, double length, double width, double angle, Color color, double s) {
    canvas.save();
    canvas.translate(x, y);
    canvas.rotate(angle);
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(length * 0.5, -width, length, 0)
        ..quadraticBezierTo(length * 0.5, width, 0, 0)
        ..close(),
      _fill(color),
    );
    canvas.drawLine(
      Offset.zero,
      Offset(length * 0.92, 0),
      Paint()
        ..color = const Color(0x40FFFFFF)
        ..strokeWidth = 1.2 * s,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CampusScenePainter oldDelegate) =>
      oldDelegate.horizon != horizon || oldDelegate.zoom != zoom || oldDelegate.animation != animation;
}

// ===================================================================== logo

/// The UMSQuest badge: a green map pin with a mountain inside and a gold
/// star, matching the pins on the campus scene.
class UmsQuestLogo extends StatelessWidget {
  const UmsQuestLogo({super.key, this.size = 64});

  /// Width of the pin itself; the widget is a little larger to fit the star.
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size * 1.3,
      height: size * 1.55,
      child: CustomPaint(painter: _LogoPainter(size)),
    );
  }
}

class _LogoPainter extends CustomPainter {
  _LogoPainter(this.pinWidth);

  final double pinWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final r = pinWidth / 2;
    final cx = size.width * 0.46;
    final top = pinWidth * 0.16;
    final cy = top + r;
    final tip = top + pinWidth * 1.28;

    final pin = Path()
      ..moveTo(cx, tip)
      ..cubicTo(cx - r * 0.5, cy + r * 0.95, cx - r, cy + r * 0.55, cx - r, cy)
      ..arcTo(Rect.fromCircle(center: Offset(cx, cy), radius: r), math.pi, math.pi, false)
      ..cubicTo(cx + r, cy + r * 0.55, cx + r * 0.5, cy + r * 0.95, cx, tip)
      ..close();

    // Soft shadow under the pin
    canvas.drawPath(
      pin.shift(Offset(0, pinWidth * 0.06)),
      Paint()
        ..color = const Color(0x590F5037)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, pinWidth * 0.08),
    );
    canvas.drawPath(
      pin,
      Paint()..shader = ui.Gradient.linear(Offset(0, top), Offset(0, tip), const [Color(0xFF2BB47F), Color(0xFF0D6447)]),
    );
    canvas.drawPath(
      pin,
      Paint()
        ..color = const Color(0xF2FFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = pinWidth * 0.045,
    );

    // Mountain inside a round window
    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: Offset(cx, cy), radius: r * 0.68)));
    canvas.drawRect(Rect.fromCircle(center: Offset(cx, cy), radius: r), Paint()..color = const Color(0xFFE9F8F0));
    canvas.drawPath(
      Path()
        ..moveTo(cx - r * 0.75, cy + r * 0.5)
        ..lineTo(cx - r * 0.22, cy - r * 0.18)
        ..lineTo(cx, cy + r * 0.08)
        ..lineTo(cx + r * 0.24, cy - r * 0.32)
        ..lineTo(cx + r * 0.8, cy + r * 0.5)
        ..close(),
      Paint()..color = const Color(0xFF16946A),
    );
    canvas.drawPath(
      Path()
        ..moveTo(cx + r * 0.24, cy - r * 0.32)
        ..lineTo(cx + r * 0.1, cy - r * 0.12)
        ..lineTo(cx + r * 0.2, cy - r * 0.15)
        ..lineTo(cx + r * 0.27, cy - r * 0.08)
        ..lineTo(cx + r * 0.36, cy - r * 0.15)
        ..close(),
      Paint()..color = Colors.white,
    );
    canvas.restore();

    // Gold star badge
    final sx = cx + r * 0.78;
    final sy = top + r * 0.18;
    final sr = r * 0.36;
    canvas.drawCircle(Offset(sx, sy), sr, Paint()..color = const Color(0xFF0F5A43));
    canvas.drawCircle(
      Offset(sx, sy),
      sr,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = pinWidth * 0.035,
    );
    final star = Path();
    for (var i = 0; i < 8; i++) {
      final a = -math.pi / 2 + i * math.pi / 4;
      final rr = i.isOdd ? sr * 0.24 : sr * 0.68;
      final p = Offset(sx + math.cos(a) * rr, sy + math.sin(a) * rr);
      if (i == 0) {
        star.moveTo(p.dx, p.dy);
      } else {
        star.lineTo(p.dx, p.dy);
      }
    }
    star.close();
    canvas.drawPath(star, Paint()..color = const Color(0xFFFFD45C));
  }

  @override
  bool shouldRepaint(covariant _LogoPainter oldDelegate) => oldDelegate.pinWidth != pinWidth;
}

/// "UMSQuest" in two greens with a white outline, readable over the sky.
class UmsQuestWordmark extends StatelessWidget {
  const UmsQuestWordmark({super.key, this.fontSize = 40});

  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final base = TextStyle(fontSize: fontSize, fontWeight: FontWeight.w900, letterSpacing: -0.5, height: 1.1);
    return Stack(
      children: [
        Text(
          'UMSQuest',
          style: base.copyWith(
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = fontSize * 0.14
              ..strokeJoin = StrokeJoin.round
              ..color = const Color(0xEBFFFFFF),
          ),
        ),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: 'UMS', style: base.copyWith(color: const Color(0xFF0A4F38))),
              TextSpan(text: 'Quest', style: base.copyWith(color: const Color(0xFF15936A))),
            ],
          ),
        ),
      ],
    );
  }
}
