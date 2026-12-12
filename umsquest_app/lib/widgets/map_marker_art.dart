import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'quest_marker.dart';
import 'app_icon.dart';

/// Game-style marker images for the campus map, drawn in Dart (no asset
/// files). Everything is drawn in logical pixels and multiplied by the
/// phone's pixel ratio, so markers are the same size on every phone and use
/// iconSize 1.0 on the map.
///
/// Pins are anchored at their tip (IconAnchor.BOTTOM) with [pinAnchorOffset]
/// pushing the image down so the tip, not the ground shadow under it, sits
/// on the exact coordinate.

/// How a pin looks, from plain landmark to quest states.
enum PinStyle {
  /// A place with nothing to do yet: green.
  explore,

  /// Has a quest the player can start now: gold with a red "!".
  quest,

  /// Has a special quest: purple with a gold star.
  special,

  /// Every quest here is done: green with a gold check.
  completed,

  /// Only locked quests here: grey with a lock.
  locked,

  /// The place is closed for now: grey with a red construction badge.
  closed,
}

/// Picks the pin style for a set of quest states ('available', 'special',
/// 'completed', 'locked'). An empty list is a plain landmark.
PinStyle pinStyleForStates(Iterable<String?> states) {
  final list = states.toList();
  if (list.isEmpty) return PinStyle.explore;
  if (list.any((s) => s == 'special')) return PinStyle.special;
  if (list.any((s) => s == null || s == 'available')) return PinStyle.quest;
  if (list.every((s) => s == 'completed')) return PinStyle.completed;
  if (list.every((s) => s == 'locked')) return PinStyle.locked;
  // A mix of completed and locked: the player has done what they can.
  return PinStyle.completed;
}

/// Colour of the pulsing ring drawn on the ground under quest pins.
Color? pinPulseColor(PinStyle style) {
  switch (style) {
    case PinStyle.quest:
      return const Color(0xFFF59E0B);
    case PinStyle.special:
      return const Color(0xFF8B5CF6);
    case PinStyle.explore:
    case PinStyle.completed:
    case PinStyle.locked:
    case PinStyle.closed:
      return null;
  }
}

/// Logical pixels between the bottom of a pin image and the pin's tip.
const double pinAnchorOffset = 7;

const double _pinW = 64;
const double _pinH = 70;
const double _tipY = _pinH - pinAnchorOffset;

class _PinColors {
  const _PinColors(this.top, this.bottom, this.icon);
  final Color top;
  final Color bottom;
  final Color icon;
}

_PinColors _colorsFor(PinStyle style) {
  switch (style) {
    case PinStyle.explore:
      return const _PinColors(Color(0xFF2BB47F), Color(0xFF0D6447), Color(0xFF127C58));
    case PinStyle.quest:
      return const _PinColors(Color(0xFFFFD45C), Color(0xFFE08A00), Color(0xFFB45309));
    case PinStyle.special:
      return const _PinColors(Color(0xFFB794F6), Color(0xFF5B21B6), Color(0xFF6D28D9));
    case PinStyle.completed:
      return const _PinColors(Color(0xFF34C77B), Color(0xFF138A4E), Color(0xFF15803D));
    case PinStyle.locked:
      return const _PinColors(Color(0xFFB4BAC4), Color(0xFF6B7280), Color(0xFF6B7280));
    case PinStyle.closed:
      return const _PinColors(Color(0xFFA8AFBA), Color(0xFF5B6270), Color(0xFF5B6270));
  }
}

/// The bike badge on a bike rental place's pin.
enum PinBikeBadge {
  none,

  /// A small bike on the pin's top-left.
  small,

  /// Bigger and glowing, while the player is choosing or using a bike.
  highlighted,
}

