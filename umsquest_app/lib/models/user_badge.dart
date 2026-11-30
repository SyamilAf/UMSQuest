import 'package:cloud_firestore/cloud_firestore.dart';

/// Records that a specific user has genuinely earned a specific badge,
/// backed by its own Firestore `userBadges` collection -- kept separate
/// from the admin-owned `badges` definitions, same principle as
/// QuestProgress vs CampusQuest.
///
/// The app itself creates these (once its own evaluation of real progress
/// confirms the criteria is met -- see BadgesService.checkAndAwardBadges),
/// the same way it already writes QuestProgress after genuinely verifying
/// a quest's completion. Nothing here is user-editable or fabricated.
class UserBadge {
  final String userId;
  final String badgeId;
  final DateTime earnedAt;

  const UserBadge({
    required this.userId,
    required this.badgeId,
    required this.earnedAt,
  });

  static String docId(String userId, String badgeId) => '${userId}_$badgeId';

  factory UserBadge.fromFirestore(Map<String, dynamic> data) {
    return UserBadge(
      userId: data['userId'] as String? ?? '',
      badgeId: data['badgeId'] as String? ?? '',
      earnedAt: (data['earnedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'userId': userId,
      'badgeId': badgeId,
      'earnedAt': Timestamp.fromDate(earnedAt),
    };
  }
}
