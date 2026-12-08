import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'directions_service.dart';
import '../models/localized_text.dart';

// Campus shortcuts: walking paths that Mapbox's map data is missing (stairs,
// footpaths, covered walkways), drawn by admins in the admin portal
// (Firestore campusPaths). Only the active ones are used, and only for
// walking.
//
// Shortcuts connect where they share a point: the admin portal snaps a
// point onto another shortcut's point, so connected shortcuts have exactly
// the same coordinates there. Here, points within [ShortcutGraph.matchMeters]
// count as the same spot. Nothing else connects them: two shortcuts that only
// look connected on the map (an end near the other's line, but not on one of
// its points) stay apart.
//
// This file has no Mapbox code, so the network is the same on Android and
// the web.

/// The kinds of shortcut, as the admin portal stores them.
enum ShortcutType {
  stairs('stairs', 0.7),
  footpath('footpath', DirectionsService.walkingSpeed),
  coveredWalkway('covered_walkway', DirectionsService.walkingSpeed);

  const ShortcutType(this.key, this.metersPerSecond);

  /// The Firestore value.
  final String key;

  /// Walking speed along it: slower on stairs (up or down alike, since the
  /// points don't say which way is up).
  final double metersPerSecond;

  /// Unknown types count as a footpath, as in the admin portal.
  static ShortcutType fromKey(Object? key) =>
      values.firstWhere((t) => t.key == key, orElse: () => ShortcutType.footpath);
}

/// One active shortcut (campusPaths/{id}).
class CampusShortcut {
  const CampusShortcut({required this.id, required this.name, required this.type, required this.points});

  final String id;
  final String name;
  final ShortcutType type;

  /// In the order the admin drew them (walkable both ways).
  final List<RoutePoint> points;

  /// Null unless it's active (only an explicit true counts, as in the admin
  /// portal) and has at least two valid points.
  static CampusShortcut? fromFirestore(String id, Map<String, dynamic> data) {
    if (data['active'] != true) return null;
    final raw = data['points'];
    if (raw is! List) return null;
    final points = <RoutePoint>[];
    for (final p in raw) {
      if (p is! Map) continue;
      final lat = p['lat'];
      final lng = p['lng'];
      if (lat is! num || lng is! num) continue;
      final la = lat.toDouble();
      final ln = lng.toDouble();
      if (!la.isFinite || !ln.isFinite || la.abs() > 90 || ln.abs() > 180) continue;
      points.add(RoutePoint(la, ln));
    }
    if (points.length < 2) return null;
    final name = data['name'];
    return CampusShortcut(
      id: id,
      name: name is String && name.trim().isNotEmpty ? name.trim() : tr('Shortcut', 'Jalan pintas'),
      type: ShortcutType.fromKey(data['type']),
      points: List.unmodifiable(points),
    );
  }
}

/// A place in the network where a walk can enter, leave or change
/// shortcut: a shortcut's end, or a point two or more shortcuts share.
class ShortcutNode {
  const ShortcutNode({required this.index, required this.at, required this.shortcutIds, required this.isEnd});

  /// Position in [ShortcutGraph.nodes].
  final int index;
  final RoutePoint at;

  /// The shortcuts that pass through or end here.
  final Set<String> shortcutIds;

  /// Some shortcut starts or ends here.
  final bool isEnd;

  /// Two or more shortcuts meet here.
  bool get isJunction => shortcutIds.length > 1;
}

/// The piece of one shortcut between two neighbouring nodes, in one
/// direction (every piece is in the graph both ways).
class ShortcutEdge {
  const ShortcutEdge({
    required this.from,
    required this.to,
    required this.shortcut,
    required this.points,
    required this.meters,
    required this.seconds,
  });

  /// Node indexes.
  final int from;
  final int to;
  final CampusShortcut shortcut;

  /// From [from] to [to], starting and ending exactly on the nodes.
  final List<RoutePoint> points;
  final double meters;

  /// Walking time at the shortcut type's speed.
  final double seconds;
}

/// The network of active shortcuts: nodes and the pieces between them.
class ShortcutGraph {
  ShortcutGraph._(this.shortcuts, this.nodes, this._edgesFrom);

  static final empty = ShortcutGraph._(const [], const [], const []);

  /// Points of different shortcuts this close are the same spot. The admin
  /// portal makes shared points identical, so this only absorbs rounding.
  static const matchMeters = 1.0;

