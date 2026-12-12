import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/campus_location.dart';
import '../models/localized_text.dart';
import 'directions_service.dart';
import 'tour_planner.dart';
import 'tour_preview.dart';
import 'travel_matrix.dart';

/// What a tour heads for next: its own start (an entry point that isn't a
/// stop), a stop, or its end (a curated end, or back where it started).
enum TourTargetKind { start, stop, end }

class TourTarget {
  const TourTarget({required this.kind, required this.lat, required this.lng, this.locationId});

  final TourTargetKind kind;

  /// The place; null for a round trip's end (the player's starting point).
  final String? locationId;
  final double lat;
  final double lng;

  RoutePoint get point => RoutePoint(lat, lng);

  Map<String, Object?> toJson() => {'kind': kind.name, 'locationId': ?locationId, 'lat': lat, 'lng': lng};

  static TourTarget? fromJson(Object? json) {
    if (json is! Map) return null;
    final kind = TourTargetKind.values.where((k) => k.name == json['kind']).firstOrNull;
    final lat = json['lat'], lng = json['lng'];
    if (kind == null || lat is! num || lng is! num) return null;
    final id = json['locationId'];
    return TourTarget(kind: kind, lat: lat.toDouble(), lng: lng.toDouble(), locationId: id is String && id.isNotEmpty ? id : null);
  }
}

/// A tour being played: where it goes in what order, which stops were
/// visited or skipped, the distance travelled and the time spent. Shared
/// by the phone map and both web maps, which only steer navigation by it.
///
/// Saved on the device after every step and in `tourProgress` (one record
/// per tour started, guests included), so a paused tour (or one cut short
/// by closing the app) can be picked up again.
class TourRun extends ChangeNotifier {
  TourRun({
    required this.id,
    required this.userId,
    required this.tourId,
    required this.mode,
    required this._targets,
    required this.startedAt,
    this.titleEn,
    this.titleMs,
    this.lastStopFixed = false,
    this._index = 0,
    Set<String>? visited,
    Set<String>? skipped,
    this.distanceMeters = 0,
    this.activeSeconds = 0,
    this.paused = false,
    this.atStop = false,
    this.status = 'in_progress',
    this.completedAt,
  })  : visited = visited ?? {},
        skipped = skipped ?? {};

  /// A curated tour's id, or this for a personal tour (as the portal reads it).
  static const customTourId = 'custom';

  /// The tour [preview] shows, from its first target.
  factory TourRun.fromPreview(TourPreview preview, {required String id, String? userId, DateTime? now}) {
    final plan = preview.plan!;
    final targets = <TourTarget>[
      if (plan.start case final start? when !plan.stops.any((s) => s.place.id == start.id))
        TourTarget(kind: TourTargetKind.start, locationId: start.id, lat: start.point.lat, lng: start.point.lng),
      for (final s in plan.stops)
        TourTarget(kind: TourTargetKind.stop, locationId: s.place.id, lat: s.place.point.lat, lng: s.place.point.lng),
    ];
    final end = plan.end;
    final endAt = preview.request().endAt;
    final endIsStop = endAt != null && plan.stops.isNotEmpty && plan.stops.last.place.id == endAt.id;
    if (plan.finish != null && end != null && !endIsStop) {
      targets.add(TourTarget(kind: TourTargetKind.end, locationId: endAt?.id, lat: end.lat, lng: end.lng));
    }
    final tour = preview.setup.tour;
    return TourRun(
      id: id,
      userId: userId,
      tourId: tour?.id ?? customTourId,
      titleEn: tour?.nameEn,
      titleMs: tour?.nameMs,
      mode: preview.mode,
      targets: targets,
      startedAt: now ?? DateTime.now(),
      lastStopFixed: endIsStop,
    );
  }

  final String id;
  final String? userId;
  final String tourId;
  final String? titleEn;
  final String? titleMs;
  final TravelMode mode;
  final DateTime startedAt;

  /// A curated tour's end is its last stop: re-ordering keeps it last.
  final bool lastStopFixed;

  List<TourTarget> _targets;
  int _index;
  final Set<String> visited;
  final Set<String> skipped;
  double distanceMeters;

  /// Time spent touring, pauses left out.
  int activeSeconds;
  bool paused;

  /// At the current stop, after the celebration: the stop card shows.
  bool atStop;
  String status;
  DateTime? completedAt;

  DateTime? _resumedAt;
  RoutePoint? _lastFix;

  bool get isCustom => tourId == customTourId;
  bool get finished => status == 'completed';

