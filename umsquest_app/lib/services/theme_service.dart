import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/campus_reward.dart';
import '../models/user_reward.dart';
import '../theme/app_colors.dart';

const String _kDarkModeKey = 'dark_mode_enabled';
const String _kThemeIdKey = 'app_theme_id';
const String _kThemeColorsKey = 'app_theme_colors';

/// Holds the app's display settings:
///
/// - Light/dark mode, saved on this device only (a display preference).
/// - The App Theme reward in use (brand colours, see ThemePalette). The
///   choice is saved on the player's account (users/{uid}.activeThemeId)
///   so it follows them to other phones, and cached on the device so the
///   app opens straight in the right colours.
class ThemeService extends ChangeNotifier {
  bool _isDarkMode = false;
  bool _isLoaded = false;
  String? _activeThemeId;

  bool get isDarkMode => _isDarkMode;
  bool get isLoaded => _isLoaded;

  /// The App Theme reward in use, or null for the standard colours.
  String? get activeThemeId => _activeThemeId;

  ThemeService() {
    _loadPreference();
  }

  Future<void> _loadPreference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _isDarkMode = prefs.getBool(_kDarkModeKey) ?? false;
      final themeId = prefs.getString(_kThemeIdKey);
      final colors = prefs.getStringList(_kThemeColorsKey);
      if (themeId != null && colors != null && colors.length == 3) {
        _activeThemeId = themeId;
        AppColors.setPalette(ThemePalette(
          primary: Color(int.parse(colors[0])),
          headerStart: Color(int.parse(colors[1])),
          headerEnd: Color(int.parse(colors[2])),
        ));
      }
    } catch (_) {
      // Non-fatal -- just defaults to light mode and standard colours.
    } finally {
      _isLoaded = true;
      notifyListeners();
    }
  }

  Future<void> setDarkMode(bool value) async {
    _isDarkMode = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kDarkModeKey, value);
    } catch (_) {
      // Non-fatal -- the choice still applies for this session even if
      // persisting it fails; it just won't survive a restart.
    }
  }

  /// The colours of an App Theme reward.
  static ThemePalette paletteOf(CampusReward reward) {
    final standard = ThemePalette.standard;
    return ThemePalette(
      primary: parseHexColor(reward.config['primary'] as String?, standard.primary),
      headerStart: parseHexColor(reward.config['headerStart'] as String?, standard.headerStart),
      headerEnd: parseHexColor(reward.config['headerEnd'] as String?, standard.headerEnd),
    );
  }

  /// Switches the app to [reward]'s colours, or back to the standard ones
  /// with null. (Saving the choice on the account is AuthService's job.)
  Future<void> applyTheme(CampusReward? reward) async {
    final palette = reward == null ? ThemePalette.standard : paletteOf(reward);
    _activeThemeId = reward?.id;
    _setPalette(palette);
    try {
      final prefs = await SharedPreferences.getInstance();
      if (reward == null) {
        await prefs.remove(_kThemeIdKey);
        await prefs.remove(_kThemeColorsKey);
      } else {
        await prefs.setString(_kThemeIdKey, reward.id);
        await prefs.setStringList(_kThemeColorsKey, [
          '${palette.primary.toARGB32()}',
          '${palette.headerStart.toARGB32()}',
          '${palette.headerEnd.toARGB32()}',
        ]);
      }
    } catch (_) {
      // Non-fatal: it applies for this session.
    }
  }

  /// Makes the app match the signed-in player's saved theme (null when
  /// signed out). Uses the reward's current colours, and falls back to the
  /// standard theme if the reward was removed or isn't theirs.
  Future<void> syncWithAccount(String? userId, String? themeId) async {
    if (userId == null || themeId == null) {
      if (_activeThemeId != null) await applyTheme(null);
      return;
    }
    try {
      final db = FirebaseFirestore.instance;
      final results = await Future.wait([
        db.collection('rewards').doc(themeId).get(),
        db.collection('userRewards').doc(UserReward.docId(userId, themeId)).get(),
      ]);
      final rewardDoc = results[0];
      final claimDoc = results[1];
      if (!rewardDoc.exists || !claimDoc.exists) {
        await applyTheme(null);
        return;
      }
      final reward = CampusReward.fromFirestore(rewardDoc.id, rewardDoc.data()!);
      await applyTheme(reward.rewardType == 'app_theme' ? reward : null);
    } catch (_) {
      // Offline or similar: keep whatever is showing now.
    }
  }

  void _setPalette(ThemePalette palette) {
    final current = AppColors.palette;
    final changed = current.primary != palette.primary ||
        current.headerStart != palette.headerStart ||
        current.headerEnd != palette.headerEnd;
    AppColors.setPalette(palette);
    notifyListeners();
    if (!changed) return;

    // Screens read the brand colours directly, so redraw every screen
    // (including ones further back in the navigation stack).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      void rebuild(Element element) {
        element.markNeedsBuild();
        element.visitChildren(rebuild);
      }

      WidgetsBinding.instance.rootElement?.visitChildren(rebuild);
    });
  }
}
