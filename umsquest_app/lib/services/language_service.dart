import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/localized_text.dart';
import 'app_status_service.dart';

const String _kLanguageKey = 'app_language';

/// The language players read the campus content in (Settings › Language
/// Preference): 'en' or 'ms', saved on this device like dark mode. Until a
/// player picks one, the admin's default language is used (the admin
/// portal's Settings › General, appConfig/general.defaultLanguage).
///
/// What changes language is the content written in the admin portal --
/// quests, places, rewards, badges, titles, leaderboards (see
/// AppLanguage). The app's own labels stay in English for now.
class LanguageService extends ChangeNotifier {
  String _code = AppLanguage.code;
  bool _chosen = false;

  /// 'en' or 'ms'.
  String get code => _code;
  bool get isMalay => _code == 'ms';

  /// Reads the player's saved choice before the first screen shows, so the
  /// app opens straight in their language. Without one, the admin's default
  /// arrives a moment later.
  Future<void> restore() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getString(_kLanguageKey);
      if (saved == 'en' || saved == 'ms') {
        _chosen = true;
        _apply(saved!);
        return;
      }
    } catch (_) {
      // Non-fatal: falls back to the default below.
    }
    // Not awaited: the first screen doesn't wait for the network.
    _applyAdminDefault();
  }

  Future<void> _applyAdminDefault() async {
    final general = await AppStatusService().fetchGeneral();
    if (!_chosen) _apply(general.defaultLanguage);
  }

  /// The player's choice in Settings.
  Future<void> setLanguage(String code) async {
    _chosen = true;
    _apply(code);
    try {
      await (await SharedPreferences.getInstance()).setString(_kLanguageKey, _code);
    } catch (_) {
      // Non-fatal: it applies for this session even if saving fails.
    }
  }

  void _apply(String code) {
    final next = code == 'ms' ? 'ms' : 'en';
    if (next == _code) return;
    _code = next;
    AppLanguage.apply(next);
    notifyListeners();

    // Screens read the texts straight from the models, so redraw every
    // screen (including ones further back in the navigation stack).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      void rebuild(Element element) {
        element.markNeedsBuild();
        element.visitChildren(rebuild);
      }

      WidgetsBinding.instance.rootElement?.visitChildren(rebuild);
    });
    WidgetsBinding.instance.scheduleFrame();
  }
}