/// A map pin for a landmark or a quest: [icon] in a white window on a
/// coloured teardrop, a status badge, a soft shadow and, for quests,
/// sparkles and a glowing ring on the ground. Bike rental places also get
/// a [bikeBadge].
Future<Uint8List> createPinImage({
  required IconData icon,
  required PinStyle style,
  required double pixelRatio,
  PinBikeBadge bikeBadge = PinBikeBadge.none,
}) {
  return _render(_pinW, _pinH, pixelRatio, (canvas) {
    final colors = _colorsFor(style);
    const cx = _pinW / 2;
    const r = 19.0;
    const cy = _tipY - r * 1.65;
    final active = style == PinStyle.quest || style == PinStyle.special;

    // Ground: a glowing ring for active quests, and a soft contact shadow.
    if (active) {
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(cx, _tipY), width: 40, height: 13),
        Paint()..color = colors.bottom.withValues(alpha: 0.22),
      );
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(cx, _tipY), width: 40, height: 13),
        Paint()
          ..color = colors.top.withValues(alpha: 0.9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(cx, _tipY), width: 22, height: 7),
      Paint()
        ..color = const Color(0x55000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6),
    );

    final pin = Path()
      ..moveTo(cx, _tipY)
      ..cubicTo(cx - r * 0.45, cy + r * 1.05, cx - r, cy + r * 0.6, cx - r, cy)
      ..arcTo(Rect.fromCircle(center: const Offset(cx, cy), radius: r), math.pi, math.pi, false)
      ..cubicTo(cx + r, cy + r * 0.6, cx + r * 0.45, cy + r * 1.05, cx, _tipY)
      ..close();

    // Drop shadow, body, white rim.
    canvas.drawPath(
      pin.shift(const Offset(0, 2.5)),
      Paint()
        ..color = const Color(0x40000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
    );
    canvas.drawPath(
      pin,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, cy - r),
          const Offset(0, _tipY),
          [colors.top, colors.bottom],
        ),
    );
    canvas.drawPath(
      pin,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6,
    );

    // Gloss on the top-left of the head.
    canvas.drawArc(
      Rect.fromCircle(center: const Offset(cx, cy), radius: r - 4),
      math.pi * 1.05,
      math.pi * 0.45,
      false,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );

    // White window with the icon.
    canvas.drawCircle(const Offset(cx, cy), r * 0.66, Paint()..color = Colors.white);
    _drawIcon(canvas, icon, r * 0.86, colors.icon, const Offset(cx, cy));

    // Status badge on the top-right.
    const badge = Offset(cx + r * 0.78, cy - r * 0.78);
    switch (style) {
      case PinStyle.quest:
        _badge(canvas, badge, const Color(0xFFEF4444), text: '!');
      case PinStyle.special:
        _badge(canvas, badge, const Color(0xFFF2B705), icon: Icons.star_rounded);
      case PinStyle.completed:
        _badge(canvas, badge, const Color(0xFFF2B705), icon: Icons.check_rounded);
      case PinStyle.locked:
        _badge(canvas, badge, const Color(0xFF4B5563), icon: Icons.lock_rounded);
      case PinStyle.closed:
        _badge(canvas, badge, const Color(0xFFDC2626), icon: Icons.construction_rounded);
      case PinStyle.explore:
        break;
    }

    // Sparkles around quests that can be played (not where the bike
    // badge sits).
    if (active) {
      final sparkle = style == PinStyle.special ? const Color(0xFFFDE68A) : const Color(0xFFFFF3B0);
      if (bikeBadge == PinBikeBadge.none) {
        _sparkle(canvas, const Offset(cx - r - 5, cy - r + 2), 6, sparkle);
        _sparkle(canvas, const Offset(cx - r + 2, cy - r - 7), 3.6, Colors.white);
      }
      _sparkle(canvas, const Offset(cx + r + 6, cy + 6), 4.5, sparkle);
    }

    // Bike rental: a bike badge on the top-left.
    const bike = Offset(cx - r * 0.78, cy - r * 0.78);
    const bikeBlue = Color(0xFF0284C7);
    switch (bikeBadge) {
      case PinBikeBadge.none:
        break;
      case PinBikeBadge.small:
        _badge(canvas, bike, bikeBlue, icon: Icons.pedal_bike_rounded);
      case PinBikeBadge.highlighted:
        canvas.drawCircle(
          bike,
          15,
          Paint()
            ..color = const Color(0xFF38BDF8).withValues(alpha: 0.55)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
        );
        canvas.drawCircle(bike.translate(0, 1), 11.5, Paint()..color = const Color(0x40000000));
        canvas.drawCircle(bike, 11.5, Paint()..color = Colors.white);
        canvas.drawCircle(bike, 9.6, Paint()..color = bikeBlue);
        _drawIcon(canvas, Icons.pedal_bike_rounded, 14, Colors.white, bike);
    }
  });
}

