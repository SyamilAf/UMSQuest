import 'package:cloud_firestore/cloud_firestore.dart';

import 'campus_broadcast.dart';
import 'localized_text.dart';

/// A single notification shown in NotificationsScreen -- merges two
/// genuinely different underlying sources into one unified list:
///
/// source == 'personal': backed by Firestore's `notifications` collection
/// (per-user documents, same trust model as questProgress/userBadges: the
/// app creates these itself, but only as a direct result of something
/// genuinely happening -- a quest completing, a badge unlocking -- never
/// fabricated).
///
/// source == 'broadcast': derived from an admin-authored CampusBroadcast
/// (the SAME message shown to every user) cross-referenced with this
/// specific user's own read status (see BroadcastReadRecord) -- since
/// "read" is inherently personal even though the message itself isn't.
/// See NotificationsService for how markAsRead branches on this.
///
/// type distinguishes the two kinds from the brief:
///   'informational' -- just read, never redirects anywhere.
///   'actionable'    -- tappable, redirects via actionTarget/actionId.
///
/// actionTarget is resolved by NotificationsScreen into a navigation:
/// 'quest_detail', 'location_detail', 'reward_detail', 'leaderboard_event',
/// 'badge_detail', 'feedback_detail' (these use actionId), and 'quests_tab',
/// 'map', 'rewards', 'leaderboard', 'badges', 'feedback', 'student_hub'
/// (no ID). Null = information only.
class NotificationItem {
  final String id;
  final String userId;
  final String type;
  final String category;

  /// The English, and the Malay (`translations.ms.title` / `body` /
  /// `actionLabel`, {} when none). Notifications from before the app was
  /// bilingual have English only.
  final String titleEn;
  final String bodyEn;
  final Map<String, dynamic> ms;

  final String? actionTarget;
  final String? actionId;
  final bool isRead;
  final DateTime createdAt;
  final String source;

  /// Admin announcements only: button text (English), pinned to the top,
  /// banner.
  final String? actionLabelEn;

  /// The texts in the app's language.
  String get title => AppLanguage.pick(titleEn, ms['title']);
  String get body => AppLanguage.pick(bodyEn, ms['body']);
  String? get actionLabel => actionLabelEn == null ? null : AppLanguage.pick(actionLabelEn!, ms['actionLabel']);

  final bool pinned;
  final bool hasImage;
  final String? imageThumb;

  const NotificationItem({
    required this.id,
    required this.userId,
    required this.type,
    required this.category,
    required String title,
    required String body,
    this.ms = const {},
    this.actionTarget,
    this.actionId,
    this.isRead = false,
    required this.createdAt,
    this.source = 'personal',
    String? actionLabel,
    this.pinned = false,
    this.hasImage = false,
    this.imageThumb,
  })  : titleEn = title,
        bodyEn = body,
        actionLabelEn = actionLabel;

  NotificationItem copyWith({bool? isRead}) => NotificationItem(
        id: id,
        userId: userId,
        type: type,
        category: category,
        title: titleEn,
        body: bodyEn,
        ms: ms,
        actionTarget: actionTarget,
        actionId: actionId,
        isRead: isRead ?? this.isRead,
        createdAt: createdAt,
        source: source,
        actionLabel: actionLabelEn,
        pinned: pinned,
        hasImage: hasImage,
        imageThumb: imageThumb,
      );

  bool get isActionable => type == 'actionable';
  bool get isBroadcast => source == 'broadcast';

  factory NotificationItem.fromFirestore(String id, Map<String, dynamic> data) {
    return NotificationItem(
      id: id,
      userId: data['userId'] as String? ?? '',
      type: data['type'] as String? ?? 'informational',
      category: data['category'] as String? ?? 'system_update',
      title: data['title'] as String? ?? '',
      body: data['body'] as String? ?? '',
      ms: msOf(data),
      actionTarget: data['actionTarget'] as String?,
      actionId: data['actionId'] as String?,
      isRead: data['isRead'] as bool? ?? false,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      source: 'personal',
    );
  }

  /// Converts an admin-authored broadcast into a displayable item, given
  /// whether THIS specific user has already read it.
  factory NotificationItem.fromBroadcast(CampusBroadcast broadcast, {required String userId, required bool isRead}) {
    return NotificationItem(
      id: broadcast.id,
      userId: userId,
      type: broadcast.actionTarget != null ? 'actionable' : 'informational',
      category: broadcast.category,
      title: broadcast.titleEn,
      body: broadcast.bodyEn,
      ms: broadcast.ms,
      actionTarget: broadcast.actionTarget,
      actionId: broadcast.actionId,
      isRead: isRead,
      createdAt: broadcast.sentAt,
      source: 'broadcast',
      actionLabel: broadcast.actionLabelEn,
      pinned: broadcast.pinned,
      hasImage: broadcast.hasImage,
      imageThumb: broadcast.imageThumb,
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'userId': userId,
      'type': type,
      'category': category,
      'title': titleEn,
      'body': bodyEn,
      if (ms.isNotEmpty) 'translations': {'ms': ms},
      if (actionTarget != null) 'actionTarget': actionTarget,
      if (actionId != null) 'actionId': actionId,
      'isRead': isRead,
      'createdAt': FieldValue.serverTimestamp(),
    };
  }
}
