import 'package:geolocator/geolocator.dart' as geo;

import '../models/campus_location.dart';
import '../models/campus_quest.dart';
import '../services/directions_service.dart';

// The campus map's rules for which pins appear and what they carry, shared
// by the Mapbox map (Android/iOS) and the web map so both always agree.

/// The quests that get a place on the map, from the player's quest list.
List<CampusQuest> questsForMap(List<CampusQuest> quests, {required bool isStudent}) {
  return quests
      // External users never see student-only quests -- not even as a
      // marker on the map. Same rule as the Quests tab and dashboard,
      // enforced independently here since the map fetches its own list.
      .where((q) => !q.isStudentOnly || isStudent)
      // Quests playable from anywhere have no place on the map.
      .where((q) => q.hasMapPosition)
      .toList();
}

/// Quests that take place at a landmark: same rule as the admin portal's
/// Location Management -- the quest's locationName matches, or the quest
/// sits within 100 m (the app's GPS check-in radius). Uses the quests
/// already on the map, so student-only quests stay hidden from visitors.
List<CampusQuest> questsAtLocation(CampusLocation location, List<CampusQuest> mapQuests) {
  final name = location.name.trim().toLowerCase();
  final seen = <String>{};
  return mapQuests.where((quest) {
    if (!seen.add(quest.id)) return false;
    // Linked in Quest Management: the quest's place or one of its checkpoints.
    if (quest.locationId == location.id) return true;
    if (quest.checkpoints.any((c) => c.locationId == location.id)) return true;
    if (name.isNotEmpty && quest.locationName.trim().toLowerCase() == name) return true;
    if (quest.latitude == 0 && quest.longitude == 0) return false;
    final metres = geo.Geolocator.distanceBetween(
      location.latitude,
      location.longitude,
      quest.latitude,
      quest.longitude,
    );
    return metres <= 100;
  }).toList();
}

/// "Near UMS Library" for the chip in the corner (within 150 m), otherwise
/// "Exploring UMS".
String nearPlaceLabel(double latitude, double longitude, Iterable<CampusLocation> locations) {
  final here = RoutePoint(latitude, longitude);
  CampusLocation? nearest;
  var best = double.infinity;
  for (final location in locations) {
    final d = DirectionsService.distanceBetween(here, RoutePoint(location.latitude, location.longitude));
    if (d < best) {
      best = d;
      nearest = location;
    }
  }
  return nearest != null && best <= 150 ? 'Near ${nearest.name}' : 'Exploring UMS';
}
