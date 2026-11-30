import 'package:cloud_firestore/cloud_firestore.dart';

/// Records that a specific user has claimed a specific reward, in the
/// `userRewards` collection (doc ID "{userId}_{rewardId}", so a reward can
/// only be claimed once). Same principle as UserBadge vs CampusBadge.
///
/// pointsSpent is the reward's cost at the moment it was claimed, so a
/// later price change in the admin portal never changes a player's
/// balance. Claims from before this field existed use the reward's current
/// cost until the app (or the portal) saves the price onto them.
class UserReward {
  final String userId;
  final String rewardId;
  final DateTime claimedAt;
  final int? pointsSpent;

  /// Saved so My Rewards still reads correctly if the reward is removed.
  final String? rewardName;
  final String? rewardType;

  const UserReward({
    required this.userId,
    required this.rewardId,
    required this.claimedAt,
    this.pointsSpent,
    this.rewardName,
    this.rewardType,
  });

  static String docId(String userId, String rewardId) => '${userId}_$rewardId';

  factory UserReward.fromFirestore(Map<String, dynamic> data) {
    return UserReward(
      userId: data['userId'] as String? ?? '',
      rewardId: data['rewardId'] as String? ?? '',
      claimedAt: (data['claimedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      pointsSpent: (data['pointsSpent'] as num?)?.toInt(),
      rewardName: data['rewardName'] as String?,
      rewardType: data['rewardType'] as String?,
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'userId': userId,
      'rewardId': rewardId,
      'claimedAt': Timestamp.fromDate(claimedAt),
      if (pointsSpent != null) 'pointsSpent': pointsSpent,
      if (rewardName != null) 'rewardName': rewardName,
      if (rewardType != null) 'rewardType': rewardType,
    };
  }
}
