import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/leaderboard_entry.dart';
import '../models/badge_summary.dart';
import '../models/user_stats.dart';
import 'badges_service.dart';
import 'quest_progress_service.dart';
import 'session_cache.dart';

enum LeaderboardPeriod { weekly, monthly, allTime }

/// Reads and writes the shared, cross-user `leaderboardEntries` collection.
/// See LeaderboardEntry's doc comment for the full reasoning -- in short:
/// each user writes only their own entry (enforced by Firestore rules),
/// but everyone can read the whole collection, which is what makes a
/// shared leaderboard possible without a paid backend.
class LeaderboardService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _collection => _db.collection('leaderboardEntries');

  /// Call this whenever the signed-in user's own stats have just been
  /// freshly computed (see DashboardScreen) -- keeps their leaderboard
  /// entry genuinely current as a side effect of normal play, with no
  /// admin step involved.
  Future<void> syncMyEntry({
    required String userId,
    required String displayName,
    required UserStats stats,
    String? photoBase64,
    String? bio,
    String profileVisibility = 'public',
    String userType = 'external',
    String? frameId,
    int? bannerVersion,
  }) async {
    final entry = LeaderboardEntry(
      userId: userId,
      displayName: displayName,
      totalPoints: stats.totalPoints,
      weeklyPoints: stats.weeklyPoints,
      monthlyPoints: stats.monthlyPoints,
      weekKey: weekKeyFor(DateTime.now()),
      monthKey: monthKeyFor(DateTime.now()),
      studentPoints: stats.studentPoints,
      level: stats.level,
      questsCompleted: stats.questsCompletedCount,
      userType: userType,
      photoBase64: photoBase64,
      bio: bio,
      profileVisibility: profileVisibility,
      frameId: frameId,
      bannerVersion: bannerVersion,
    );
    // Coming back to the dashboard syncs again; when nothing changed since
    // the last sync this session there's nothing to write (or re-read).
    final fields = entry.toFirestoreMap();
    final fingerprint = (Map.of(fields)..remove('updatedAt')).toString();
    if (_lastSynced[userId] == fingerprint) return;
    await _collection.doc(userId).set(fields, SetOptions(merge: true));
    _lastSynced[userId] = fingerprint;
    forgetEntries();
  }

  /// What [syncMyEntry] last wrote for each player this session.
  static final Map<String, String> _lastSynced = {};

  // The whole collection, read once and shared for 45 seconds by the Ranks
  // tab and the rank on the dashboard and Profile (it carries every
  // player's photo, so it's the heaviest read in the app). This device's
  // own writes forget it; other players' changes show within 45 seconds,
  // or at once on pull to refresh.
  static final _entries = SessionCache<List<LeaderboardEntry>>(const Duration(seconds: 45), keep: (e) => e.isNotEmpty);

  /// The next read goes to the server (after writing to this player's
  /// entry).
  static void forgetEntries() => _entries.invalidate();

  Future<List<LeaderboardEntry>> _allEntries({bool force = false}) {
    return _entries.get(() async {
      final snapshot = await _collection.get();
      return snapshot.docs.map((doc) => LeaderboardEntry.fromFirestore(doc.data())).toList();
    }, force: force);
  }

  /// Puts the player's public badge summary on their own entry (count,
  /// newest four with rarity, every id). An update, not a set: a player
  /// with no entry yet (or a guest, whom the rules keep off the
  /// leaderboard) gets nothing written, and their summary arrives with
  /// their first stats sync. A private player's entry gets no badges
  /// (LeaderboardEntry.isPrivate), so the entry is checked in the same
  /// transaction.
  Future<void> publishBadgeSummary(String userId, BadgeSummary summary) async {
    final ref = _collection.doc(userId);
    await _db.runTransaction((tx) async {
      final snapshot = await tx.get(ref);
      if (!snapshot.exists) throw StateError('No leaderboard entry yet.');
      if (snapshot.data()?['profileVisibility'] == 'private') return;
      tx.update(ref, summary.toEntryFields());
    });
    forgetEntries();
  }

  /// Puts a Profile Visibility change on the player's entry at once, so
  /// going private removes the bio, level and badges from the shared
  /// collection straight away (not at the next stats sync). Going public
  /// puts them back: the bio here, the level from this session's stats
  /// (or the next sync), the badges through BadgesService.
  /// An update: a player with no entry gets nothing written.
  Future<void> applyVisibility(String userId, {required String visibility, String? bio}) async {
    final isPrivate = visibility == 'private';
    final level = QuestProgressService.lastUserStats(userId)?.level;
    await _collection.doc(userId).update({
      'profileVisibility': visibility,
      if (isPrivate) ...{
        'bio': FieldValue.delete(),
        'level': FieldValue.delete(),
        for (final field in BadgeSummary.entryFieldNames) field: FieldValue.delete(),
      } else ...{
        'bio': ?bio,
        'level': ?level,
      },
    });
    // The next stats sync writes everything again (its last fingerprint
    // is out of date now).
    _lastSynced.remove(userId);
    forgetEntries();
    if (!isPrivate) await BadgesService().publishBadgeSummary(userId, force: true);
  }

  /// A player's score on the General leaderboard for [period]. Weekly and
  /// monthly points only count if they were saved this week / this month
  /// (fixed periods: Monday to Sunday, and the calendar month).
  static int scoreFor(LeaderboardEntry e, LeaderboardPeriod period, {DateTime? now}) {
    final at = now ?? DateTime.now();
    switch (period) {
      case LeaderboardPeriod.weekly:
        return e.weekKey == weekKeyFor(at) ? e.weeklyPoints : 0;
      case LeaderboardPeriod.monthly:
        return e.monthKey == monthKeyFor(at) ? e.monthlyPoints : 0;
      case LeaderboardPeriod.allTime:
        return e.totalPoints;
    }
  }

  /// The ranked leaderboard for a given period, sorted highest-first.
  /// Weekly and monthly only list players who scored in that period.
  /// Sorting happens client-side after fetching all entries so the same
  /// fetched list can serve all three tabs.
  ///
  /// [force]: read the server now (pull to refresh).
  Future<List<LeaderboardEntry>> fetchLeaderboard(LeaderboardPeriod period, {bool force = false}) async {
    return rank(await _allEntries(force: force), period);
  }

  /// The last leaderboard read this session ranked for [period] (null
  /// before the first), for a screen to show at once while it reads again.
  static List<LeaderboardEntry>? lastLeaderboard(LeaderboardPeriod period) {
    final entries = _entries.value;
    return entries == null ? null : rank(entries, period);
  }

  /// [entries] ranked for [period], highest first.
  static List<LeaderboardEntry> rank(List<LeaderboardEntry> entries, LeaderboardPeriod period) {
    final now = DateTime.now();
    final ranked = entries.where((e) => period == LeaderboardPeriod.allTime || scoreFor(e, period, now: now) > 0).toList();
    ranked.sort((a, b) => scoreFor(b, period, now: now).compareTo(scoreFor(a, period, now: now)));
    return ranked;
  }

  /// [entries] as the Student leaderboard: student accounts by student
  /// points.
  static List<LeaderboardEntry> rankStudents(List<LeaderboardEntry> entries) {
    final ranked = entries.where((e) => e.userType == 'student').toList();
    ranked.sort((a, b) => b.studentPoints.compareTo(a.studentPoints));
    return ranked;
  }

  /// The last Student leaderboard read this session (null before).
  static List<LeaderboardEntry>? lastStudentLeaderboard() {
    final entries = _entries.value;
    return entries == null ? null : rankStudents(entries);
  }

  /// The Student leaderboard: student accounts only, ranked by
  /// studentPoints specifically (not totalPoints) -- no weekly/monthly
  /// breakdown for this one, per current scope. Only ever shown to
  /// student accounts in the UI (see LeaderboardScreen), but filtering
  /// happens here too so this method is safe to call regardless.
  Future<List<LeaderboardEntry>> fetchStudentLeaderboard({bool force = false}) async {
    return rankStudents(await _allEntries(force: force));
  }
}
