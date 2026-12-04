import 'package:shared_preferences/shared_preferences.dart';

import 'directions_service.dart';

/// Remembers, on this device, the travel mode the player last navigated
/// with (preselected in the route preview next time) and whether they've
/// seen the "don't use your phone while driving" note.
class TravelModePrefs {
  const TravelModePrefs({required this.lastMode, required this.carNoteSeen});

  final TravelMode lastMode;
  final bool carNoteSeen;

  static const _modeKey = 'nav_travel_mode';
  static const _carNoteKey = 'nav_car_note_seen';

  static Future<TravelModePrefs> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final name = prefs.getString(_modeKey);
      return TravelModePrefs(
        lastMode: TravelMode.values.firstWhere((m) => m.name == name, orElse: () => TravelMode.walking),
        carNoteSeen: prefs.getBool(_carNoteKey) ?? false,
      );
    } catch (_) {
      return const TravelModePrefs(lastMode: TravelMode.walking, carNoteSeen: false);
    }
  }

  /// Called when navigation starts with [mode].
  static Future<void> saveStarted(TravelMode mode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_modeKey, mode.name);
      if (mode == TravelMode.driving) await prefs.setBool(_carNoteKey, true);
    } catch (_) {}
  }
}