  /// Finished, abandoned, or every stop skipped.
  bool get ended => status != 'in_progress';

  String get title => isCustom ? tr('Your tour', 'Lawatan anda') : AppLanguage.pick(titleEn ?? '', titleMs).ifEmpty(tr('Campus tour', 'Lawatan kampus'));

  List<TourTarget> get targets => List.unmodifiable(_targets);
  int get index => _index;

  /// Where the tour heads now; null once every target is behind.
  TourTarget? get current => _index < _targets.length ? _targets[_index] : null;

  List<TourTarget> get stops => [for (final t in _targets) if (t.kind == TourTargetKind.stop) t];
  int get stopCount => stops.length;

  /// 1-based number of [current] among the stops (or of the last one).
  int get stopNumber {
    var n = 0;
    for (var i = 0; i <= _index && i < _targets.length; i++) {
      if (_targets[i].kind == TourTargetKind.stop) n++;
    }
    return n;
  }

  /// Stops behind the player (visited or skipped).
  int get stopsDone => visited.length + skipped.length;

  /// No stop after the current target.
  bool get onLastStop => !_targets.skip(_index + 1).any((t) => t.kind == TourTargetKind.stop);

  /// After the stops, the tour still heads somewhere (a curated end, or back
  /// to the start).
  bool get hasEnd => _targets.isNotEmpty && _targets.last.kind == TourTargetKind.end;

  /// The stops still ahead, after the current target.
  List<TourTarget> get stopsAhead => [
        for (final t in _targets.skip(_index + 1))
          if (t.kind == TourTargetKind.stop) t,
      ];

  // ---------------------------------------------------------------------
  // Steps
  // ---------------------------------------------------------------------

  /// Reached [current]. A stop counts as visited and its card shows; the
  /// tour's own start is passed straight on; the end finishes the tour.
  void arrived() {
    final target = current;
    if (target == null) return;
    switch (target.kind) {
      case TourTargetKind.stop:
        if (target.locationId case final id?) visited.add(id);
        skipped.remove(target.locationId);
        atStop = true;
      case TourTargetKind.start:
        _index++;
      case TourTargetKind.end:
        _index = _targets.length;
        _finish();
    }
    _changed();
  }

  /// On from the stop card: the next target, or the end of the tour when
  /// there is none.
  void next() {
    atStop = false;
    _index++;
    if (current == null) _finish();
    _changed();
  }

  /// Skips the stop the player is heading for.
  void skip() {
    final target = current;
    if (target == null || target.kind != TourTargetKind.stop) return;
    if (target.locationId case final id?) skipped.add(id);
    atStop = false;
    _index++;
    if (current == null) _finish();
    _changed();
  }

  /// Ends the tour early (it won't count as completed).
  void abandon() {
    _stopClock();
    status = 'abandoned';
    atStop = false;
    _changed();
  }

  void pause() {
    if (paused) return;
    _stopClock();
    paused = true;
    _lastFix = null;
    _changed();
  }

  /// Back on tour (also after opening a saved one).
  void resume() {
    paused = false;
    _resumedAt = DateTime.now();
    _lastFix = null;
    _changed();
  }

  /// Every stop skipped: the tour ends without counting as completed.
  void _finish() {
    _stopClock();
    status = visited.isEmpty ? 'abandoned' : 'completed';
    completedAt = DateTime.now();
    atStop = false;
  }

  void _stopClock() {
    final from = _resumedAt;
    if (from != null) activeSeconds += DateTime.now().difference(from).inSeconds;
    _resumedAt = null;
  }

  /// Time spent so far, pauses left out.
  Duration get activeTime {
    final from = _resumedAt;
    return Duration(seconds: activeSeconds + (from == null ? 0 : DateTime.now().difference(from).inSeconds));
  }

  /// A position while touring: adds the way travelled. Standing still
  /// (under 3 m) adds nothing; a jump (GPS catching up, over 250 m) starts
  /// counting afresh rather than adding a line through buildings.
  void addPosition(RoutePoint here) {
    if (paused || ended) return;
    final last = _lastFix;
    if (last == null) {
      _lastFix = here;
      return;
    }
    final step = DirectionsService.distanceBetween(last, here);
    if (step < 3) return;
    if (step <= 250) distanceMeters += step;
    _lastFix = here;
  }

  // ---------------------------------------------------------------------
  // Re-ordering the stops still ahead
  // ---------------------------------------------------------------------

