import 'package:flutter/material.dart';

import 'campus_map_page_io.dart' if (dart.library.js_interop) 'campus_map_page_web.dart';

/// Opens the campus map: the Mapbox map (CampusMapScreen) on Android/iOS,
/// or CampusMapWebScreen on the web. Every screen opens the map through
/// this, so the web build never compiles the Mapbox mobile SDK.
///
/// [focusLocationId] centres the map on that location and opens its card.
Future<void> openCampusMap(BuildContext context, {String? focusLocationId}) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => campusMapPage(focusLocationId: focusLocationId)),
  );
}
