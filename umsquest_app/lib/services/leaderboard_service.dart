import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/leaderboard_entry.dart';
import '../models/badge_summary.dart';
import '../models/user_stats.dart';
import 'quest_progress_service.dart';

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
    await _collection.doc(userId).set(entry.toFirestoreMap(), SetOptions(merge: true));
  }

  /// Puts the player's public badge summary on their own entry (count,
  /// newest four with rarity, every id). An update, not a set: a player
  /// with no entry yet (or a guest, whom the rules keep off the
  /// leaderboard) gets nothing written, and their summary arrives with
  /// their first stats sync.
  Future<void> publishBadgeSummary(String userId, BadgeSummary summary) {
    return _collection.doc(userId).update(summary.toEntryFields());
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
  Future<List<LeaderboardEntry>> fetchLeaderboard(LeaderboardPeriod period) async {
    final snapshot = await _collection.get();
    final now = DateTime.now();
    final entries = snapshot.docs
        .map((doc) => LeaderboardEntry.fromFirestore(doc.data()))
        .where((e) => period == LeaderboardPeriod.allTime || scoreFor(e, period, now: now) > 0)
        .toList();
    entries.sort((a, b) => scoreFor(b, period, now: now).compareTo(scoreFor(a, period, now: now)));
    return entries;
  }

  /// The Student leaderboard: student accounts only, ranked by
  /// studentPoints specifically (not totalPoints) -- no weekly/monthly
  /// breakdown for this one, per current scope. Only ever shown to
  /// student accounts in the UI (see LeaderboardScreen), but filtering
  /// happens here too so this method is safe to call regardless.
  Future<List<LeaderboardEntry>> fetchStudentLeaderboard() async {
    final snapshot = await _collection.get();
    final entries = snapshot.docs
        .map((doc) => LeaderboardEntry.fromFirestore(doc.data()))
        .where((e) => e.userType == 'student')
        .toList();
    entries.sort((a, b) => b.studentPoints.compareTo(a.studentPoints));
    return entries;
  }
}