  /// The stops from [current] on (current included when it's a stop the
  /// player hasn't reached), in the fastest order from [here]; null when
  /// the order already is the fastest (or there's nothing to order), with
  /// the minutes it saves. Estimated from straight lines, so it works
  /// offline and costs nothing.
  ({List<TourTarget> order, int savedMinutes})? betterOrder(RoutePoint here) {
    final from = atStop ? _index + 1 : _index;
    final ahead = [
      for (final t in _targets.skip(from))
        if (t.kind == TourTargetKind.stop) t,
    ];
    final fixedLast = lastStopFixed && ahead.isNotEmpty ? ahead.removeLast() : null;
    if (ahead.length < 2) return null;
    final end = fixedLast ?? (hasEnd ? _targets.last : null);
    final points = [here, for (final t in ahead) t.point, ?end?.point];
    final matrix = TravelMatrix.estimate(points, mode);
    final order = TourPlanner.orderStops(
      matrix.seconds,
      0,
      [for (var i = 1; i <= ahead.length; i++) i],
      end == null ? null : points.length - 1,
    );
    final reordered = [for (final i in order) ahead[i - 1], ?fixedLast];
    final before = [...ahead, ?fixedLast];
    // Only worth it when it saves real time (a minute), not on rounding.
    final now = TourPlanner.pathSeconds(matrix.seconds, 0, [for (var i = 1; i <= ahead.length; i++) i], end == null ? null : points.length - 1);
    final faster = TourPlanner.pathSeconds(matrix.seconds, 0, order, end == null ? null : points.length - 1);
    if (listEquals(_ids(reordered), _ids(before)) || now - faster < 60) return null;
    return (order: reordered, savedMinutes: ((now - faster) / 60).round());
  }

  /// True when [after] is [before] with at most one stop moved (no need to
  /// ask the player first).
  static bool movesAtMostOne(List<String?> before, List<String?> after) {
    if (listEquals(before, after)) return true;
    if (before.length != after.length) return false;
    for (final moved in before) {
      final a = [...before]..remove(moved);
      final b = [...after]..remove(moved);
      if (listEquals(a, b)) return true;
    }
    return false;
  }

  /// The stops still ahead, in the order [betterOrder] gave.
  List<String?> orderOfAhead() {
    final from = atStop ? _index + 1 : _index;
    return [
      for (final t in _targets.skip(from))
        if (t.kind == TourTargetKind.stop) t.locationId,
    ];
  }

  /// Puts the stops ahead in [order] (from [betterOrder]).
  void applyOrder(List<TourTarget> order) {
    final from = atStop ? _index + 1 : _index;
    var k = 0;
    _targets = [
      for (var i = 0; i < _targets.length; i++)
        if (i >= from && _targets[i].kind == TourTargetKind.stop) order[k++] else _targets[i],
    ];
    _changed();
  }

  static List<String?> _ids(List<TourTarget> targets) => [for (final t in targets) t.locationId];

  // ---------------------------------------------------------------------
  // Saving
  // ---------------------------------------------------------------------

  void _changed() {
    notifyListeners();
    unawaited(TourRunStore.save(this));
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'userId': userId,
        'tourId': tourId,
        'titleEn': ?titleEn,
        'titleMs': ?titleMs,
        'travelMode': mode.name,
        'targets': [for (final t in _targets) t.toJson()],
        'index': _index,
        'visitedStopIds': visited.toList(),
        'skippedStopIds': skipped.toList(),
        'startedAt': startedAt.millisecondsSinceEpoch,
        'completedAt': ?completedAt?.millisecondsSinceEpoch,
        'distanceMeters': distanceMeters.round(),
        'activeSeconds': activeTime.inSeconds,
        'paused': paused,
        'atStop': atStop,
        'lastStopFixed': lastStopFixed,
        'status': status,
      };

  /// The `tourProgress` record: the fields the portal reads (see
  /// umsquest_admin tourAnalyticsData.js), plus what resuming needs.
  Map<String, Object?> toFirestore() => {
        ...toJson()..remove('id'),
        'plannedStopIds': [for (final t in _targets) if (t.kind == TourTargetKind.stop) ?t.locationId],
        'startedAt': Timestamp.fromDate(startedAt),
        'completedAt': completedAt == null ? null : Timestamp.fromDate(completedAt!),
        'updatedAt': FieldValue.serverTimestamp(),
      };

