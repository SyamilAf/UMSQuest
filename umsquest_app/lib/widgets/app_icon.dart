import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'icon_paths.g.dart';

/// The app's icon widget: use it instead of [Icon] everywhere.
///
/// It draws the Material icon from its outline in Dart code
/// (icon_paths.g.dart) rather than from the icon font. A release build keeps
/// only the icons used at that moment in its font, and a Shorebird patch
/// can't change the font, so an icon first used in a patch would show
/// whatever sits at that place in the old font (a squid for the Quests
/// target, a pump for Profile). Outlines in code ship in a patch.
///
/// Looks and sizes exactly like [Icon]: the same IconTheme size, colour,
/// opacity and shadows, the same square box, mirrored for right-to-left
/// when the icon asks for it, and hidden from screen readers unless it has
/// a [semanticLabel]. An icon without an outline falls back to [Icon] (and
/// says so in debug builds: run `python tool/gen_icon_paths.py`).
class AppIcon extends StatelessWidget {
  const AppIcon(
    this.icon, {
    super.key,
    this.size,
    this.color,
    this.shadows,
    this.semanticLabel,
    this.textDirection,
  });

  final IconData? icon;
  final double? size;
  final Color? color;
  final List<Shadow>? shadows;
  final String? semanticLabel;
  final TextDirection? textDirection;

  @override
  Widget build(BuildContext context) {
    final icon = this.icon;
    final outline = icon == null ? null : outlineOf(icon);
    if (icon == null || outline == null) {
      return Icon(
        icon,
        size: size,
        color: color,
        shadows: shadows,
        semanticLabel: semanticLabel,
        textDirection: textDirection,
      );
    }

    final iconTheme = IconTheme.of(context);
    final tentativeSize = size ?? iconTheme.size ?? kDefaultFontSize;
    final iconSize = (iconTheme.applyTextScaling ?? false) ? MediaQuery.textScalerOf(context).scale(tentativeSize) : tentativeSize;
    var iconColor = color ?? iconTheme.color!;
    final opacity = iconTheme.opacity ?? 1.0;
    if (opacity != 1.0) iconColor = iconColor.withValues(alpha: iconColor.a * opacity);
    final mirror = icon.matchTextDirection && (textDirection ?? Directionality.of(context)) == TextDirection.rtl;

    return Semantics(
      label: semanticLabel,
      child: ExcludeSemantics(
        child: SizedBox(
          width: iconSize,
          height: iconSize,
          child: CustomPaint(
            painter: _OutlinePainter(outline, iconColor, shadows ?? iconTheme.shadows, mirror),
          ),
        ),
      ),
    );
  }

  static final Map<int, Path> _outlines = {};
  static final Set<int> _reported = {};

  /// [icon]'s outline in a 512 x 512 box (y down), or null when it isn't a
  /// Material icon with a generated outline.
  static Path? outlineOf(IconData icon) {
    if (icon.fontFamily != 'MaterialIcons' || icon.fontPackage != null) return null;
    final cached = _outlines[icon.codePoint];
    if (cached != null) return cached;
    final data = iconPaths[icon.codePoint];
    if (data == null) {
      if (kDebugMode && _reported.add(icon.codePoint)) {
        FlutterError.reportError(FlutterErrorDetails(
          exception: 'Icon 0x${icon.codePoint.toRadixString(16)} has no outline, so a Shorebird patch would draw '
              'the wrong symbol on Android. Run: python tool/gen_icon_paths.py',
          library: 'AppIcon',
        ));
      }
      return null;
    }
    return _outlines[icon.codePoint] = _parse(data);
  }

  /// Paints [icon] on [canvas] in a [size] square centred on [center], the
  /// same as an [Icon] of that size (map pins and scenes drawn on a canvas).
  /// Falls back to the icon font when there's no outline.
  static void paintCentered(Canvas canvas, IconData icon, Offset center, double size, Color color) {
    final outline = outlineOf(icon);
    if (outline == null) {
      final painter = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
          text: String.fromCharCode(icon.codePoint),
          style: TextStyle(fontSize: size, fontFamily: icon.fontFamily, package: icon.fontPackage, color: color, height: 1),
        ),
      )..layout();
      painter.paint(canvas, Offset(center.dx - painter.width / 2, center.dy - painter.height / 2));
      return;
    }
    canvas.save();
    canvas.translate(center.dx - size / 2, center.dy - size / 2);
    canvas.drawPath(_scaled(outline, size, mirror: false), Paint()..color = color);
    canvas.restore();
  }

  static Path _scaled(Path outline, double size, {required bool mirror}) {
    final k = size / 512;
    final matrix = Matrix4.diagonal3Values(mirror ? -k : k, k, 1);
    if (mirror) matrix.setTranslationRaw(size, 0, 0);
    return outline.transform(matrix.storage);
  }

  /// Reads the generated outline format: M, L, C and Q with absolute points,
  /// and Z.
  static Path _parse(String data) {
    final path = Path();
    final tokens = RegExp(r'[MLCQZ]|-?[0-9]*\.?[0-9]+(?:e-?[0-9]+)?').allMatches(data).map((m) => m.group(0)!);
    String? command;
    final numbers = <double>[];

    void flush() {
      final n = numbers;
      switch (command) {
        case 'M':
          path.moveTo(n[0], n[1]);
          for (var i = 2; i + 1 < n.length; i += 2) {
            path.lineTo(n[i], n[i + 1]);
          }
        case 'L':
          for (var i = 0; i + 1 < n.length; i += 2) {
            path.lineTo(n[i], n[i + 1]);
          }
        case 'C':
          for (var i = 0; i + 5 < n.length; i += 6) {
            path.cubicTo(n[i], n[i + 1], n[i + 2], n[i + 3], n[i + 4], n[i + 5]);
          }
        case 'Q':
          // TrueType style: off-curve points with implied on-curve points
          // halfway between them, ending on the last point.
          final count = n.length ~/ 2;
          for (var i = 0; i < count - 1; i++) {
            final cx = n[i * 2], cy = n[i * 2 + 1];
            final last = i == count - 2;
            final ex = last ? n[i * 2 + 2] : (cx + n[i * 2 + 2]) / 2;
            final ey = last ? n[i * 2 + 3] : (cy + n[i * 2 + 3]) / 2;
            path.quadraticBezierTo(cx, cy, ex, ey);
          }
        case 'Z':
          path.close();
      }
      numbers.clear();
    }

    for (final token in tokens) {
      if (RegExp(r'[MLCQZ]').hasMatch(token)) {
        flush();
        command = token;
      } else {
        numbers.add(double.parse(token));
      }
    }
    flush();
    return path;
  }
}

class _OutlinePainter extends CustomPainter {
  _OutlinePainter(this.outline, this.color, this.shadows, this.mirror);

  final Path outline;
  final Color color;
  final List<Shadow>? shadows;
  final bool mirror;

  @override
  void paint(Canvas canvas, Size size) {
    final path = AppIcon._scaled(outline, size.width, mirror: mirror);
    for (final shadow in shadows ?? const <Shadow>[]) {
      canvas.drawPath(
        path.shift(shadow.offset),
        Paint()
          ..color = shadow.color
          ..maskFilter = shadow.blurRadius > 0 ? MaskFilter.blur(BlurStyle.normal, shadow.blurSigma) : null,
      );
    }
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_OutlinePainter old) =>
      old.outline != outline || old.color != color || !listEquals(old.shadows, shadows) || old.mirror != mirror;
}