/// The player: a navigation arrow in a white ring, with a light beam showing
/// the direction of travel and a dashed range ring. The map rotates the
/// whole image with iconRotate, so the arrow and beam point "up" here.
Future<Uint8List> createPlayerImage({required double pixelRatio}) {
  const size = 96.0;
  return _render(size, size, pixelRatio, (canvas) {
    const c = Offset(size / 2, size / 2);
    const green = Color(0xFF127C58);

    // Range ring: soft fill and a dashed edge.
    canvas.drawCircle(c, 40, Paint()..color = green.withValues(alpha: 0.10));
    final dash = Paint()
      ..color = green.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    const dashes = 28;
    for (var i = 0; i < dashes; i++) {
      final a = i * 2 * math.pi / dashes;
      canvas.drawArc(Rect.fromCircle(center: c, radius: 40), a, math.pi / dashes, false, dash);
    }

    // Direction beam.
    const spread = 0.42;
    final beam = Path()
      ..moveTo(c.dx, c.dy)
      ..arcTo(Rect.fromCircle(center: c, radius: 38), -math.pi / 2 - spread, spread * 2, false)
      ..close();
    canvas.drawPath(
      beam,
      Paint()
        ..shader = ui.Gradient.linear(
          c,
          Offset(c.dx, c.dy - 38),
          [green.withValues(alpha: 0.55), green.withValues(alpha: 0.0)],
        ),
    );

    // Body: shadow, white ring, green disc.
    canvas.drawCircle(
      c.translate(0, 1.5),
      15,
      Paint()
        ..color = const Color(0x40000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
    );
    canvas.drawCircle(c, 15, Paint()..color = Colors.white);
    canvas.drawCircle(
      c,
      12,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(c.dx, c.dy - 12),
          Offset(c.dx, c.dy + 12),
          const [Color(0xFF24AC7A), Color(0xFF0D6447)],
        ),
    );

    // Navigation arrow.
    final arrow = Path()
      ..moveTo(c.dx, c.dy - 7.5)
      ..lineTo(c.dx + 6, c.dy + 6.5)
      ..lineTo(c.dx, c.dy + 3.5)
      ..lineTo(c.dx - 6, c.dy + 6.5)
      ..close();
    canvas.drawPath(arrow, Paint()..color = Colors.white);
  });
}

/// Logical pixels between the bottom of the explorer image and the centre of
/// its ground ring (the player's exact position).
const double explorerAnchorOffset = 18;

