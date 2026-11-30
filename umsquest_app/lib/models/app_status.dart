import 'package:cloud_firestore/cloud_firestore.dart';

/// The app's system-wide status, backed by the single admin-owned Firestore
/// document `appConfig/status` (Settings > System & Maintenance in the admin
/// portal).
///
/// While maintenance is active, MaintenanceGate replaces the whole app with
/// the maintenance screen, and the Firestore rules refuse player writes, so
/// it's a real lockout rather than a notice that can be dismissed.
class AppStatus {
  static const defaultTitle = 'We’ll be back soon';
  static const defaultMessage =
      'UMSQuest is temporarily unavailable while we carry out maintenance. Please check back later.';

  final bool maintenanceMode;
  final String title;
  final String message;

  /// When the lockout begins. Null = as soon as the admin turns it on.
  final DateTime? startAt;

  /// When the app opens again by itself. Null = when the admin turns it off.
  final DateTime? endAt;

  /// An estimate shown to players when there's no fixed end time.
  final DateTime? expectedAt;

  const AppStatus({
    this.maintenanceMode = false,
    this.title = defaultTitle,
    this.message = defaultMessage,
    this.startAt,
    this.endAt,
    this.expectedAt,
  });

  factory AppStatus.fromFirestore(Map<String, dynamic> data) {
    String text(String key, String fallback) {
      final value = data[key];
      return value is String && value.trim().isNotEmpty ? value.trim() : fallback;
    }

    return AppStatus(
      maintenanceMode: data['maintenanceMode'] as bool? ?? false,
      title: text('maintenanceTitle', defaultTitle),
      message: text('maintenanceMessage', defaultMessage),
      startAt: _date(data['maintenanceStartAt']),
      endAt: _date(data['maintenanceEndAt']),
      expectedAt: _date(data['maintenanceExpectedAt']),
    );
  }

  static DateTime? _date(dynamic value) => value is Timestamp ? value.toDate() : null;

  /// Same rule as maintenancePhase() in the admin portal and appOpen() in
  /// firestore.rules: switched on, the start has come, the end hasn't.
  bool isLockedAt(DateTime now) {
    if (!maintenanceMode) return false;
    if (startAt != null && now.isBefore(startAt!)) return false;
    if (endAt != null && !now.isBefore(endAt!)) return false;
    return true;
  }

  /// The time shown as "Expected back".
  DateTime? get backBy => endAt ?? expectedAt;

  /// The next moment the lock turns on or off by itself, so the gate can
  /// re-check exactly then without polling.
  DateTime? nextChangeAfter(DateTime now) {
    if (!maintenanceMode) return null;
    if (startAt != null && now.isBefore(startAt!)) return startAt;
    if (endAt != null && now.isBefore(endAt!)) return endAt;
    return null;
  }
}

/// The app-wide details an admin sets in Settings > General.
class AppGeneralInfo {
  final String appName;
  final String supportEmail;

  const AppGeneralInfo({this.appName = 'UMSQuest', this.supportEmail = ''});

  factory AppGeneralInfo.fromFirestore(Map<String, dynamic> data) {
    final name = data['appName'];
    final email = data['supportEmail'];
    return AppGeneralInfo(
      appName: name is String && name.trim().isNotEmpty ? name.trim() : 'UMSQuest',
      supportEmail: email is String ? email.trim() : '',
    );
  }
}

/// Terms of Service or Privacy Policy, written by an admin in Settings > About.
class LegalDocument {
  final String text;
  final DateTime? updatedAt;

  const LegalDocument({this.text = '', this.updatedAt});

  bool get isEmpty => text.trim().isEmpty;
}
