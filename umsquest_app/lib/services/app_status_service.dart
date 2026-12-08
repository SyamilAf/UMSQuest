import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/app_status.dart';
import '../models/localized_text.dart';

enum LegalKind { terms, privacy }

/// Reads the admin-owned `appConfig` documents (set in the admin portal's
/// Settings). These three are readable before sign-in, so the maintenance
/// screen also covers the sign-in page.
class AppStatusService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> get _statusRef => _db.collection('appConfig').doc('status');

  /// Live status: the app locks and unlocks the moment an admin changes it.
  /// Errors (offline, older rules) count as "open", so a hiccup never locks
  /// players out by mistake.
  Stream<AppStatus> watchStatus() {
    return _statusRef
        .snapshots()
        .map((doc) => doc.exists ? AppStatus.fromFirestore(doc.data()!) : const AppStatus())
        .handleError((Object error) {});
  }

  /// A fresh read from the server, for the "Check again" button.
  Future<AppStatus> fetchStatus({bool fromServer = false}) async {
    final doc = await _statusRef.get(fromServer ? const GetOptions(source: Source.server) : null);
    if (!doc.exists) return const AppStatus();
    return AppStatus.fromFirestore(doc.data()!);
  }

  Future<AppGeneralInfo> fetchGeneral() async {
    try {
      final doc = await _db.collection('appConfig').doc('general').get();
      if (!doc.exists) return const AppGeneralInfo();
      return AppGeneralInfo.fromFirestore(doc.data()!);
    } catch (_) {
      return const AppGeneralInfo();
    }
  }

  Future<LegalDocument> fetchLegal(LegalKind kind) async {
    final doc = await _db.collection('appConfig').doc('legal').get();
    final data = doc.data() ?? const <String, dynamic>{};
    final textKey = kind == LegalKind.terms ? 'termsOfService' : 'privacyPolicy';
    final dateKey = kind == LegalKind.terms ? 'termsUpdatedAt' : 'privacyUpdatedAt';
    // The Malay: translations.ms.termsOfService + its own termsUpdatedAt.
    final ms = msOf(data);
    final text = data[textKey];
    final updated = data[dateKey];
    final textMs = ms[textKey];
    final updatedMs = ms[dateKey];
    return LegalDocument(
      text: text is String ? text : '',
      updatedAt: updated is Timestamp ? updated.toDate() : null,
      textMs: textMs is String ? textMs : '',
      updatedAtMs: updatedMs is Timestamp ? updatedMs.toDate() : null,
    );
  }
}