/// The player during navigation: a green game piece standing on a glowing
/// ground ring, drawn upright so it looks like a character on the tilted
/// 2.5D map (it doesn't rotate; the camera turns with the player instead).
Future<Uint8List> createExplorerImage({required double pixelRatio}) {
  const w = 84.0;
  const h = 100.0;
  return _render(w, h, pixelRatio, (canvas) {
    const cx = w / 2;
    const ground = h - explorerAnchorOffset;

    // Glowing ground ring (an ellipse, so it reads as lying on the map).
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(cx, ground), width: 76, height: 28),
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(cx, ground),
          38,
          [const Color(0xFF34D399).withValues(alpha: 0.55), const Color(0xFF34D399).withValues(alpha: 0.08)],
        ),
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(cx, ground), width: 76, height: 28),
      Paint()
        ..color = const Color(0xFF10B981)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(cx, ground), width: 44, height: 16),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    // Contact shadow.
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(cx, ground), width: 30, height: 10),
      Paint()
        ..color = const Color(0x55000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );

    // The game piece: base, body, head.
    const baseY = ground - 2;
    final body = Path()
      ..moveTo(cx - 15, baseY)
      ..cubicTo(cx - 15, baseY - 8, cx - 6, baseY - 16, cx - 7, baseY - 30)
      ..lineTo(cx + 7, baseY - 30)
      ..cubicTo(cx + 6, baseY - 16, cx + 15, baseY - 8, cx + 15, baseY)
      ..close();
    final bodyPaint = Paint()
      ..shader = ui.Gradient.linear(
        const Offset(cx - 15, 0),
        const Offset(cx + 15, 0),
        const [Color(0xFF34C77B), Color(0xFF15936A), Color(0xFF0B5A3E)],
        const [0, 0.45, 1],
      );
    final outline = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeJoin = StrokeJoin.round;

    canvas.drawOval(Rect.fromCenter(center: const Offset(cx, baseY), width: 34, height: 11), Paint()..color = const Color(0xFF0B5A3E));
    canvas.drawOval(Rect.fromCenter(center: const Offset(cx, baseY), width: 34, height: 11), outline);
    canvas.drawPath(body, bodyPaint);
    canvas.drawPath(body, outline);

    // Collar ring.
    canvas.drawOval(Rect.fromCenter(center: const Offset(cx, baseY - 30), width: 22, height: 7), Paint()..color = const Color(0xFF0D6447));
    canvas.drawOval(Rect.fromCenter(center: const Offset(cx, baseY - 30), width: 22, height: 7), outline);

    // Head with a gloss highlight.
    const head = Offset(cx, baseY - 42);
    canvas.drawCircle(
      head,
      12,
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(cx - 4, baseY - 46),
          16,
          const [Color(0xFF4ADE80), Color(0xFF15936A), Color(0xFF0B5A3E)],
          const [0, 0.55, 1],
        ),
    );
    canvas.drawCircle(head, 12, outline);
    canvas.drawCircle(const Offset(cx - 4, baseY - 46), 3.2, Paint()..color = Colors.white.withValues(alpha: 0.8));

    // Gold star emblem on the body.
    final star = Path();
    const sc = Offset(cx, baseY - 14);
    for (var i = 0; i < 10; i++) {
      final a = -math.pi / 2 + i * math.pi / 5;
      final rr = i.isEven ? 5.2 : 2.3;
      final p = Offset(sc.dx + math.cos(a) * rr, sc.dy + math.sin(a) * rr);
      if (i == 0) {
        star.moveTo(p.dx, p.dy);
      } else {
        star.lineTo(p.dx, p.dy);
      }
    }
    star.close();
    canvas.drawPath(star, Paint()..color = const Color(0xFFFFD45C));
  });
}

/// A PNG plus its pixel size, for images added to the map style.
class StyleImage {
  const StyleImage(this.bytes, this.width, this.height);
  final Uint8List bytes;
  final int width;
  final int height;
}

/// A double chevron (">>") that lies flat on the trail and slides along it.
/// It points to +x, which the map lines up with the route's direction.
Future<StyleImage> createTrailChevron({required double pixelRatio}) async {
  const w = 22.0;
  const h = 14.0;
  final bytes = await _render(w, h, pixelRatio, (canvas) {
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final glow = Paint()
      ..color = const Color(0xFFB9F5D8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6);
    for (final x in const [4.0, 12.0]) {
      final chevron = Path()
        ..moveTo(x, 2.5)
        ..lineTo(x + 5.5, h / 2)
        ..lineTo(x, h - 2.5);
      canvas.drawPath(chevron, glow);
      canvas.drawPath(chevron, paint);
    }
  });
  return StyleImage(bytes, (w * pixelRatio).ceil(), (h * pixelRatio).ceil());
}

