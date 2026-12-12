import 'package:flutter/material.dart';

import '../services/tour_preview.dart';
import 'campus_map_page_io.dart' if (dart.library.js_interop) 'campus_map_page_web.dart';

/// Opens the campus map: the Mapbox map (CampusMapScreen) on Android/iOS,
/// or CampusMapWebScreen on the web. Every screen opens the map through
/// this, so the web build never compiles the Mapbox mobile SDK.
///
/// [focusLocationId] centres the map on that location and opens its card.
/// [tour] opens it with that tour's preview (Campus Tours).
Future<void> openCampusMap(BuildContext context, {String? focusLocationId, TourSetup? tour}) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => campusMapPage(focusLocationId: focusLocationId, tour: tour)),
  );
}
