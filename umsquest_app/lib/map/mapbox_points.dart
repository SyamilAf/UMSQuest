import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../models/campus_location.dart';
import '../models/campus_quest.dart';

// Mobile-only: these used to be getters on the models themselves. They live
// here so the models (shared with the web build) don't import Mapbox.
//
// Mapbox coordinates are (longitude, latitude), the opposite order from how
// most people write "latitude, longitude" -- these getters keep that
// ordering mistake from being repeated all over the codebase.

extension CampusLocationMapboxPoint on CampusLocation {
  Point get point => Point(coordinates: Position(longitude, latitude));
}

extension CampusQuestMapboxPoint on CampusQuest {
  Point get point => Point(coordinates: Position(longitude, latitude));
}