/// A gold star coin standing along the trail, like collectables in a game.
Future<StyleImage> createTrailCoin({required double pixelRatio}) async {
  const size = 40.0;
  final bytes = await _render(size, size, pixelRatio, (canvas) {
    const c = Offset(size / 2, size / 2);
    // Soft golden glow.
    canvas.drawCircle(
      c,
      19,
      Paint()
        ..shader = ui.Gradient.radial(c, 19, [const Color(0x99FFE08A), const Color(0x00FFE08A)]),
    );
    // Coin with rim.
    canvas.drawCircle(
      c,
      12.5,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(size / 2, size / 2 - 12.5),
          const Offset(size / 2, size / 2 + 12.5),
          const [Color(0xFFFFE9A3), Color(0xFFF2B705), Color(0xFFD08A00)],
          const [0, 0.5, 1],
        ),
    );
    canvas.drawCircle(
      c,
      12.5,
      Paint()
        ..color = const Color(0xFFFFF6D6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.drawCircle(
      c,
      9,
      Paint()
        ..color = const Color(0xFFB57200)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    // Four-point star.
    const r = 7.2;
    final star = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(star, Paint()..color = Colors.white);
  });
  return StyleImage(bytes, (size * pixelRatio).ceil(), (size * pixelRatio).ceil());
}

/// Route colours in the route-selection step: the chosen route is the trail
/// (its own greens); the other options are a grey line under it.
class RouteLineColors {
  static Color line(bool dark) => dark ? const Color(0xFF71857D) : const Color(0xFF98A4AE);
  static Color casing(bool dark) => dark ? const Color(0xFF16241F) : Colors.white;
}

/// Campus shortcuts on the map: a faint dashed line for each active one, and
/// on a route a small badge where each shortcut starts.
class ShortcutArt {
  // Campus shortcuts on the map look like a walkway: a pale path with a
  // soft green edge (a pale-green path for covered walkways), and stairs as
  // steps: the path cut into rungs that show the edge between them.

  /// The green edge on both sides of the path.
  static Color edge(bool dark) => dark ? const Color(0xFF6EE7B7) : const Color(0xFF0B6B49);
  static double edgeOpacity(bool dark) => dark ? 0.4 : 0.5;

  /// The path itself.
  static Color path(bool dark, {bool covered = false}) => covered
      ? (dark ? const Color(0xFF3E6B5B) : const Color(0xFFDDF3EA))
      : (dark ? const Color(0xFF55685F) : const Color(0xFFFFFCF2));

  /// Stairs: rung and gap, in line widths (Mapbox's unit).
  static const steps = [0.45, 0.45];

  /// Widths by zoom: thin at the campus overview, a real path up close.
  /// (zoom, width) pairs.
  static const edgeWidths = [(15, 2.2), (17, 6.5), (19, 12.0)];
  static const pathWidths = [(15, 0.9), (17, 3.6), (19, 7.5)];

  /// The widths at zoom 17 (the flat web fallback map, which can't scale them).
  static double get edgeWidth => edgeWidths[1].$2;
  static double get pathWidth => pathWidths[1].$2;

  /// A Mapbox zoom expression for [stops].
  static List<Object> widthByZoom(List<(int, double)> stops) => [
        'interpolate',
        ['exponential', 1.5],
        ['zoom'],
        for (final (zoom, width) in stops) ...[zoom, width],
      ];

  /// Mapbox expression: the path colour for the feature's 'type'.
  static List<Object> pathColorByType(bool dark) => [
        'match',
        ['get', 'type'],
        'covered_walkway',
        css(path(dark, covered: true)),
        css(path(dark)),
      ];

  /// An opaque colour as Mapbox expressions take it: '#rrggbb'.
  static String css(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
  static const badgeSize = 28.0;
  static Color badgeFill(bool dark) => dark ? const Color(0xFF10201A) : Colors.white;
  static const badgeRing = Color(0xFF0B6B49);
  static Color badgeIcon(bool dark) => dark ? const Color(0xFF2BC07E) : const Color(0xFF0B6B49);
  static IconData icon(bool stairs) => stairs ? Icons.stairs_rounded : Icons.route_rounded;
}

/// The badge where a shortcut starts on a route: a stairs or path icon in a
/// white disc with the trail's dark-green ring.
Future<StyleImage> createShortcutBadge({required bool stairs, required bool dark, required double pixelRatio}) async {
  const size = ShortcutArt.badgeSize;
  final bytes = await _render(size, size, pixelRatio, (canvas) {
    const c = Offset(size / 2, size / 2);
    canvas.drawCircle(c + const Offset(0, 1), 11.5, Paint()..color = const Color(0x40000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2));
    canvas.drawCircle(c, 11.5, Paint()..color = ShortcutArt.badgeFill(dark));
    canvas.drawCircle(
      c,
      11.5,
      Paint()
        ..color = ShortcutArt.badgeRing
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );
    _drawIcon(canvas, ShortcutArt.icon(stairs), 15, ShortcutArt.badgeIcon(dark), c);
  });
  return StyleImage(bytes, (size * pixelRatio).ceil(), (size * pixelRatio).ceil());
}

/// The same badge as a widget (the flat web fallback map).
class ShortcutBadge extends StatelessWidget {
  const ShortcutBadge({super.key, required this.stairs, required this.dark});

  final bool stairs;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 23,
      height: 23,
      decoration: BoxDecoration(
        color: ShortcutArt.badgeFill(dark),
        shape: BoxShape.circle,
        border: Border.all(color: ShortcutArt.badgeRing, width: 2.2),
        boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 3, offset: Offset(0, 1))],
      ),
      alignment: Alignment.center,
      child: AppIcon(ShortcutArt.icon(stairs), size: 14, color: ShortcutArt.badgeIcon(dark)),
    );
  }
}