  static TourRun? fromJson(Map<String, Object?> json, {String? id}) {
    try {
      DateTime? time(Object? v) => v is Timestamp ? v.toDate() : (v is num ? DateTime.fromMillisecondsSinceEpoch(v.toInt()) : null);
      Set<String> ids(Object? v) => {for (final x in v is List ? v : const []) if (x is String) x};
      final targets = [for (final t in json['targets'] as List? ?? const []) ?TourTarget.fromJson(t)];
      final runId = id ?? json['id'];
      final started = time(json['startedAt']);
      if (runId is! String || targets.isEmpty || started == null) return null;
      final userId = json['userId'];
      final tourId = json['tourId'];
      return TourRun(
        id: runId,
        userId: userId is String ? userId : null,
        tourId: tourId is String && tourId.isNotEmpty ? tourId : customTourId,
        titleEn: json['titleEn'] as String?,
        titleMs: json['titleMs'] as String?,
        mode: json['travelMode'] == TravelMode.cycling.name ? TravelMode.cycling : TravelMode.walking,
        targets: targets,
        index: ((json['index'] as num?)?.toInt() ?? 0).clamp(0, targets.length),
        visited: ids(json['visitedStopIds']),
        skipped: ids(json['skippedStopIds']),
        startedAt: started,
        completedAt: time(json['completedAt']),
        distanceMeters: (json['distanceMeters'] as num?)?.toDouble() ?? 0,
        activeSeconds: (json['activeSeconds'] as num?)?.toInt() ?? 0,
        // A tour cut short by closing the app comes back paused.
        paused: true,
        atStop: json['atStop'] == true,
        lastStopFixed: json['lastStopFixed'] == true,
        status: json['status'] is String ? json['status'] as String : 'in_progress',
      );
    } catch (_) {
      return null;
    }
  }

  /// The location of [target] among [locations] (published only).
  static CampusLocation? locationOf(TourTarget? target, List<CampusLocation> locations) {
    final id = target?.locationId;
    if (id == null) return null;
    for (final l in locations) {
      if (l.id == id) return l.isVisibleToPlayers ? l : null;
    }
    return null;
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

/// Where tours are kept: the device (fast, offline) and `tourProgress`
/// (survives a new phone or a cleared browser). Every write is best effort:
/// a tour never stops because a save failed (or because the tourProgress
/// rules aren't published yet).
class TourRunStore {
  static const _key = 'tour_run_v1';
  static CollectionReference<Map<String, dynamic>> get _collection => FirebaseFirestore.instance.collection('tourProgress');

  /// Set by tests: no device or Firestore writes.
  @visibleForTesting
  static bool disabled = false;

  /// The tour this player hasn't finished, if any: the device's copy, else
  /// their newest unfinished record.
  static Future<TourRun?> load(String? userId) async {
    if (disabled || userId == null) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw != null) {
        final run = TourRun.fromJson(Map<String, Object?>.from(jsonDecode(raw) as Map));
        if (run != null && run.userId == userId) return run.status == 'in_progress' ? run : null;
      }
    } catch (_) {}
    try {
      final snapshot = await _collection.where('userId', isEqualTo: userId).where('status', isEqualTo: 'in_progress').get();
      TourRun? newest;
      for (final doc in snapshot.docs) {
        final run = TourRun.fromJson(doc.data(), id: doc.id);
        if (run != null && (newest == null || run.startedAt.isAfter(newest.startedAt))) newest = run;
      }
      return newest;
    } catch (_) {
      return null;
    }
  }

  /// A new record's id.
  static String newId() {
    try {
      return _collection.doc().id;
    } catch (_) {
      return 'tour_${DateTime.now().microsecondsSinceEpoch}';
    }
  }

  static Future<void> save(TourRun run) async {
    if (disabled) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (run.status == 'in_progress') {
        await prefs.setString(_key, jsonEncode(run.toJson()));
      } else {
        await prefs.remove(_key);
      }
    } catch (_) {}
    await saveRemote(run);
  }

  /// The tourProgress record (awaited when finishing, so the badge check
  /// that follows can count it).
  static Future<void> saveRemote(TourRun run) async {
    if (disabled || run.userId == null) return;
    try {
      await _collection.doc(run.id).set(run.toFirestore(), SetOptions(merge: true)).timeout(const Duration(seconds: 8));
    } catch (_) {
      // Offline (Firestore sends it later), or the rules aren't published.
    }
  }

  /// Finished tours, for the toursCompleted badge. 0 when they can't be
  /// counted (offline, or the rules aren't published yet).
  static Future<int> completedCount(String userId) async {
    try {
      final result = await _collection
          .where('userId', isEqualTo: userId)
          .where('status', isEqualTo: 'completed')
          .count()
          .get()
          .timeout(const Duration(seconds: 8));
      return result.count ?? 0;
    } catch (_) {
      return 0;
    }
  }
}
