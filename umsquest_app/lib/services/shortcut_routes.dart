import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'campus_paths_service.dart';
import 'directions_service.dart';
import 'map_stairs.dart';
import '../models/localized_text.dart';

// Walking routes that use the admin-drawn campus shortcuts.
//
// 1. Plan, without Mapbox: getting on and off the shortcut network is
//    estimated as the straight line x [ShortcutRouter.legFactor]. The best
//    chains of connected shortcuts (entry node -> ... -> exit node) are found
//    with Dijkstra over the network. A chain is kept only if its whole
//    estimated walk is under [ShortcutRouter.helpFactor] x the straight line
//    from start to destination, so shortcuts that can't help cost nothing.
// 2. Confirm the kept chains with real Mapbox walking legs, start -> entry
//    and exit -> destination (all in parallel), and join each into one
//    continuous route.
// 3. Offer a shortcut route only if it's shorter or faster than the normal
//    walking routes, mixed in with them (best first, at most
//    [ShortcutRouter.maxWalkingOptions]).
//
// Walking only: never used for bikes or cars.

/// The best route for [mode], as navigation asks for one (starting without
/// the preview, rerouting): walking includes the campus shortcuts, and takes
/// the best option without asking.
Future<TravelRoute?> bestRoute(DirectionsService directions, RoutePoint from, RoutePoint to, TravelMode mode) async {
  if (mode != TravelMode.walking) return directions.route(from, to, mode);
  return (await ShortcutRouter(directions).walkingRoutes(from, to)).best;
}

/// Where each shortcut on [route] starts, from point [fromIndex] on (the
/// part of the route still ahead): one map icon each.
List<({RoutePoint at, bool stairs, String name})> shortcutStarts(TravelRoute? route, {int fromIndex = 0}) => [
      if (route != null)
        for (final part in route.shortcutParts)
          if (part.startIndex >= fromIndex)
            (at: route.points[part.startIndex], stairs: part.isStairs, name: part.name),
    ];

/// GeoJSON features for [shortcutStarts], each with an 'icon' property
/// ('stairs' or 'path').
List<Map<String, Object?>> shortcutStartFeatures(TravelRoute? route, {int fromIndex = 0}) => [
      for (final s in shortcutStarts(route, fromIndex: fromIndex))
        {
          'type': 'Feature',
          'properties': {'icon': s.stairs ? 'stairs' : 'path', 'name': s.name},
          'geometry': {
            'type': 'Point',
            'coordinates': [s.at.lng, s.at.lat],
          },
        },
    ];

/// GeoJSON lines for every active shortcut (the faint dashed lines on the map).
List<Map<String, Object?>> shortcutNetworkFeatures(ShortcutGraph? graph) => [
      for (final s in graph?.shortcuts ?? const <CampusShortcut>[])
        {
          'type': 'Feature',
          'properties': {'type': s.type.key},
          'geometry': {
            'type': 'LineString',
            'coordinates': [
              for (final p in s.points) [p.lng, p.lat],
            ],
          },
        },
    ];

/// A walk along connected shortcuts, from an entry node to an exit node.
class ShortcutChain {
  const ShortcutChain({
    required this.edges,
    required this.meters,
    required this.seconds,
    required this.estimateMeters,
    required this.estimateSeconds,
  });

  /// In walking order; each starts where the previous one ends.
  final List<ShortcutEdge> edges;

  /// Along the shortcuts only.
  final double meters;
  final double seconds;

  /// The whole walk, with getting on and off estimated.
  final double estimateMeters;
  final double estimateSeconds;

  int get entry => edges.first.from;
  int get exit => edges.last.to;

  /// The shortcuts used, in walking order, each once.
  List<CampusShortcut> get shortcuts {
    final seen = <String>{};
    return [
      for (final e in edges)
        if (seen.add(e.shortcut.id)) e.shortcut,
    ];
  }

  Set<String> get shortcutIds => {for (final e in edges) e.shortcut.id};
}

