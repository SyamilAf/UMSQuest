import 'package:cloud_firestore/cloud_firestore.dart';

import 'localized_text.dart';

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

  /// The admin portal's Malay defaults (DEFAULT_MAINTENANCE_MS).
  static const defaultTitleMs = 'Kami akan kembali sebentar lagi';
  static const defaultMessageMs =
      'UMSQuest tidak dapat digunakan buat sementara waktu kerana kerja penyelenggaraan. Sila cuba lagi nanti.';

  final bool maintenanceMode;

  /// The English, and the Malay (null = show the English).
  final String titleEn;
  final String messageEn;
  final String? titleMs;
  final String? messageMs;

  /// The title and message in the app's language.
  String get title => AppLanguage.pick(titleEn, titleMs);
  String get message => AppLanguage.pick(messageEn, messageMs);

  /// When the lockout begins. Null = as soon as the admin turns it on.
  final DateTime? startAt;

  /// When the app opens again by itself. Null = when the admin turns it off.
  final DateTime? endAt;

  /// An estimate shown to players when there's no fixed end time.
  final DateTime? expectedAt;

  const AppStatus({
    this.maintenanceMode = false,
    String title = defaultTitle,
    String message = defaultMessage,
    this.titleMs = defaultTitleMs,
    this.messageMs = defaultMessageMs,
    this.startAt,
    this.endAt,
    this.expectedAt,
  })  : titleEn = title,
        messageEn = message;

  factory AppStatus.fromFirestore(Map<String, dynamic> data) {
    String text(String key, String fallback) {
      final value = data[key];
      return value is String && value.trim().isNotEmpty ? value.trim() : fallback;
    }

    // Same rule as the admin portal: until a title or message was saved,
    // both languages use the defaults; after that, Malay left empty shows
    // the English.
    final ms = msOf(data);
    final saved = text('maintenanceTitle', '').isNotEmpty || text('maintenanceMessage', '').isNotEmpty;
    return AppStatus(
      maintenanceMode: data['maintenanceMode'] as bool? ?? false,
      title: text('maintenanceTitle', defaultTitle),
      message: text('maintenanceMessage', defaultMessage),
      titleMs: msText(ms, 'maintenanceTitle') ?? (saved ? null : defaultTitleMs),
      messageMs: msText(ms, 'maintenanceMessage') ?? (saved ? null : defaultMessageMs),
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

  /// The language the app starts in until a player picks one: 'en' or 'ms'.
  final String defaultLanguage;

  const AppGeneralInfo({this.appName = 'UMSQuest', this.supportEmail = '', this.defaultLanguage = 'en'});

  factory AppGeneralInfo.fromFirestore(Map<String, dynamic> data) {
    final name = data['appName'];
    final email = data['supportEmail'];
    return AppGeneralInfo(
      appName: name is String && name.trim().isNotEmpty ? name.trim() : 'UMSQuest',
      supportEmail: email is String ? email.trim() : '',
      defaultLanguage: data['defaultLanguage'] == 'ms' ? 'ms' : 'en',
    );
  }
}

/// Terms of Service or Privacy Policy from `appConfig/legal`, as an admin
/// wrote it in the admin portal (Markdown, see LegalMarkdown). The Malay
/// version has its own "last updated" date; without Malay, the English
/// shows with the English date.
class LegalDocument {
  final String textEn;
  final DateTime? updatedAtEn;
  final String textMs;
  final DateTime? updatedAtMs;

  const LegalDocument({String text = '', DateTime? updatedAt, this.textMs = '', this.updatedAtMs})
      : textEn = text,
        updatedAtEn = updatedAt;

  bool get _showMalay => AppLanguage.isMalay && textMs.trim().isNotEmpty;

  /// The text in the app's language, and that version's date.
  String get text => _showMalay ? textMs : textEn;
  DateTime? get updatedAt => _showMalay ? updatedAtMs : updatedAtEn;

  bool get isEmpty => text.trim().isEmpty;
}
