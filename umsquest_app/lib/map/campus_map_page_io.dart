import 'package:flutter/widgets.dart';

import '../screens/campus_map_screen.dart';
import '../services/tour_preview.dart';

/// Android/iOS: the Mapbox campus map, unchanged.
Widget campusMapPage({String? focusLocationId, TourSetup? tour}) => CampusMapScreen(focusLocationId: focusLocationId, tour: tour);