/// The "6 min · 450 m" bubble next to a route in the route-selection step,
/// with a small tail at the bottom centre (anchor it there), or at the top
/// centre when it hangs [below] its point. The chosen route's label is
/// trail green; the others are plain cards. Its size is [routeLabelSize].
Future<StyleImage> createRouteLabel(
  String text, {
  required bool selected,
  required bool dark,
  required double pixelRatio,
  bool below = false,
}) async {
  final background = selected ? const Color(0xFF0B6B49) : (dark ? const Color(0xFF1B2C25) : Colors.white);
  final border = selected ? const Color(0xFF2BC07E) : (dark ? const Color(0xFF3B4F47) : const Color(0xFFCBD5E1));
  final foreground = selected ? Colors.white : (dark ? const Color(0xFFEFF7F2) : const Color(0xFF1F2937));
  final painter = _routeLabelPainter(text, selected: selected, color: foreground);
  final size = _routeLabelSizeFor(painter);
  final w = size.width;
  final h = size.height;
  final bytes = await _render(w, h, pixelRatio, (canvas) {
    // Tail down: bubble on top, the tail's tip [_labelShadowRoom] above the
    // bottom. Tail up: the tip at the top, the bubble under it.
    final body = below
        ? RRect.fromLTRBR(_labelShadowRoom, _labelTail + 1, w - _labelShadowRoom, h - _labelShadowRoom + 1, const Radius.circular(9))
        : RRect.fromLTRBR(_labelShadowRoom, 1, w - _labelShadowRoom, h - _labelTail - _labelShadowRoom + 1, const Radius.circular(9));
    final bubble = Path()..addRRect(body);
    if (below) {
      bubble
        ..moveTo(w / 2 - 6, body.top + 0.5)
        ..lineTo(w / 2, 1)
        ..lineTo(w / 2 + 6, body.top + 0.5)
        ..close();
    } else {
      bubble
        ..moveTo(w / 2 - 6, body.bottom - 0.5)
        ..lineTo(w / 2, h - _labelShadowRoom)
        ..lineTo(w / 2 + 6, body.bottom - 0.5)
        ..close();
    }
    canvas.drawShadow(bubble, Colors.black, 2, false);
    canvas.drawPath(bubble, Paint()..color = background);
    canvas.drawRRect(
      body.deflate(0.6),
      Paint()
        ..color = border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    painter.paint(canvas, Offset(_labelShadowRoom + _labelPadX, body.top + _labelPadY));
  });
  painter.dispose();
  return StyleImage(bytes, (w * pixelRatio).ceil(), (h * pixelRatio).ceil());
}

/// The size of [createRouteLabel]'s bubble for [text], tail included, in
/// logical pixels: what the label placement keeps clear of the routes.
Size routeLabelSize(String text, {required bool selected}) {
  final painter = _routeLabelPainter(text, selected: selected, color: Colors.black);
  final size = _routeLabelSizeFor(painter);
  painter.dispose();
  return size;
}

const _labelPadX = 9.0;
const _labelPadY = 5.0;
const _labelTail = 6.0;
const _labelShadowRoom = 3.0;

TextPainter _routeLabelPainter(String text, {required bool selected, required Color color}) => TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: text,
        style: TextStyle(fontSize: 12.5, fontWeight: selected ? FontWeight.w900 : FontWeight.w700, color: color, height: 1.1),
      ),
    )..layout();

Size _routeLabelSizeFor(TextPainter painter) => Size(
      painter.width + _labelPadX * 2 + _labelShadowRoom * 2,
      painter.height + _labelPadY * 2 + _labelTail + _labelShadowRoom,
    );

