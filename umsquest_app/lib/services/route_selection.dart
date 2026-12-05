import 'dart:math' as math;
import 'dart:ui' show Offset, Rect, Size;

import 'package:flutter/foundation.dart';

import 'directions_service.dart';
import 'route_options.dart';

/// The route-selection step between "Navigate" and navigation: the travel
/// mode and which of its route options is chosen. The preview panel and the
/// map both listen, so a card tap and a tap on a route line stay in step.
/// Shared by the phone map and the web maps.
class RouteSelection extends ChangeNotifier {
  /// Starts on [_mode] (the last one used) with its fastest route.
  RouteSelection(this._options, this._mode) {
    _listen(_options);
  }

  RouteOptions _options;
  TravelMode _mode;
  int _index = 0;
  bool _disposed = false;

  /// Goes up whenever the map should fit the routes again: another mode,
  /// the options for this mode arriving, or a retry. Not on picking another
  /// route of the same mode (the map stays put then).
  int get fitVersion => _fitVersion;
  int _fitVersion = 0;

  RouteOptions get options => _options;
  TravelMode get mode => _mode;

  /// Whether this mode's routes are still loading.
  bool get loading => !_options.isLoaded(_mode);

  /// This mode's options once loaded, fastest first.
  RouteAlternatives? get alternatives => _options.alternativesFor(_mode);

  /// The routes for this mode (empty while loading or when there's none).
  List<TravelRoute> get routes => alternatives?.routes ?? const [];

  int get selectedIndex => _index;

  /// The chosen route (the fastest unless the player picked another).
  TravelRoute? get selected {
    final list = routes;
    return list.isEmpty ? null : list[_index.clamp(0, list.length - 1)];
  }

  void selectMode(TravelMode mode) {
    if (mode == _mode) return;
    _mode = mode;
    _index = 0;
    _fitVersion++;
    _notify();
  }

  void selectRoute(int index) {
    if (index == _index || index < 0 || index >= routes.length) return;
    _index = index;
    _notify();
  }

  /// New options after a failed request ("Try again").
  void retry(RouteOptions fresh) {
    _options = fresh;
    _index = 0;
    _fitVersion++;
    _listen(fresh);
    _notify();
  }