class ShortcutRouter {
  ShortcutRouter(
    this.directions, {
    Future<ShortcutGraph> Function()? graph,
    Future<List<TravelRoute>> Function(RoutePoint from, RoutePoint to)? stairs,
  })  : _graph = graph ?? (() => CampusPathsService.instance.current()),
        _stairs = stairs ?? MapStairs(directions: directions).routes;

  final DirectionsService directions;
  final Future<ShortcutGraph> Function() _graph;
  final Future<List<TravelRoute>> Function(RoutePoint from, RoutePoint to) _stairs;

  /// Walking to or from the network is estimated as the straight line x this.
  static const legFactor = 1.3;

  /// A chain is worth confirming only when its estimated walk is shorter
  /// than the straight line from start to destination x this.
  static const helpFactor = 1.5;

  /// Chains confirmed with Mapbox per destination.
  static const maxChains = 2;

  /// Walking options shown, shortcut routes and normal ones together.
  static const maxWalkingOptions = 3;

  /// A "Via stairs" route is offered only when it's at most this much
  /// longer than the shortest normal route (x, then + meters).
  static const stairsFactor = 1.35;
  static const stairsSlackMeters = 80.0;

  /// The walking options: Mapbox's (each walkway_bias), the shortcut routes
  /// that beat them, and a way through stairs Mapbox knows but routes round.
  /// All are worked out at the same time.
  Future<RouteAlternatives> walkingRoutes(RoutePoint from, RoutePoint to) async {
    final normal = directions.routes(from, to, TravelMode.walking);
    final viaShortcuts = shortcutRoutes(from, to).catchError((Object error) {
      debugPrint('Shortcut routes failed: $error');
      return const <TravelRoute>[];
    });
    final viaStairs = _stairs(from, to).catchError((Object error) {
      debugPrint('Stairs routes failed: $error');
      return const <TravelRoute>[];
    });
    return merge(await normal, await viaShortcuts, await viaStairs);
  }

  /// Routes over the best chains, confirmed with Mapbox (none when the
  /// network is empty or no chain can help).
  Future<List<TravelRoute>> shortcutRoutes(RoutePoint from, RoutePoint to) async {
    final graph = await _graph();
    if (graph.isEmpty) return const [];
    final chains = bestChains(graph, from, to);
    if (chains.isEmpty) return const [];
    final confirmed = await Future.wait([
      for (final chain in chains) _confirm(graph, chain, from, to),
    ]);
    return [for (final route in confirmed) ?route];
  }

  Future<TravelRoute?> _confirm(ShortcutGraph graph, ShortcutChain chain, RoutePoint from, RoutePoint to) async {
    final legs = await Future.wait([
      directions.walkingLeg(from, graph.nodes[chain.entry].at),
      directions.walkingLeg(graph.nodes[chain.exit].at, to),
    ]);
    final toEntry = legs[0];
    final fromExit = legs[1];
    if (toEntry == null || fromExit == null) return null;
    return joinChain(toEntry, chain, fromExit);
  }

  /// One continuous route: the leg to the entry, the shortcuts, the leg
  /// from the exit. Distance and time are the three added together.
  static TravelRoute joinChain(TravelRoute toEntry, ShortcutChain chain, TravelRoute fromExit) {
    // Each part starts exactly where the previous one ends (the legs end and
    // start on the node itself), so that point is only kept once.
    final points = <RoutePoint>[...toEntry.points];
    final parts = <RouteShortcutPart>[];
    for (final edge in chain.edges) {
      final start = points.length - 1;
      points.addAll(edge.points.skip(1));
      final end = points.length - 1;
      final last = parts.isEmpty ? null : parts.last;
      if (last != null && last.shortcutId == edge.shortcut.id && last.endIndex == start) {
        parts[parts.length - 1] = RouteShortcutPart(
          shortcutId: last.shortcutId,
          name: last.name,
          typeKey: last.typeKey,
          startIndex: last.startIndex,
          endIndex: end,
        );
      } else {
        parts.add(RouteShortcutPart(
          shortcutId: edge.shortcut.id,
          name: edge.shortcut.name,
          typeKey: edge.shortcut.type.key,
          startIndex: start,
          endIndex: end,
        ));
      }
    }
    points.addAll(fromExit.points.skip(1));
    return TravelRoute(
      points: List.unmodifiable(points),
      distanceMeters: toEntry.distanceMeters + chain.meters + fromExit.distanceMeters,
      durationSeconds: toEntry.durationSeconds + chain.seconds + fromExit.durationSeconds,
      isStraightLine: false,
      via: label(chain.shortcuts.map((s) => s.name).toList()),
      shortcutParts: List.unmodifiable(parts),
    );
  }