/// A stop on the tour preview map, drawn like a [GameCoin] (DESIGN.md,
/// "Stat tile"): the App Theme's colour lit from the top left, a white
/// ring, a darker edge under it and a gloss, with the stop's number ([text])
/// or the tour's start or end flag ([icon]). Anchor it at its centre.
Future<StyleImage> createTourStopImage({String? text, IconData? icon, required double pixelRatio}) async {
  const size = 44.0;
  const r = 15.0;
  final fill = AppColors.readableOn(AppColors.brandGreen, Colors.white, minContrast: 3);
  final edge = Color.lerp(fill, Colors.black, 0.4)!;
  final bytes = await _render(size, size, pixelRatio, (canvas) {
    // The centre sits 2px up, so the coin and its edge balance on the point.
    const c = Offset(size / 2, size / 2 - 2);
    canvas.drawCircle(
      c.translate(0, 5),
      r + 2,
      Paint()
        ..color = const Color(0x40000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawCircle(c.translate(0, 3), r + 2, Paint()..color = edge);
    canvas.drawCircle(c, r + 2, Paint()..color = Colors.white);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = ui.Gradient.linear(
          c.translate(-r, -r),
          c.translate(r, r),
          [Color.lerp(fill, Colors.white, 0.3)!, fill, Color.lerp(fill, Colors.black, 0.15)!],
          const [0, 0.5, 1],
        ),
    );
    canvas.drawOval(
      Rect.fromCenter(center: c.translate(0, -r * 0.58), width: r, height: r * 0.42),
      Paint()..color = Colors.white.withValues(alpha: 0.35),
    );
    if (text != null) {
      final painter = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontSize: text.length > 1 ? 13 : 15,
            fontWeight: FontWeight.w900,
            color: Colors.white,
            height: 1,
            shadows: const [Shadow(color: Color(0x4D000000), offset: Offset(0, 1))],
          ),
        ),
      )..layout();
      painter.paint(canvas, Offset(c.dx - painter.width / 2, c.dy - painter.height / 2));
      painter.dispose();
    } else if (icon != null) {
      _drawIcon(canvas, icon, 17, Colors.white, c);
    }
  });
  return StyleImage(bytes, (size * pixelRatio).ceil(), (size * pixelRatio).ceil());
}

// ------------------------------------------------------------------ helpers

Future<Uint8List> _render(double width, double height, double pixelRatio, void Function(Canvas canvas) draw) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.scale(pixelRatio);
  draw(canvas);
  final picture = recorder.endRecording();
  final image = await picture.toImage((width * pixelRatio).ceil(), (height * pixelRatio).ceil());
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  picture.dispose();
  image.dispose();
  return bytes!.buffer.asUint8List();
}

/// From the icon's outline, not the icon font (see AppIcon).
void _drawIcon(Canvas canvas, IconData icon, double size, Color color, Offset center) {
  AppIcon.paintCentered(canvas, icon, center, size, color);
}

void _badge(Canvas canvas, Offset at, Color color, {String? text, IconData? icon}) {
  canvas.drawCircle(at.translate(0, 1), 8.5, Paint()..color = const Color(0x33000000));
  canvas.drawCircle(at, 8.5, Paint()..color = Colors.white);
  canvas.drawCircle(at, 6.8, Paint()..color = color);
  if (icon != null) {
    _drawIcon(canvas, icon, 10.5, Colors.white, at);
  } else if (text != null) {
    final painter = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: text,
        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Colors.white, height: 1),
      ),
    )..layout();
    painter.paint(canvas, Offset(at.dx - painter.width / 2, at.dy - painter.height / 2));
  }
}

void _sparkle(Canvas canvas, Offset at, double r, Color color) {
  final path = Path()
    ..moveTo(at.dx, at.dy - r)
    ..quadraticBezierTo(at.dx, at.dy, at.dx + r, at.dy)
    ..quadraticBezierTo(at.dx, at.dy, at.dx, at.dy + r)
    ..quadraticBezierTo(at.dx, at.dy, at.dx - r, at.dy)
    ..quadraticBezierTo(at.dx, at.dy, at.dx, at.dy - r)
    ..close();
  canvas.drawPath(
    path,
    Paint()
      ..color = const Color(0x55000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1),
  );
  canvas.drawPath(path, Paint()..color = color);
}

/// The icon a quest's own pin shows (its mode: GPS, photo, quiz...).
IconData questPinIcon(String? mode) => questCategoryIcon(mode);
