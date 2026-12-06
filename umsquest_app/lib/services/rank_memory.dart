import 'package:shared_preferences/shared_preferences.dart';

/// The rank this device saw last time, per leaderboard tab and period, so
/// the leaderboard can say honestly how a player moved "since your last
/// visit" (DESIGN.md, "Leaderboard"). Kept on the device only; nothing is
/// sent anywhere. Nothing is shown on the first visit.
class RankMemory {
  static const _prefix = 'leaderboard.lastRank.';

  /// Saves [rank] under [key] and returns the rank saved before (null on
  /// the first visit).
  static Future<int?> swap(String key, int rank) async {
    final prefs = await SharedPreferences.getInstance();
    final previous = prefs.getInt('$_prefix$key');
    await prefs.setInt('$_prefix$key', rank);
    return previous;
  }

  /// Saves [rank] under [key].
  static Future<void> save(String key, int rank) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('$_prefix$key', rank);
  }
}
