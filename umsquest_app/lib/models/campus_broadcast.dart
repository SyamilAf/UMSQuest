import 'package:cloud_firestore/cloud_firestore.dart';

import 'localized_text.dart';

/// An admin announcement (`broadcastNotifications`), written in the admin
/// portal's Notification Management -- the same message for everyone in
/// its audience, unlike the personal notifications the app sends itself.
///
/// category: 'announcement', 'quest_available' (New Quest),
/// 'location_added' (New Location), 'reward_available' (New Reward),
/// 'special_event' (Event) or 'system_update' (Maintenance).
///
/// actionTarget/actionId: where tapping it leads (see NotificationsScreen),
/// e.g. 'quest_detail' + a quest ID, or 'rewards' with no ID. Null means
/// information only.
///
/// It shows only while published, between [publishAt] and [expireAt], and
/// only to its [audience]. Announcements from before scheduling have no
/// status and use isActive instead.
class CampusBroadcast {
  final String id;
  final String category;

  /// The English, as written in the admin portal.
  final String titleEn;
  final String bodyEn;

  /// The Malay (translations.ms.title / body / actionLabel), {} when none.
  final Map<String, dynamic> ms;

  final String? actionTarget;
  final String? actionId;

  /// Text on the button in the opened announcement (English); null = a
  /// default.
  final String? actionLabelEn;

  String get title => AppLanguage.pick(titleEn, ms['title']);
  String get body => AppLanguage.pick(bodyEn, ms['body']);
  String? get actionLabel => actionLabelEn == null ? null : AppLanguage.pick(actionLabelEn!, ms['actionLabel']);
  final DateTime createdAt;
  final bool isActive;

  /// 'draft', 'published' or 'inactive'.
  final String status;

  /// 'all', 'student' or 'external'.
  final String audience;
  final DateTime? publishAt;
  final DateTime? expireAt;
  final bool pinned;

  /// Banner: a small thumbnail here (base64 JPEG), the full image in
  /// broadcastImages/{id}.
  final bool hasImage;
  final String? imageThumb;

  const CampusBroadcast({
    required this.id,
    required this.category,
    required String title,
    required String body,
    this.ms = const {},
    this.actionTarget,
    this.actionId,
    String? actionLabel,
    required this.createdAt,
    this.isActive = true,
    this.status = 'published',
    this.audience = 'all',
    this.publishAt,
    this.expireAt,
    this.pinned = false,
    this.hasImage = false,
    this.imageThumb,
  })  : titleEn = title,
        bodyEn = body,
        actionLabelEn = actionLabel;

  factory CampusBroadcast.fromFirestore(String id, Map<String, dynamic> data) {
    final isActive = data['isActive'] as bool? ?? true;
    final status = data['status'] as String? ?? (isActive ? 'published' : 'inactive');
    final target = data['actionTarget'] as String?;
    return CampusBroadcast(
      id: id,
      category: data['category'] as String? ?? 'announcement',
      title: data['title'] as String? ?? '',
      body: data['body'] as String? ?? '',
      ms: msOf(data),
      actionTarget: target == null || target.isEmpty ? null : target,
      actionId: data['actionId'] as String?,
      actionLabel: data['actionLabel'] as String?,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      isActive: isActive,
      status: status,
      audience: data['audience'] as String? ?? 'all',
      publishAt: (data['publishAt'] as Timestamp?)?.toDate(),
      expireAt: (data['expireAt'] as Timestamp?)?.toDate(),
      pinned: data['pinned'] == true,
      hasImage: data['hasImage'] == true,
      imageThumb: data['imageThumb'] as String?,
    );
  }

  /// When it went out (for sorting and the time shown in the inbox).
  DateTime get sentAt => publishAt ?? createdAt;

  /// Should this player see it right now?
  bool isVisibleTo({required bool isStudent, required DateTime now}) {
    if (status != 'published') return false;
    if (publishAt != null && publishAt!.isAfter(now)) return false;
    if (expireAt != null && !expireAt!.isAfter(now)) return false;
    if (audience == 'student') return isStudent;
    if (audience == 'external') return !isStudent;
    return true;
  }
}