  /// "Shortcut via A", "Shortcut via A + B", "Shortcut via A + 2 more".
  static String label(List<String> names) {
    if (names.length == 1) return tr('Shortcut via ${names[0]}', 'Jalan pintas melalui ${names[0]}');
    if (names.length == 2) return tr('Shortcut via ${names[0]} + ${names[1]}', 'Jalan pintas melalui ${names[0]} + ${names[1]}');
    return tr('Shortcut via ${names[0]} + ${names.length - 1} more', 'Jalan pintas melalui ${names[0]} + ${names.length - 1} lagi');
  }

  /// The best [max] chains from [from] to [to], fastest estimate first, each
  /// over a different set of shortcuts. Only chains whose estimated walk is
  /// under [helpFactor] x the straight line.
  static List<ShortcutChain> bestChains(ShortcutGraph graph, RoutePoint from, RoutePoint to, {int max = maxChains}) {
    final n = graph.nodes.length;
    if (n < 2) return const [];
    final speed = TravelMode.walking.fallbackSpeed;
    final limit = DirectionsService.distanceBetween(from, to) * helpFactor;
    final on = [for (final node in graph.nodes) DirectionsService.distanceBetween(from, node.at) * legFactor];
    final off = [for (final node in graph.nodes) DirectionsService.distanceBetween(node.at, to) * legFactor];

    final candidates = <({int entry, int exit, double meters, double seconds, List<ShortcutEdge?> via})>[];
    for (var entry = 0; entry < n; entry++) {
      if (on[entry] >= limit) continue; // already too far before any shortcut
      final (:seconds, :meters, :via) = _dijkstra(graph, entry);
      for (var exit = 0; exit < n; exit++) {
        if (exit == entry || via[exit] == null) continue;
        final total = on[entry] + meters[exit] + off[exit];
        if (total >= limit) continue;
        candidates.add((
          entry: entry,
          exit: exit,
          meters: total,
          seconds: on[entry] / speed + seconds[exit] + off[exit] / speed,
          via: via,
        ));
      }
    }
    candidates.sort((a, b) => a.seconds.compareTo(b.seconds));

    final chains = <ShortcutChain>[];
    for (final c in candidates) {
      if (chains.length == max) break;
      final edges = <ShortcutEdge>[];
      for (var at = c.exit; at != c.entry; at = c.via[at]!.from) {
        edges.add(c.via[at]!);
      }
      final chain = ShortcutChain(
        edges: List.unmodifiable(edges.reversed),
        meters: edges.fold(0.0, (sum, e) => sum + e.meters),
        seconds: edges.fold(0.0, (sum, e) => sum + e.seconds),
        estimateMeters: c.meters,
        estimateSeconds: c.seconds,
      );
      // A second chain must use a different set of shortcuts.
      if (chains.any((k) => setEquals(k.shortcutIds, chain.shortcutIds))) continue;
      chains.add(chain);
    }
    return chains;
  }

