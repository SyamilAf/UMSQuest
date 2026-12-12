import 'package:geolocator/geolocator.dart' as geo;

import '../models/campus_location.dart';
import '../models/campus_quest.dart';
import '../services/directions_service.dart';
import '../widgets/map_marker_art.dart';
import '../models/localized_text.dart';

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
  final name = location.nameEn.trim().toLowerCase(); // the English: same in any language
  final seen = <String>{};
  return mapQuests.where((quest) {
    if (!seen.add(quest.id)) return false;
    // Linked in Quest Management: the quest's place or one of its checkpoints.
    if (quest.locationId == location.id) return true;
    if (quest.checkpoints.any((c) => c.locationId == location.id)) return true;
    if (name.isNotEmpty && quest.locationNameEn.trim().toLowerCase() == name) return true;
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

/// A place's pin: grey with a construction badge while it's closed for now,
/// otherwise from the state of the quests there.
PinStyle pinStyleForPlace(CampusLocation location, List<CampusQuest> here) =>
    location.isClosedNow ? PinStyle.closed : pinStyleForStates(here.map((q) => q.state));

/// The place a quest happens at (same rule as the pins) when that place is
/// closed for now, or null.
CampusLocation? closedPlaceFor(CampusQuest quest, Iterable<CampusLocation> locations) {
  for (final location in locations) {
    if (location.isClosedNow && questsAtLocation(location, [quest]).isNotEmpty) return location;
  }
  return null;
}

/// Places where bikes can be rented: tagged "Bike Rental" in the admin
/// portal (any capitals and spaces). Never matched by name or position, so
/// more can be added without changing the app.
bool isBikeRental(CampusLocation location) =>
    location.tagsEn.any((tag) => tag.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ') == 'bike rental');

/// The bike rental place nearest to [here], or null when none is tagged.
CampusLocation? nearestBikeRental(Iterable<CampusLocation> locations, RoutePoint here) {
  CampusLocation? nearest;
  var best = double.infinity;
  for (final location in locations.where(isBikeRental)) {
    final d = DirectionsService.distanceBetween(here, RoutePoint(location.latitude, location.longitude));
    if (d < best) {
      best = d;
      nearest = location;
    }
  }
  return nearest;
}

/// The bike rental place to mention for a bike trip from [here] to
/// [destination], and whether to suggest walking there first.
class BikeRentalSuggestion {
  const BikeRentalSuggestion({required this.location, required this.metersFromYou, required this.goThereFirst});

  final CampusLocation location;
  final double metersFromYou;

  /// False when the player is already at the rental place, it's behind
  /// them, or they're closer to the destination than to it: then only the
  /// "Need a bike?" hint shows.
  final bool goThereFirst;

  /// Within this of the rental place counts as already there.
  static const atRentalMeters = 50.0;

  /// The nearest bike rental place, or null when none is tagged or the
  /// destination is itself one. Straight-line distances, like the nearby
  /// checks: good enough to tell "on the way" from "behind you".
  static BikeRentalSuggestion? find(
    Iterable<CampusLocation> locations, {
    required RoutePoint here,
    required RoutePoint destination,
    String? destinationLocationId,
  }) {
    final rental = nearestBikeRental(locations, here);
    if (rental == null || rental.id == destinationLocationId) return null;
    final rentalPoint = RoutePoint(rental.latitude, rental.longitude);
    final toRental = DirectionsService.distanceBetween(here, rentalPoint);
    final toDestination = DirectionsService.distanceBetween(here, destination);
    final rentalToDestination = DirectionsService.distanceBetween(rentalPoint, destination);
    final goThereFirst = toRental > atRentalMeters && // not already there
        toRental < toDestination && // closer to the rental than to the destination
        rentalToDestination < toDestination; // not behind the player
    return BikeRentalSuggestion(location: rental, metersFromYou: toRental, goThereFirst: goThereFirst);
  }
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
  return nearest != null && best <= 150 ? tr('Near ${nearest.name}', 'Berhampiran ${nearest.name}') : tr('Exploring UMS', 'Meneroka UMS');
}
