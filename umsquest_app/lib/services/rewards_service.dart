import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/campus_location.dart' show decodeBase64Image;
import '../models/campus_reward.dart';
import '../models/user_reward.dart';
import 'session_cache.dart';
import '../models/localized_text.dart';

/// The certificate design or frame PNG uploaded in the admin portal.
class RewardAsset {
  final Uint8List bytes;
  final int? width;
  final int? height;
  const RewardAsset(this.bytes, {this.width, this.height});
}

/// Reward DEFINITIONS (`rewards` collection) are admin-owned and read-only
/// from this app, same pattern as CampusBadge/CampusQuest. Claims
/// (`userRewards`) are written by the app, only after the player's real
/// available points were checked against the cost (see RewardsScreen).
class RewardsService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _rewardsCollection => _db.collection('rewards');
  CollectionReference<Map<String, dynamic>> get _userRewardsCollection => _db.collection('userRewards');

  /// Every reward, in catalogue order. The catalogue only shows the
  /// available ones (CampusReward.isAvailable), but a reward a player has
  /// already claimed keeps working even after it's deactivated.
  Future<List<CampusReward>> fetchAllRewards() async {
    final snapshot = await _rewardsCollection.get();
    final rewards = snapshot.docs.map((doc) => CampusReward.fromFirestore(doc.id, doc.data())).toList();
    rewards.sort((a, b) {
      final order = (a.displayOrder ?? 1 << 30).compareTo(b.displayOrder ?? 1 << 30);
      if (order != 0) return order;
      final cost = a.pointsCost.compareTo(b.pointsCost);
      return cost != 0 ? cost : a.name.compareTo(b.name);
    });
    return rewards;
  }

  Future<CampusReward?> fetchReward(String rewardId) async {
    final doc = await _rewardsCollection.doc(rewardId).get();
    return doc.exists ? CampusReward.fromFirestore(doc.id, doc.data()!) : null;
  }

  ///
  /// One read shared for a minute (the Quests tab checks it for
  /// reward-only quests, the dashboard, Rewards); a claim forgets it.
  /// [force]: read the server now (pull to refresh).
  Future<List<UserReward>> getUserRewards(String userId, {bool force = false}) async {
    final claims = await _userRewards[userId].get(() async {
      final snapshot = await _userRewardsCollection.where('userId', isEqualTo: userId).get();
      return snapshot.docs.map((doc) => UserReward.fromFirestore(doc.data())).toList();
    }, force: force);
    return List.of(claims);
  }

  static final _userRewards = SessionCaches<List<UserReward>>(const Duration(minutes: 1));

  /// IDs of the rewards this player has claimed (empty if it can't be
  /// read, so quests stay locked rather than failing to load).
  Future<Set<String>> getClaimedRewardIds(String userId, {bool force = false}) async {
    try {
      return (await getUserRewards(userId, force: force)).map((c) => c.rewardId).toSet();
    } catch (_) {
      return <String>{};
    }
  }

  /// Points paid for these claims. Older claims without a saved price use
  /// the reward's current cost.
  static int pointsSpent(List<UserReward> claims, Map<String, CampusReward> rewardsById) {
    return claims.fold<int>(0, (sum, c) => sum + (c.pointsSpent ?? rewardsById[c.rewardId]?.pointsCost ?? 0));
  }

  /// Saves the current price onto older claims, so it can't change later.
  /// Best-effort.
  Future<void> saveMissingPrices(List<UserReward> claims, Map<String, CampusReward> rewardsById) async {
    for (final c in claims) {
      final reward = rewardsById[c.rewardId];
      if (c.pointsSpent != null || reward == null) continue;
      try {
        await _userRewardsCollection.doc(UserReward.docId(c.userId, c.rewardId)).set({
          'pointsSpent': reward.pointsCost,
          'rewardName': reward.nameEn,
          'rewardType': reward.rewardType,
        }, SetOptions(merge: true));
      } catch (_) {
        // Not critical: the same value is used until it's saved.
      }
    }
  }

  /// Claims [reward], paying its current cost. Re-reads the reward first,
  /// so a reward that was just deactivated or repriced can't be claimed at
  /// the old price. Throws a StateError with a message for the player.
  Future<UserReward> claimReward(String userId, CampusReward reward, {required int availablePoints}) async {
    final claimRef = _userRewardsCollection.doc(UserReward.docId(userId, reward.id));

    return _db.runTransaction((tx) async {
      final latestDoc = await tx.get(_rewardsCollection.doc(reward.id));
      if (!latestDoc.exists) throw StateError(tr('This reward is no longer available.', 'Ganjaran ini tidak lagi tersedia.'));
      final latest = CampusReward.fromFirestore(latestDoc.id, latestDoc.data()!);
      if (!latest.isAvailable) throw StateError(tr('This reward is no longer available.', 'Ganjaran ini tidak lagi tersedia.'));
      if (latest.pointsCost != reward.pointsCost) {
        throw StateError(tr('The cost of this reward changed to ${latest.pointsCost} points. Pull down to refresh.', 'Harga ganjaran ini telah berubah kepada ${latest.pointsCost} mata. Tarik ke bawah untuk muat semula.'));
      }
      if (availablePoints < latest.pointsCost) throw StateError(tr('You don\'t have enough points for this reward yet.', 'Mata anda belum mencukupi untuk ganjaran ini.'));

      final existing = await tx.get(claimRef);
      if (existing.exists) throw StateError(tr('You\'ve already claimed this reward.', 'Anda sudah menuntut ganjaran ini.'));

      final claim = UserReward(
        userId: userId,
        rewardId: latest.id,
        claimedAt: DateTime.now(),
        pointsSpent: latest.pointsCost,
        rewardName: latest.nameEn,
        rewardType: latest.rewardType,
      );
      tx.set(claimRef, claim.toFirestoreMap());
      return claim;
      // Read the claims again next time, whatever happened.
    }).whenComplete(() => _userRewards.invalidate(userId));
  }

  // Certificate designs and frames are downloaded once per session.
  static final Map<String, Future<RewardAsset?>> _assetCache = {};

  Future<RewardAsset?> fetchAsset(String rewardId) {
    return _assetCache.putIfAbsent(rewardId, () async {
      try {
        final doc = await _db.collection('rewardAssets').doc(rewardId).get();
        final data = doc.data();
        final bytes = decodeBase64Image(data?['image'] as String?);
        if (bytes == null) return null;
        return RewardAsset(
          bytes,
          width: (data?['width'] as num?)?.toInt(),
          height: (data?['height'] as num?)?.toInt(),
        );
      } catch (_) {
        _assetCache.remove(rewardId); // try again next time
        return null;
      }
    });
  }
}
