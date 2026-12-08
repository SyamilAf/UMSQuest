import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/notification_item.dart';
import 'broadcasts_service.dart';

/// Reads and writes the signed-in user's notifications -- a MERGE of two
/// sources (see NotificationItem's doc comment):
///   - personal (`notifications`): created by the app itself, only as the
///     direct result of something real happening.
///   - broadcast (`broadcastNotifications` + `userBroadcastReads`):
///     admin-authored messages shown to everyone, with per-user read
///     tracking layered on top via BroadcastsService.
/// Callers (NotificationsScreen) just see one unified, sorted list --
/// unaware of which source each item actually came from.
class NotificationsService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final BroadcastsService _broadcastsService = BroadcastsService();

  CollectionReference<Map<String, dynamic>> get _collection => _db.collection('notifications');

  /// [isStudent]: decides which announcements apply (looked up when null).
  /// Pinned announcements come first, then everything newest first.
  Future<List<NotificationItem>> fetchNotifications(String userId, {int limit = 50, bool? isStudent}) async {
    // The three reads go out together rather than one after another.
    final personalRead = _collection.where('userId', isEqualTo: userId).get();
    final broadcastsRead = _studentOrLookUp(userId, isStudent).then(
      (student) => _broadcastsService.fetchVisibleBroadcasts(isStudent: student),
    );
    final readIdsRead = _broadcastsService.fetchReadBroadcastIds(userId);
    // Wait on all of them, so a failure among them is never unhandled.
    await Future.wait([personalRead, broadcastsRead, readIdsRead], eagerError: true);

    final personalItems = (await personalRead).docs.map((doc) => NotificationItem.fromFirestore(doc.id, doc.data()));
    final broadcasts = await broadcastsRead;
    final readBroadcastIds = await readIdsRead;
    final broadcastItems = broadcasts.map(
      (b) => NotificationItem.fromBroadcast(b, userId: userId, isRead: readBroadcastIds.contains(b.id)),
    );

    final items = [...personalItems, ...broadcastItems].toList()
      ..sort((a, b) {
        if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
        return b.createdAt.compareTo(a.createdAt);
      });
    return items.take(limit).toList();
  }

  /// [isStudent], or looked up on the player's profile when null.
  Future<bool> _studentOrLookUp(String userId, bool? isStudent) async {
    if (isStudent != null) return isStudent;
    try {
      final profile = await _db.collection('users').doc(userId).get();
      return profile.data()?['userType'] == 'student';
    } catch (_) {
      return false;
    }
  }

  Future<int> unreadCount(String userId, {bool? isStudent}) async {
    final items = await fetchNotifications(userId, limit: 1000, isStudent: isStudent);
    return items.where((item) => !item.isRead).length;
  }

  Future<void> markAsRead(NotificationItem item) async {
    if (item.isBroadcast) {
      await _broadcastsService.markBroadcastRead(item.userId, item.id);
    } else {
      await _collection.doc(item.id).update({'isRead': true});
    }
  }

  Future<void> markAllAsRead(String userId, {bool? isStudent}) async {
    final items = await fetchNotifications(userId, limit: 1000, isStudent: isStudent);
    final unreadPersonalIds = items.where((i) => !i.isRead && !i.isBroadcast).map((i) => i.id).toList();
    final unreadBroadcastIds = items.where((i) => !i.isRead && i.isBroadcast).map((i) => i.id).toList();

    if (unreadPersonalIds.isNotEmpty) {
      final batch = _db.batch();
      for (final id in unreadPersonalIds) {
        batch.update(_collection.doc(id), {'isRead': true});
      }
      await batch.commit();
    }

    if (unreadBroadcastIds.isNotEmpty) {
      await _broadcastsService.markAllBroadcastsRead(userId, unreadBroadcastIds);
    }
  }

  Future<void> _create(NotificationItem item) async {
    await _collection.add(item.toFirestoreMap());
  }

  // Each notification is saved in English with its Bahasa Melayu beside it
  // (translations.ms.title / body, the same shape the admin portal writes),
  // so it shows in whichever language the player picks later. The ...Ms
  // names: the item's Malay name, or null to use the English name.

  /// Informational -- shown right after a quest is genuinely completed
  /// (see QuestDetailScreen's completion methods).
  Future<void> notifyQuestCompleted({
    required String userId,
    required String questName,
    String? questNameMs,
    required int points,
  }) {
    return _create(NotificationItem(
      id: '',
      userId: userId,
      type: 'informational',
      category: 'quest_completed',
      title: 'Quest Completed',
      body: 'You completed "$questName" and earned $points points.',
      ms: {
        'title': 'Misi Selesai',
        'body': 'Anda telah menyelesaikan "${questNameMs ?? questName}" dan memperoleh $points mata.',
      },
      createdAt: DateTime.now(),
    ));
  }

  /// Actionable -- shown right after a badge is genuinely earned (see
  /// BadgesService.checkAndAwardBadges). Redirects to that badge's entry
  /// in Badge History.
  Future<void> notifyBadgeUnlocked({
    required String userId,
    required String badgeId,
    required String badgeName,
    String? badgeNameMs,
  }) {
    return _create(NotificationItem(
      id: '',
      userId: userId,
      type: 'actionable',
      category: 'badge_unlocked',
      title: 'Badge Unlocked',
      body: 'You earned the "$badgeName" badge!',
      ms: {
        'title': 'Lencana Dibuka',
        'body': 'Anda telah memperoleh lencana "${badgeNameMs ?? badgeName}"!',
      },
      actionTarget: 'badge_detail',
      actionId: badgeId,
      createdAt: DateTime.now(),
    ));
  }

  /// Informational -- shown right after a reward is genuinely claimed (see
  /// RewardsScreen._claimReward). No redirect needed since the user is
  /// already on the Rewards screen when this happens.
  Future<void> notifyRewardClaimed({
    required String userId,
    required String rewardName,
    String? rewardNameMs,
  }) {
    return _create(NotificationItem(
      id: '',
      userId: userId,
      type: 'informational',
      category: 'reward_claimed',
      title: 'Reward Claimed',
      body: 'You claimed "$rewardName".',
      ms: {
        'title': 'Ganjaran Dituntut',
        'body': 'Anda telah menuntut "${rewardNameMs ?? rewardName}".',
      },
      createdAt: DateTime.now(),
    ));
  }

  /// Actionable -- shown the moment a student's points genuinely cross the
  /// Student Features threshold for the first time (see
  /// DashboardScreen._loadUserStats, which detects the actual crossing
  /// rather than firing every time points are simply above it). Redirects
  /// to the Student Hub card on Profile.
  Future<void> notifyStudentFeaturesUnlocked({required String userId}) {
    return _create(NotificationItem(
      id: '',
      userId: userId,
      type: 'actionable',
      category: 'student_features_unlocked',
      title: 'Student Features Unlocked',
      body: 'You\'ve unlocked exclusive features for UMS students!',
      ms: const {
        'title': 'Ciri Pelajar Dibuka',
        'body': 'Anda telah membuka ciri eksklusif untuk pelajar UMS!',
      },
      actionTarget: 'student_hub',
      createdAt: DateTime.now(),
    ));
  }

  /// Informational -- shown the moment a level-up is genuinely detected
  /// (see DashboardScreen._loadUserStats). "Milestone" is scoped to level-
  /// ups specifically for now, since level is already the app's core
  /// progression metric; other milestone types (e.g. quest-count
  /// thresholds) could be added the same way later if wanted.
  Future<void> notifyMilestoneReached({
    required String userId,
    required int level,
  }) {
    return _create(NotificationItem(
      id: '',
      userId: userId,
      type: 'informational',
      category: 'milestone_reached',
      title: 'Milestone Reached',
      body: 'You\'ve reached Level $level!',
      ms: {
        'title': 'Pencapaian Baharu',
        'body': 'Anda telah mencapai Tahap $level!',
      },
      createdAt: DateTime.now(),
    ));
  }
}