  final List<CampusShortcut> shortcuts;
  final List<ShortcutNode> nodes;
  final List<List<ShortcutEdge>> _edgesFrom;

  bool get isEmpty => nodes.isEmpty;

  /// The pieces leaving [node].
  List<ShortcutEdge> edgesFrom(int node) => _edgesFrom[node];

  /// Every piece, in both directions.
  Iterable<ShortcutEdge> get edges => _edgesFrom.expand((e) => e);

  /// Builds the network. Each shortcut is cut at its ends and wherever it
  /// meets another shortcut; each piece becomes an edge both ways.
  factory ShortcutGraph.build(List<CampusShortcut> shortcuts) {
    if (shortcuts.isEmpty) return empty;

    // Every point, in metres on a flat local grid (fine at campus scale).
    final lat0 = shortcuts.first.points.first.lat;
    final kx = math.cos(lat0 * math.pi / 180) * _metersPerDegree;
    final flat = <_FlatPoint>[];
    for (var s = 0; s < shortcuts.length; s++) {
      final pts = shortcuts[s].points;
      for (var i = 0; i < pts.length; i++) {
        flat.add(_FlatPoint(s, i, pts[i].lng * kx, pts[i].lat * _metersPerDegree));
      }
    }

    // Spots: points of different shortcuts within matchMeters are joined.
    // (Points of the same shortcut aren't: a densely drawn shortcut must not
    // fold up into one spot.)
    final parent = List<int>.generate(flat.length, (i) => i);
    int root(int i) {
      while (parent[i] != i) {
        parent[i] = parent[parent[i]];
        i = parent[i];
      }
      return i;
    }

    final grid = <(int, int), List<int>>{};
    (int, int) cell(_FlatPoint p) => ((p.x / matchMeters).floor(), (p.y / matchMeters).floor());
    for (var i = 0; i < flat.length; i++) {
      final p = flat[i];
      final (cx, cy) = cell(p);
      for (var dx = -1; dx <= 1; dx++) {
        for (var dy = -1; dy <= 1; dy++) {
          for (final j in grid[(cx + dx, cy + dy)] ?? const <int>[]) {
            final q = flat[j];
            if (q.shortcut == p.shortcut) continue;
            if (math.sqrt(math.pow(p.x - q.x, 2) + math.pow(p.y - q.y, 2)) <= matchMeters) {
              parent[root(i)] = root(j);
            }
          }
        }
      }
      (grid[(cx, cy)] ??= []).add(i);
    }

    // What meets at each spot.
    final spotShortcuts = <int, Set<String>>{};
    final spotIsEnd = <int, bool>{};
    final spotAt = <int, RoutePoint>{}; // the first point seen: identical when snapped
    for (var i = 0; i < flat.length; i++) {
      final p = flat[i];
      final shortcut = shortcuts[p.shortcut];
      final spot = root(i);
      (spotShortcuts[spot] ??= {}).add(shortcut.id);
      final isEnd = p.index == 0 || p.index == shortcut.points.length - 1;
      spotIsEnd[spot] = (spotIsEnd[spot] ?? false) || isEnd;
      spotAt.putIfAbsent(spot, () => shortcut.points[p.index]);
    }

    // Nodes: shortcut ends and shared spots.
    final nodeOfSpot = <int, int>{};
    final nodes = <ShortcutNode>[];
    for (final spot in spotAt.keys) {
      final isEnd = spotIsEnd[spot]!;
      final ids = spotShortcuts[spot]!;
      if (!isEnd && ids.length < 2) continue;
      nodeOfSpot[spot] = nodes.length;
      nodes.add(ShortcutNode(index: nodes.length, at: spotAt[spot]!, shortcutIds: Set.unmodifiable(ids), isEnd: isEnd));
    }

    // Edges: each shortcut cut at its nodes.
    final edgesFrom = List.generate(nodes.length, (_) => <ShortcutEdge>[]);
    var base = 0;
    for (final shortcut in shortcuts) {
      final pts = shortcut.points;
      int? startNode;
      var piece = <RoutePoint>[];
      for (var i = 0; i < pts.length; i++) {
        final node = nodeOfSpot[root(base + i)];
        if (node == null) {
          piece.add(pts[i]);
          continue;
        }
        // On a node: use its exact position, so pieces meet seamlessly.
        piece.add(nodes[node].at);
        if (startNode != null && node != startNode) {
          final meters = _length(piece);
          if (meters > 0) {
            final seconds = meters / shortcut.type.metersPerSecond;
            final forward = List<RoutePoint>.unmodifiable(piece);
            edgesFrom[startNode].add(ShortcutEdge(
                from: startNode, to: node, shortcut: shortcut, points: forward, meters: meters, seconds: seconds));
            edgesFrom[node].add(ShortcutEdge(
                from: node,
                to: startNode,
                shortcut: shortcut,
                points: List.unmodifiable(forward.reversed),
                meters: meters,
                seconds: seconds));
          }
        }
        // A piece that comes back to where it started (a loop) is dropped:
        // it never shortens a walk.
        startNode = node;
        piece = [nodes[node].at];
      }
      base += pts.length;
    }

    return ShortcutGraph._(
      List.unmodifiable(shortcuts),
      List.unmodifiable(nodes),
      List.unmodifiable(edgesFrom.map(List<ShortcutEdge>.unmodifiable)),
    );
  }

