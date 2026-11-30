/// Records that a specific user has read a specific broadcast, backed by
/// its own Firestore `userBroadcastReads` collection -- necessary because
/// "read" is inherently personal even though the broadcast message itself
/// is the same for everyone. Same principle as UserBadge/UserReward: the
/// app writes this, strictly for the signed-in user's own record.
class BroadcastReadRecord {
  final String userId;
  final String broadcastId;

  const BroadcastReadRecord({required this.userId, required this.broadcastId});

  static String docId(String userId, String broadcastId) => '${userId}_$broadcastId';

  Map<String, dynamic> toFirestoreMap() {
    return {'userId': userId, 'broadcastId': broadcastId};
  }
}
