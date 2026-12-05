import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'directions_service.dart';

/// Reads the paths of one Mapbox Streets vector tile (the protobuf
/// "Mapbox Vector Tile" format): only what the app needs, the line features
/// of the 'road' layer with their class and type.
///
/// Small on purpose (no package, so it ships in a Shorebird patch).
class VectorTilePaths {
  VectorTilePaths._();

  /// The 'road' layer's lines in tile [x], [y] at zoom [z], as lat/lng
  /// points, each with its 'class' and 'type' (e.g. path / steps).
  static List<TilePath> decode(Uint8List bytes, int z, int x, int y) {
    final out = <TilePath>[];
    final tile = _Reader(bytes);
    while (!tile.done) {
      final (field, wire) = tile.key();
      if (field == 3 && wire == 2) {
        _layer(tile.bytes(), z, x, y, out);
      } else {
        tile.skip(wire);
      }
    }
    return out;
  }

  static void _layer(Uint8List bytes, int z, int x, int y, List<TilePath> out) {
    String? name;
    var extent = 4096;
    final keys = <String>[];
    final values = <Object?>[];
    final features = <Uint8List>[];
    final layer = _Reader(bytes);
    while (!layer.done) {
      final (field, wire) = layer.key();
      switch ((field, wire)) {
        case (1, 2):
          name = layer.string();
          // Mapbox writes the name first: skip other layers early.
          if (name != 'road') return;
        case (2, 2):
          features.add(layer.bytes());
        case (3, 2):
          keys.add(layer.string());
        case (4, 2):
          values.add(_value(layer.bytes()));
        case (5, 0):
          extent = layer.varint();
        default:
          layer.skip(wire);
      }
    }
    if (name != 'road') return;
    for (final f in features) {
      int? id;
      var type = 0;
      final tags = <int>[];
      final geometry = <int>[];
      final feature = _Reader(f);
      while (!feature.done) {
        final (field, wire) = feature.key();
        switch ((field, wire)) {
          case (1, 0):
            id = feature.varint();
          case (2, 2):
            tags.addAll(feature.packed());
          case (3, 0):
            type = feature.varint();
          case (4, 2):
            geometry.addAll(feature.packed());
          default:
            feature.skip(wire);
        }
      }
      if (type != 2) continue; // lines only
      final props = <String, Object?>{};
      for (var i = 0; i + 1 < tags.length; i += 2) {
        if (tags[i] < keys.length && tags[i + 1] < values.length) props[keys[tags[i]]] = values[tags[i + 1]];
      }
      for (final line in _lines(geometry, extent, z, x, y)) {
        if (line.length >= 2) out.add(TilePath(id, props['class']?.toString(), props['type']?.toString(), line));
      }
    }
  }

  static Object? _value(Uint8List bytes) {
    final r = _Reader(bytes);
    Object? v;
    while (!r.done) {
      final (field, wire) = r.key();
      switch ((field, wire)) {
        case (1, 2):
          v = r.string();
        case (4, 0) || (5, 0):
          v = r.varint();
        case (6, 0):
          final n = r.varint();
          v = (n >> 1) ^ -(n & 1);
        case (7, 0):
          v = r.varint() != 0;
        default:
          r.skip(wire);
      }
    }
    return v;
  }

  /// MoveTo / LineTo commands to lat/lng lines.
  static List<List<RoutePoint>> _lines(List<int> g, int extent, int z, int x, int y) {
    final lines = <List<RoutePoint>>[];
    var cx = 0, cy = 0, i = 0;
    List<RoutePoint>? line;
    RoutePoint at(int px, int py) {
      final n = math.pow(2, z).toDouble();
      final lng = (x + px / extent) / n * 360 - 180;
      final m = math.pi * (1 - 2 * (y + py / extent) / n);
      final lat = math.atan((math.exp(m) - math.exp(-m)) / 2) * 180 / math.pi;
      return RoutePoint(lat, lng);
    }

    while (i < g.length) {
      final command = g[i] & 0x7, count = g[i] >> 3;
      i++;
      if (command == 7) continue; // ClosePath
      for (var k = 0; k < count && i + 1 < g.length; k++) {
        cx += (g[i] >> 1) ^ -(g[i] & 1);
        cy += (g[i + 1] >> 1) ^ -(g[i + 1] & 1);
        i += 2;
        if (command == 1) {
          line = [];
          lines.add(line);
        }
        line?.add(at(cx, cy));
      }
    }
    return lines;
  }

  /// The tile at [z] holding [p].
  static (int x, int y) tileOf(RoutePoint p, int z) {
    final n = math.pow(2, z).toDouble();
    final x = ((p.lng + 180) / 360 * n).floor();
    final r = p.lat * math.pi / 180;
    final y = ((1 - math.log(math.tan(r) + 1 / math.cos(r)) / math.pi) / 2 * n).floor();
    return (x, y);
  }
}

/// One line of a tile's 'road' layer.
class TilePath {
  const TilePath(this.id, this.cls, this.type, this.points);

  final int? id;
  final String? cls;
  final String? type;
  final List<RoutePoint> points;

  bool get isSteps => cls == 'path' && type == 'steps';
}

/// A minimal protobuf reader.
class _Reader {
  _Reader(this._b);

  final Uint8List _b;
  int _i = 0;

  bool get done => _i >= _b.length;

  (int field, int wire) key() {
    final k = varint();
    return (k >> 3, k & 0x7);
  }

  int varint() {
    var result = 0, shift = 0;
    while (true) {
      final b = _b[_i++];
      // Values past 2^53 don't occur here (ids, counts, coordinates).
      result += (b & 0x7f) * math.pow(2, shift).toInt();
      if (b < 0x80) return result;
      shift += 7;
    }
  }

  Uint8List bytes() {
    final n = varint();
    final out = Uint8List.sublistView(_b, _i, _i + n);
    _i += n;
    return out;
  }

  String string() => utf8.decode(bytes(), allowMalformed: true);

  List<int> packed() {
    final r = _Reader(bytes());
    return [for (; !r.done;) r.varint()];
  }

  void skip(int wire) {
    switch (wire) {
      case 0:
        varint();
      case 1:
        _i += 8;
      case 2:
        _i += varint();
      case 5:
        _i += 4;
      default:
        throw FormatException('wire type $wire');
    }
  }
}
