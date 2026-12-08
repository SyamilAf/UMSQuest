import 'package:cloud_firestore/cloud_firestore.dart';

import 'badge_summary.dart';
import '../models/localized_text.dart';

/// A public-readable snapshot of ONE user's own current stats, backed by
/// its own Firestore `leaderboardEntries` collection -- doc ID is the
/// user's own uid, one entry per user, always their latest snapshot (not
/// a history log).
///
/// This exists because the leaderboard needs to compare ALL users against
/// each other, but QuestProgress (where stats are really computed from)
/// is deliberately locked to each user reading only their own records.
/// The fix: each user's client writes this small, non-sensitive summary
/// of their OWN stats (name, points, level -- never their private quest
/// history) to a collection that's readable by everyone but writable only
/// by its own owner (see LeaderboardService + the /leaderboardEntries
/// rule). That keeps the leaderboard genuinely live -- it updates the
/// moment a player's own stats change, no admin action involved -- while
/// staying within what Firestore's security rules can actually enforce
/// without a paid backend (Cloud Functions).
///
/// General leaderboard shows everyone combined, using totalPoints/
/// weeklyPoints/monthlyPoints. The Student leaderboard (a mode toggle on
/// the same screen, visible only to student accounts) filters to userType
/// == 'student' and ranks by studentPoints instead -- a genuine sub-total
/// of totalPoints (see UserStats.studentPoints), not a separate points
/// pool. userType is stored here (rather than looked up elsewhere) so
/// that filtering doesn't need an extra fetch per entry.
class LeaderboardEntry {
  final String userId;
  final String displayName;
  final int totalPoints;
  final int weeklyPoints;
  final int monthlyPoints;

  /// The week ('2026-10-19', its Monday) and month ('2026-10') that
  /// weeklyPoints/monthlyPoints belong to. If they aren't the current ones,
  /// those points are from an earlier period and count as 0 now.
  final String? weekKey;
  final String? monthKey;
  final int studentPoints;
  final int level;

  /// Every completion, repeats included (same as UserStats.questsCompletedCount).
  final int questsCompleted;
  final String userType;
  final String? photoBase64;
  final String? bio;

  /// 'public' or 'private' -- see UserProfile.profileVisibility for the
  /// full reasoning. This is the copy PlayerProfileDialog actually reads,
  /// since it's already sitting right here alongside everything else
  /// needed to render the popup, no extra fetch required.
  final String profileVisibility;

  /// A private player's entry holds no bio, level or badges at all (not
  /// just hidden in the popup): every signed-in player can read this
  /// collection, so only what Private promises to show is written here.
  bool get isPrivate => profileVisibility == 'private';

  /// Profile Frame reward worn around the photo (reward ID), or null.
  final String? frameId;

  /// The player's public badge summary (count, newest four, every id) for
  /// the player popup. Empty on entries written before it existed. Written
  /// separately (LeaderboardService.publishBadgeSummary), never by
  /// [toFirestoreMap], so a stats sync can't wipe it.
  final BadgeSummary badges;

  /// When the player last changed their profile banner (milliseconds), or
  /// null without one. The banner itself is in `profileBanners/{userId}`
  /// (ProfileBannerService), read only when the popup opens; this tells the
  /// popup whether to read it and which copy it already has.
  final int? bannerVersion;

  final DateTime? updatedAt;

  const LeaderboardEntry({
    required this.userId,
    required this.displayName,
    required this.totalPoints,
    required this.weeklyPoints,
    required this.monthlyPoints,
    this.weekKey,
    this.monthKey,
    this.studentPoints = 0,
    required this.level,
    this.questsCompleted = 0,
    this.userType = 'external',
    this.photoBase64,
    this.bio,
    this.profileVisibility = 'public',
    this.frameId,
    this.badges = const BadgeSummary(),
    this.bannerVersion,
    this.updatedAt,
  });

  factory LeaderboardEntry.fromFirestore(Map<String, dynamic> data) {
    return LeaderboardEntry(
      userId: data['userId'] as String? ?? '',
      displayName: data['displayName'] as String? ?? tr('Explorer', 'Penjelajah'),
      totalPoints: (data['totalPoints'] as num?)?.toInt() ?? 0,
      weeklyPoints: (data['weeklyPoints'] as num?)?.toInt() ?? 0,
      monthlyPoints: (data['monthlyPoints'] as num?)?.toInt() ?? 0,
      weekKey: data['weekKey'] as String?,
      monthKey: data['monthKey'] as String?,
      studentPoints: (data['studentPoints'] as num?)?.toInt() ?? 0,
      level: (data['level'] as num?)?.toInt() ?? 1,
      questsCompleted: (data['questsCompleted'] as num?)?.toInt() ?? 0,
      userType: data['userType'] as String? ?? 'external',
      photoBase64: data['photoBase64'] as String?,
      bio: data['bio'] as String?,
      profileVisibility: data['profileVisibility'] as String? ?? 'public',
      frameId: data['frameId'] as String?,
      badges: BadgeSummary.fromEntry(data),
      bannerVersion: (data['bannerVersion'] as num?)?.toInt(),
      updatedAt: (data['updatedAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'userId': userId,
      'displayName': displayName,
      'totalPoints': totalPoints,
      'weeklyPoints': weeklyPoints,
      'monthlyPoints': monthlyPoints,
      if (weekKey != null) 'weekKey': weekKey,
      if (monthKey != null) 'monthKey': monthKey,
      'studentPoints': studentPoints,
      // Written with merge, so going private removes them (isPrivate).
      'level': isPrivate ? FieldValue.delete() : level,
      'questsCompleted': questsCompleted,
      'userType': userType,
      if (photoBase64 != null) 'photoBase64': photoBase64,
      if (isPrivate) 'bio': FieldValue.delete() else if (bio != null) 'bio': bio,
      'profileVisibility': profileVisibility,
      if (isPrivate) ...{for (final field in BadgeSummary.entryFieldNames) field: FieldValue.delete()},
      // Written with merge, so taking a frame off removes it.
      'frameId': frameId ?? FieldValue.delete(),
      'bannerVersion': bannerVersion ?? FieldValue.delete(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }
}
