import 'package:shared_preferences/shared_preferences.dart';

/// Remembers which places a player has reached through navigation, on this
/// phone, so the "Location Discovered!" celebration only plays the first
/// time. (Kept on the device for now; nothing else in the app depends on it.)
class DiscoveryService {
  static String _key(String? userId) => 'discovered_locations_${userId ?? 'guest'}';

  /// Records [placeId] as discovered. Returns true if this is the first time.
  Future<bool> markDiscovered(String? userId, String placeId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final found = prefs.getStringList(_key(userId)) ?? <String>[];
      if (found.contains(placeId)) return false;
      await prefs.setStringList(_key(userId), [...found, placeId]);
      return true;
    } catch (_) {
      return false;
    }
  }
}
