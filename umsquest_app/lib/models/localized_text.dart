/// Bahasa Melayu for the content written in the admin portal.
///
/// Every content document keeps its English text in the usual fields. The
/// Malay is in an optional map on the same document, with the same field
/// names: `translations.ms.name`, `translations.ms.description`, ...
/// (list items such as quest checkpoints are matched by their id).
///
/// The models keep both: the English in their `...En` fields (what anything
/// saved back to Firestore must use) and the Malay beside it. Their usual
/// getters (`name`, `description`, ...) give the text in the app's
/// language: the Malay when Bahasa Melayu is chosen and there is some,
/// otherwise the English. So switching language needs no reload, only a
/// redraw (LanguageService does both).
class AppLanguage {
  AppLanguage._();

  static String _code = 'en';

  /// 'en' or 'ms'.
  static String get code => _code;
  static bool get isMalay => _code == 'ms';

  /// Set by LanguageService only.
  static void apply(String code) => _code = code == 'ms' ? 'ms' : 'en';

  /// [en], or the Malay text [ms] when the app is in Bahasa Melayu and it
  /// has some.
  static String pick(String en, Object? ms) {
    if (!isMalay || ms is! String) return en;
    final text = ms.trim();
    return text.isEmpty ? en : text;
  }
}

/// The app's own text (buttons, headings, messages) in the app's language:
/// [en] or its Bahasa Melayu [ms]. Wording rules for the Malay: natural
/// standard Malaysian Malay, "Misi" for quest, "Carta Kedudukan" for
/// leaderboard, "Lencana" badge, "Ganjaran" reward, "Mata" points,
/// "Tahap" level.
String tr(String en, String ms) => AppLanguage.isMalay ? ms : en;

/// A document's `translations.ms` map ({} when it has none).
Map<String, dynamic> msOf(Map<String, dynamic>? data) {
  final translations = data?['translations'];
  if (translations is! Map) return const {};
  final ms = translations['ms'];
  return ms is Map ? Map<String, dynamic>.from(ms) : const {};
}

/// Malay list items keyed by their id, e.g. `translations.ms.checkpoints`.
Map<String, Map<String, dynamic>> msById(Object? list) {
  if (list is! List) return const {};
  return {
    for (final item in list)
      if (item is Map && item['id'] is String) item['id'] as String: Map<String, dynamic>.from(item),
  };
}

/// A string from a Malay map, or null.
String? msText(Map<String, dynamic> ms, String key) {
  final value = ms[key];
  return value is String && value.trim().isNotEmpty ? value.trim() : null;
}
