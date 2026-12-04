import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../widgets/map_marker_art.dart';

// The navigation trail on the web map (flutter_map), drawn to look like the
// mobile map's trail: a soft green glow that gently pulses, a dark-green
// edge, a bright core and a thin shine (same colours and widths), with the
// same ">>" chevrons sliding towards the destination and gold star coins
// along the way (the same art, from map_marker_art.dart).

/// Pixels per second the chevrons slide (mobile: 2.4 px every 70 ms).
const double _chevronSpeed = 2.4 / 0.07;
const double _chevronSpacing = 46;
const double _coinSpacing = 170;

/// The trail's images, drawn once per screen density.
class TrailArt {
  const TrailArt({required this.chevron, required this.coin});

  final ui.Image chevron;
  final ui.Image coin;

  static Future<TrailArt> create(double pixelRatio) async {
    final chevron = await createTrailChevron(pixelRatio: pixelRatio);
    final coin = await createTrailCoin(pixelRatio: pixelRatio);
    return TrailArt(chevron: await _decode(chevron.bytes), coin: await _decode(coin.bytes));
  }

  static Future<ui.Image> _decode(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }

  void dispose() {
    chevron.dispose();
    coin.dispose();
  }
}

/// How bright the glow is at [seconds] (mobile: 0.45 + 0.2 * sin(tick / 6),
/// one tick every 70 ms).
double trailGlowOpacity(double seconds) => 0.45 + 0.2 * math.sin(seconds / 0.42);

/// The glow under the trail. flutter_map lines can't be blurred, so two
/// wide, see-through lines stand in for the mobile map's blurred one.
List<Polyline<Object>> trailGlowLines(List<LatLng> points, double opacity) => [
      Polyline(
        points: points,
        strokeWidth: 30,
        color: const Color(0xFF34D399).withValues(alpha: opacity * 0.4),
        strokeCap: StrokeCap.round,
        strokeJoin: StrokeJoin.round,
      ),
      Polyline(
        points: points,
        strokeWidth: 20,
        color: const Color(0xFF34D399).withValues(alpha: opacity * 0.75),
        strokeCap: StrokeCap.round,
        strokeJoin: StrokeJoin.round,
      ),
    ];

/// The solid trail: edge, core and shine.
List<Polyline<Object>> trailCoreLines(List<LatLng> points) => [
      Polyline(
        points: points,
        strokeWidth: 12,
        color: const Color(0xFF0B6B49),
        strokeCap: StrokeCap.round,
        strokeJoin: StrokeJoin.round,
      ),
      Polyline(
        points: points,
        strokeWidth: 8,
        color: const Color(0xFF2BC07E),
        strokeCap: StrokeCap.round,
        strokeJoin: StrokeJoin.round,
      ),
      Polyline(
        points: points,
        strokeWidth: 2.2,
        color: const Color(0xFFC9F7DF).withValues(alpha: 0.85),
        strokeCap: StrokeCap.round,
        strokeJoin: StrokeJoin.round,
      ),
    ];

/// Chevrons that slide along [points] towards the last one, and coins that
/// stay upright. A flutter_map layer: put it in FlutterMap's children.
class TrailArrowsLayer extends StatelessWidget {
  const TrailArrowsLayer({super.key, required this.points, required this.clock, required this.art, this.speed = 1});

  final List<LatLng> points;

  /// How fast the chevrons slide, relative to walking.
  final double speed;

  /// Seconds since the trail appeared; each change repaints (not rebuilds).
  final ValueListenable<double> clock;
  final TrailArt art;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    // Screen positions, rotation included, so chevrons line up with the
    // trail however the map is turned and coins stay upright.
    final screen = [for (final p in points) camera.latLngToScreenOffset(p)];
    return IgnorePointer(
      child: CustomPaint(
        size: Size.infinite,
        painter: _TrailArrowsPainter(points: screen, clock: clock, art: art, speed: speed),
      ),
    );
  }
}

class _TrailArrowsPainter extends CustomPainter {
  _TrailArrowsPainter({required this.points, required this.clock, required this.art, required this.speed})
      : super(repaint: clock);

  final List<Offset> points;
  final double speed;
  final ValueListenable<double> clock;
  final TrailArt art;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final visible = (Offset.zero & size).inflate(40);
    final paint = Paint()..filterQuality = FilterQuality.medium;
    final chevronSrc = Rect.fromLTWH(0, 0, art.chevron.width.toDouble(), art.chevron.height.toDouble());
    final coinSrc = Rect.fromLTWH(0, 0, art.coin.width.toDouble(), art.coin.height.toDouble());

    var length = 0.0;
    for (var i = 0; i < points.length - 1; i++) {
      length += (points[i + 1] - points[i]).distance;
    }

    // Moving exactly one spacing then wrapping looks like an endless flow.
    final offset = (clock.value * _chevronSpeed * speed) % _chevronSpacing;
    _along(_chevronSpacing, offset, length, (at, angle) {
      if (!visible.contains(at)) return;
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..rotate(angle)
        ..drawImageRect(art.chevron, chevronSrc, Rect.fromCenter(center: Offset.zero, width: 22, height: 14), paint)
        ..restore();
    });

    // Coins, kept clear of the player and the destination pin.
    _along(_coinSpacing, _coinSpacing / 2, length - 40, (at, _) {
      if (!visible.contains(at)) return;
      canvas.drawImageRect(art.coin, coinSrc, Rect.fromCenter(center: at, width: 40, height: 40), paint);
    });
  }

  /// Calls [draw] every [step] pixels along the trail, starting [start]
  /// pixels in and stopping at [end], with the direction of travel there.
  void _along(double step, double start, double end, void Function(Offset at, double angle) draw) {
    var target = start;
    var walked = 0.0;
    for (var i = 0; i < points.length - 1 && target <= end; i++) {
      final a = points[i];
      final b = points[i + 1];
      final segment = b - a;
      final length = segment.distance;
      if (length == 0) continue;
      final angle = math.atan2(segment.dy, segment.dx);
      while (target <= walked + length && target <= end) {
        draw(a + segment * ((target - walked) / length), angle);
        target += step;
      }
      walked += length;
    }
  }

  @override
  bool shouldRepaint(covariant _TrailArrowsPainter oldDelegate) =>
      !listEquals(oldDelegate.points, points) || oldDelegate.art != art || oldDelegate.speed != speed;
}