  void _listen(RouteOptions options) {
    for (final mode in TravelMode.values) {
      if (options.isLoaded(mode)) continue;
      options.whenLoaded(mode).then((_) {
        if (_disposed || !identical(options, _options)) return;
        if (mode == _mode) _fitVersion++;
        _notify();
      });
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// "6 min · 450 m", the label next to a route on the map.
String routeSummary(TravelRoute route) =>
    '${formatTravelTime(route.distanceMeters, route.metersPerSecond)} · ${formatDistance(route.distanceMeters)}';

/// Where a route's label goes: the point its tail touches, and whether the
/// bubble hangs below that point (tail up) instead of standing on it.
class RouteLabelSpot {
  const RouteLabelSpot(this.at, {this.below = false});

  final RoutePoint at;
  final bool below;
}

/// Metres per screen pixel at [lat] and map [zoom]. Mapbox maps use 512 px
/// tiles; flutter_map uses 256.
double metersPerPixel(double lat, double zoom, {double tileSize = 512}) =>
    40075016.686 * math.cos(lat * math.pi / 180) / (tileSize * math.pow(2, zoom));

/// Where to put each route's label (bubbles of [sizes], in screen pixels,
/// tail included) on a north-up map at [metersPerPixel]: on a stretch where
/// the route runs apart from the others, so it's clear which line it names,
/// with the bubble above or below the line, wherever it hides the least of
/// any route, stays clear of the player and the place pin ([from], [to])
/// and of the other labels, and stays inside the routes' area. The chosen
/// route ([selectedIndex]) picks first.
List<RouteLabelSpot> routeLabelSpots(
  List<TravelRoute> routes, {
  required int selectedIndex,
  required List<Size> sizes,
  required double metersPerPixel,
  RoutePoint? from,
  RoutePoint? to,
}) {
  if (routes.isEmpty) return const [];
  final origin = routes.first.points.first;
  const metersPerDegree = 111320.0;
  final k = math.cos(origin.lat * math.pi / 180) * metersPerDegree;
  final mpp = metersPerPixel <= 0 ? 1.0 : metersPerPixel;
  Offset px(RoutePoint p) => Offset((p.lng - origin.lng) * k / mpp, -(p.lat - origin.lat) * metersPerDegree / mpp);
  RoutePoint geo(Offset o) => RoutePoint(origin.lat - o.dy * mpp / metersPerDegree, origin.lng + o.dx * mpp / k);

  // Every route as points ~3 px apart: what a bubble may hide.
  final lines = [for (final route in routes) _densePx([for (final p in route.points) px(p)], 3)];
  // The player and the place pin, which stand up from their points.
  final pins = <Rect>[
    if (from != null) Rect.fromCenter(center: px(from) + const Offset(0, -20), width: 44, height: 60),
    if (to != null) Rect.fromCenter(center: px(to) + const Offset(0, -28), width: 44, height: 68),
  ];
  // The area the camera fits (the routes, the player and the place) plus a
  // little of its padding: a bubble outside it may be off screen.
  var area = Rect.fromPoints(lines.first.first, lines.first.first);
  for (final line in lines) {
    for (final o in line) {
      area = area.expandToInclude(Rect.fromPoints(o, o));
    }
  }
  for (final p in [from, to]) {
    if (p != null) area = area.expandToInclude(Rect.fromPoints(px(p), px(p)));
  }
  area = Rect.fromLTRB(area.left - 34, area.top - 50, area.right + 34, area.bottom + 18);

  const tail = 7.0;
  final placed = <Rect>[];
  final result = List<RouteLabelSpot?>.filled(routes.length, null);
  final order = [
    if (selectedIndex >= 0 && selectedIndex < routes.length) selectedIndex,
    for (var i = 0; i < routes.length; i++)
      if (i != selectedIndex) i,
  ];
  for (final i in order) {
    final size = i < sizes.length ? sizes[i] : const Size(110, 34);
    final samples = [for (final p in _samplesAlong(routes[i].points, 50)) px(p)];
    var best = RouteLabelSpot(routes[i].points[routes[i].points.length ~/ 2]);
    var bestBox = Rect.zero;
    var bestCost = double.infinity;
    for (var s = 0; s < samples.length; s++) {
      final along = samples.length == 1 ? 0.5 : s / (samples.length - 1);
      if (samples.length > 2 && (along < 0.06 || along > 0.94)) continue;
      final at = samples[s];
      // How far this point is from the other routes (clear enough at 24 px).
      var apart = 24.0;
      for (var j = 0; j < lines.length; j++) {
        if (j == i) continue;
        for (final o in lines[j]) {
          apart = math.min(apart, (o - at).distance);
        }
      }
      for (final below in const [false, true]) {
        final box = below
            ? Rect.fromLTWH(at.dx - size.width / 2, at.dy, size.width, size.height)
            : Rect.fromLTWH(at.dx - size.width / 2, at.dy - size.height, size.width, size.height);
        // The bubble without its tail: the line may touch the tail.
        final body = below
            ? Rect.fromLTRB(box.left + 1, box.top + tail, box.right - 1, box.bottom - 1)
            : Rect.fromLTRB(box.left + 1, box.top + 1, box.right - 1, box.bottom - tail);
        var hidden = 0;
        for (final line in lines) {
          for (final o in line) {
            if (body.contains(o)) hidden++;
          }
        }
        var cost = hidden * 3 * 6.0; // pixels of route under the bubble
        for (final pin in pins) {
          if (pin.overlaps(box)) cost += 400 + _overlapArea(pin, box) * 0.5;
        }
        for (final other in placed) {
          final grown = other.inflate(3);
          if (grown.overlaps(box)) cost += 2000 + _overlapArea(grown, box);
        }
        cost += (math.max(0, area.left - box.left) + math.max(0, box.right - area.right) +
                math.max(0, area.top - box.top) + math.max(0, box.bottom - area.bottom)) *
            30;
        if (routes.length > 1) cost -= apart * 4;
        cost -= (1 - (along - 0.5).abs() * 2) * 8; // a little towards the middle
        if (below) cost += 2;
        if (cost < bestCost) {
          bestCost = cost;
          best = RouteLabelSpot(geo(at), below: below);
          bestBox = box;
        }
      }
    }
    result[i] = best;
    placed.add(bestBox);
  }
  return [for (final spot in result) spot!];
}

/// [path] (screen pixels) as points at most [step] px apart.
List<Offset> _densePx(List<Offset> path, double step) {
  if (path.length < 2) return path;
  final out = <Offset>[];
  for (var i = 0; i < path.length - 1; i++) {
    final a = path[i];
    final b = path[i + 1];
    final n = math.max(1, ((b - a).distance / step).ceil());
    for (var t = 0; t < n; t++) {
      out.add(Offset.lerp(a, b, t / n)!);
    }
  }
  out.add(path.last);
  return out;
}

double _overlapArea(Rect a, Rect b) {
  final o = a.intersect(b);
  return o.width <= 0 || o.height <= 0 ? 0 : o.width * o.height;
}

/// [count] points evenly spaced along [path].
List<RoutePoint> _samplesAlong(List<RoutePoint> path, int count) {
  if (path.length < 2) return path;
  final lengths = <double>[0];
  for (var i = 0; i < path.length - 1; i++) {
    lengths.add(lengths.last + DirectionsService.distanceBetween(path[i], path[i + 1]));
  }
  final total = lengths.last;
  if (total == 0) return [path.first];
  final out = <RoutePoint>[];
  var segment = 0;
  for (var k = 0; k < count; k++) {
    final at = total * k / (count - 1);
    while (segment < path.length - 2 && lengths[segment + 1] < at) {
      segment++;
    }
    final span = lengths[segment + 1] - lengths[segment];
    final t = span == 0 ? 0.0 : ((at - lengths[segment]) / span).clamp(0.0, 1.0);
    final a = path[segment];
    final b = path[segment + 1];
    out.add(RoutePoint(a.lat + (b.lat - a.lat) * t, a.lng + (b.lng - a.lng) * t));
  }
  return out;
}

/// The corners of a box around every route plus the player and the place:
/// (south-west, north-east).
(RoutePoint, RoutePoint) routeBounds(List<TravelRoute> routes, RoutePoint from, RoutePoint to) {
  var minLat = math.min(from.lat, to.lat), maxLat = math.max(from.lat, to.lat);
  var minLng = math.min(from.lng, to.lng), maxLng = math.max(from.lng, to.lng);
  for (final route in routes) {
    for (final p in route.points) {
      minLat = math.min(minLat, p.lat);
      maxLat = math.max(maxLat, p.lat);
      minLng = math.min(minLng, p.lng);
      maxLng = math.max(maxLng, p.lng);
    }
  }
  return (RoutePoint(minLat, minLng), RoutePoint(maxLat, maxLng));
}
