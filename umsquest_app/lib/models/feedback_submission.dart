import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../models/localized_text.dart';

/// A feedback category: its key in Firestore, label and icon.
class FeedbackType {
  final String key;
  final String labelEn;
  final String labelMs;
  final IconData icon;
  final String hintEn;
  final String hintMs;

  const FeedbackType(this.key, this.labelEn, this.labelMs, this.icon, this.hintEn, this.hintMs);

  /// The name and the message box's hint in the app's language.
  String get label => tr(labelEn, labelMs);
  String get hint => tr(hintEn, hintMs);
}

/// The categories players can choose from (the admin portal's Insights &
/// Reports uses the same keys).
const List<FeedbackType> feedbackTypes = [
  FeedbackType('general', 'General Feedback', 'Maklum Balas Umum', Icons.chat_bubble_outline, 'Tell us what you think...', 'Beritahu kami pendapat anda...'),
  FeedbackType('suggestion', 'Suggestion', 'Cadangan', Icons.lightbulb_outline, 'What would make UMSQuest better?', 'Apakah yang boleh menjadikan UMSQuest lebih baik?'),
  FeedbackType('bug', 'Bug / Technical Issue', 'Pepijat / Masalah Teknikal', Icons.bug_report_outlined, 'What happened, and what did you expect?', 'Apakah yang berlaku, dan apakah yang anda jangkakan?'),
  FeedbackType('quest', 'Quest Problem', 'Masalah Misi', Icons.flag_outlined, 'Which part of the quest didn\'t work?', 'Bahagian misi yang manakah tidak berfungsi?'),
  FeedbackType('location', 'Location Info', 'Maklumat Lokasi', Icons.place_outlined, 'What should we fix or add about this place?', 'Apakah yang perlu kami betulkan atau tambah tentang tempat ini?'),
];

FeedbackType feedbackTypeFor(String key) =>
    feedbackTypes.firstWhere((t) => t.key == key, orElse: () => feedbackTypes.first);

/// The admin's steps for a piece of feedback, in order.
const List<String> feedbackStatuses = ['New', 'Reviewed', 'In Progress', 'Resolved'];

String normalizeFeedbackStatus(Object? value) {
  final s = (value as String? ?? '').toLowerCase().replaceAll('_', ' ').trim();
  if (s == 'reviewed') return 'Reviewed';
  if (s == 'in progress') return 'In Progress';
  if (s == 'resolved' || s == 'closed') return 'Resolved';
  return 'New';
}

/// New feedback being sent from the app (`feedback` collection). Status
/// always starts as 'New'; the admin moves it on from the admin portal.
class FeedbackSubmission {
  final String userId;
  final String userName;
  final String userType;
  final String type;
  final String title;
  final int? rating;
  final String message;
  final String? relatedQuestId;
  final String? relatedQuestName;
  final String? relatedLocationId;
  final String? relatedLocationName;

  /// 'android', 'ios', ... to help with bug reports.
  final String? platform;

  const FeedbackSubmission({
    required this.userId,
    required this.userName,
    required this.userType,
    required this.type,
    required this.title,
    this.rating,
    required this.message,
    this.relatedQuestId,
    this.relatedQuestName,
    this.relatedLocationId,
    this.relatedLocationName,
    this.platform,
  });

  Map<String, dynamic> toFirestoreMap() {
    return {
      'userId': userId,
      'userName': userName,
      'userType': userType,
      'type': type,
      'title': title,
      if (rating != null) 'rating': rating,
      'message': message,
      if (relatedQuestId != null) 'relatedQuestId': relatedQuestId,
      if (relatedQuestName != null) 'relatedQuestName': relatedQuestName,
      if (relatedLocationId != null) 'relatedLocationId': relatedLocationId,
      if (relatedLocationName != null) 'relatedLocationName': relatedLocationName,
      if (platform != null) 'platform': platform,
      'createdAt': FieldValue.serverTimestamp(),
      'status': 'New',
    };
  }
}

/// A reply from the UMSQuest team, written in the admin portal.
class FeedbackReply {
  final String text;
  final DateTime? at;

  const FeedbackReply({required this.text, this.at});
}

/// One status change, for the progress timeline.
class FeedbackStatusChange {
  final String status;
  final DateTime? at;

  const FeedbackStatusChange({required this.status, this.at});
}

/// A player's own feedback, as shown under My Feedback.
class FeedbackItem {
  final String id;
  final String type;
  final String title;
  final String message;
  final int? rating;
  final String status;
  final DateTime? createdAt;
  final String? relatedQuestName;
  final String? relatedLocationName;
  final List<FeedbackReply> replies;
  final List<FeedbackStatusChange> history;

  const FeedbackItem({
    required this.id,
    required this.type,
    required this.title,
    required this.message,
    this.rating,
    required this.status,
    this.createdAt,
    this.relatedQuestName,
    this.relatedLocationName,
    this.replies = const [],
    this.history = const [],
  });

  factory FeedbackItem.fromFirestore(String id, Map<String, dynamic> d) {
    final message = d['message'] as String? ?? '';
    final title = (d['title'] as String?)?.trim() ?? '';
    final firstLine = message.trim().split('\n').first;
    final rating = (d['rating'] as num?)?.toInt();
    DateTime? at(Object? v) => v is Timestamp ? v.toDate() : null;

    final replies = ((d['replies'] as List?) ?? const [])
        .whereType<Map>()
        .map((r) => FeedbackReply(text: r['text'] as String? ?? '', at: at(r['at'])))
        .where((r) => r.text.isNotEmpty)
        .toList()
      ..sort((a, b) => (a.at ?? DateTime(0)).compareTo(b.at ?? DateTime(0)));
    final history = ((d['statusHistory'] as List?) ?? const [])
        .whereType<Map>()
        .map((h) => FeedbackStatusChange(status: normalizeFeedbackStatus(h['status']), at: at(h['at'])))
        .toList()
      ..sort((a, b) => (a.at ?? DateTime(0)).compareTo(b.at ?? DateTime(0)));

    return FeedbackItem(
      id: id,
      type: d['type'] as String? ?? 'general',
      title: title.isNotEmpty ? title : (firstLine.length > 60 ? '${firstLine.substring(0, 57)}...' : firstLine),
      message: message,
      rating: rating != null && rating >= 1 && rating <= 5 ? rating : null,
      status: normalizeFeedbackStatus(d['status']),
      createdAt: at(d['createdAt']),
      relatedQuestName: d['relatedQuestName'] as String?,
      relatedLocationName: d['relatedLocationName'] as String?,
      replies: replies,
      history: history,
    );
  }

  /// When it reached [status], if known.
  DateTime? reachedAt(String status) {
    if (status == 'New') return createdAt;
    for (final h in history.reversed) {
      if (h.status == status) return h.at;
    }
    return null;
  }
}