  static const _metersPerDegree = 111320.0;

  static double _length(List<RoutePoint> points) {
    var total = 0.0;
    for (var i = 1; i < points.length; i++) {
      total += DirectionsService.distanceBetween(points[i - 1], points[i]);
    }
    return total;
  }

  @override
  String toString() {
    final junctions = nodes.where((n) => n.isJunction).length;
    return 'ShortcutGraph(${shortcuts.length} shortcuts, ${nodes.length} nodes ($junctions shared), '
        '${edges.length ~/ 2} pieces)';
  }
}

class _FlatPoint {
  const _FlatPoint(this.shortcut, this.index, this.x, this.y);
  final int shortcut; // index in the shortcuts list
  final int index; // index in its points
  final double x;
  final double y;
}

/// The active shortcuts and their network, kept up to date from Firestore
/// while the app runs (one listener, started by the map screens). The
/// network is rebuilt only when the shortcuts change.
class CampusPathsService {
  CampusPathsService._();

  static final instance = CampusPathsService._();

  /// The current network: null until the first answer, empty when there are
  /// no active shortcuts or they can't be read (for example before the
  /// rules allow it), so routing never waits on them.
  final ValueNotifier<ShortcutGraph?> graph = ValueNotifier<ShortcutGraph?>(null);

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sub;

  /// Starts listening (once; again after an error).
  void start() {
    if (_sub != null) return;
    _sub = FirebaseFirestore.instance
        .collection('campusPaths')
        .where('active', isEqualTo: true)
        .snapshots(includeMetadataChanges: true)
        .listen(_onSnapshot, onError: _onError);
  }

  void _onSnapshot(QuerySnapshot<Map<String, dynamic>> snapshot) {
    // Web: an empty answer from the memory cache isn't "no shortcuts" yet
    // (see web_map_data.dart). Wait for the server.
    if (snapshot.metadata.isFromCache && snapshot.docs.isEmpty) return;
    // Only the metadata changed (e.g. the server confirmed the cache).
    if (snapshot.docChanges.isEmpty && graph.value != null) return;
    final shortcuts = [
      for (final doc in snapshot.docs) ?CampusShortcut.fromFirestore(doc.id, doc.data()),
    ]..sort((a, b) => a.id.compareTo(b.id)); // the same network whatever the order
    graph.value = ShortcutGraph.build(shortcuts);
    debugPrint('Campus shortcuts: ${graph.value}');
  }

  void _onError(Object error) {
    debugPrint('Campus shortcuts unavailable: $error');
    // Routes go on without shortcuts; the next start() tries again.
    _sub?.cancel();
    _sub = null;
    graph.value ??= ShortcutGraph.empty;
  }

  /// The network for routing: the current one, or (on a cold start) the
  /// first answer if it comes within [wait]; otherwise none.
  Future<ShortcutGraph> current({Duration wait = const Duration(seconds: 2)}) async {
    start();
    final now = graph.value;
    if (now != null) return now;
    final ready = Completer<ShortcutGraph>();
    void listener() {
      final value = graph.value;
      if (value != null && !ready.isCompleted) ready.complete(value);
    }

    graph.addListener(listener);
    try {
      return await ready.future.timeout(wait, onTimeout: () => ShortcutGraph.empty);
    } finally {
      graph.removeListener(listener);
    }
  }
}