  /// Quickest times from [source] to every node, the metres along those
  /// walks, and the edge each node is reached by. A plain O(n^2) Dijkstra:
  /// a campus network has tens of nodes.
  static ({List<double> seconds, List<double> meters, List<ShortcutEdge?> via}) _dijkstra(
      ShortcutGraph graph, int source) {
    final n = graph.nodes.length;
    final seconds = List<double>.filled(n, double.infinity);
    final meters = List<double>.filled(n, double.infinity);
    final via = List<ShortcutEdge?>.filled(n, null);
    final done = List<bool>.filled(n, false);
    seconds[source] = 0;
    meters[source] = 0;
    for (var round = 0; round < n; round++) {
      var u = -1;
      for (var i = 0; i < n; i++) {
        if (!done[i] && seconds[i].isFinite && (u < 0 || seconds[i] < seconds[u])) u = i;
      }
      if (u < 0) break;
      done[u] = true;
      for (final e in graph.edgesFrom(u)) {
        final t = seconds[u] + e.seconds;
        if (t < seconds[e.to]) {
          seconds[e.to] = t;
          meters[e.to] = meters[u] + e.meters;
          via[e.to] = e;
        }
      }
    }
    return (seconds: seconds, meters: meters, via: via);
  }

  /// The walking options, best first, near-duplicates dropped (the faster
  /// stays), at most [maxWalkingOptions]:
  /// - shortcut routes count only when shorter or faster than every normal
  ///   route;
  /// - stairs routes when not much longer than the shortest normal route
  ///   ([stairsFactor], [stairsSlackMeters]), so the player can choose them;
  /// - the places go to the fastest, then the best shortcut route, the best
  ///   stairs route and the best route with neither (there's always a way
  ///   without stairs or shortcuts), then the rest by time.
  static RouteAlternatives merge(
    RouteAlternatives normal,
    List<TravelRoute> viaShortcuts, [
    List<TravelRoute> viaStairs = const [],
  ]) {
    final mapped = normal.routes.where((r) => !r.isStraightLine).toList();
    final fastest = mapped.isEmpty ? null : mapped.map((m) => m.travelSeconds).reduce(math.min);
    final shortest = mapped.isEmpty ? null : mapped.map((m) => m.distanceMeters).reduce(math.min);
    final helpful = viaShortcuts
        .where((r) => fastest == null || shortest == null || r.travelSeconds < fastest || r.distanceMeters < shortest)
        .toList();
    final stairs = viaStairs
        .where((r) => shortest == null || r.distanceMeters <= shortest * stairsFactor + stairsSlackMeters)
        .toList();
    if (helpful.isEmpty && stairs.isEmpty) return normal;

    // A direct line only stands in when Mapbox found nothing; a confirmed
    // shortcut or stairs route is better than that.
    final all = [...helpful, ...stairs, ...mapped]..sort(_byTime);
    final kept = <TravelRoute>[];
    for (final route in all) {
      if (!kept.any((k) => DirectionsService.nearlySameRoute(k, route))) kept.add(route);
    }
    final shown = <TravelRoute>[];
    void offer(TravelRoute? route) {
      if (route != null && shown.length < maxWalkingOptions && !shown.contains(route)) shown.add(route);
    }

    offer(kept.firstOrNull);
    offer(kept.where((r) => r.usesCampusShortcuts).firstOrNull);
    offer(kept.where((r) => r.usesMapStairs).firstOrNull);
    offer(kept.where((r) => !r.usesShortcuts).firstOrNull);
    // Then by time, a second "Via stairs" only if nothing else is left
    // (two cards saying the same would only confuse).
    for (final route in kept.where((r) => !r.usesMapStairs || !shown.any((s) => s.usesMapStairs))) {
      offer(route);
    }
    for (final route in kept) {
      offer(route);
    }
    shown.sort(_byTime);
    return RouteAlternatives(mode: TravelMode.walking, routes: List.unmodifiable(shown), requestFailed: normal.requestFailed);
  }

  static int _byTime(TravelRoute a, TravelRoute b) {
    final byTime = a.travelSeconds.compareTo(b.travelSeconds);
    return byTime != 0 ? byTime : a.distanceMeters.compareTo(b.distanceMeters);
  }
}
