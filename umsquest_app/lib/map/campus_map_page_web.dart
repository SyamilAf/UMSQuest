import 'package:flutter/widgets.dart';

import '../screens/campus_map_web_screen.dart';
import '../services/tour_preview.dart';

/// Web: the flutter_map campus map.
Widget campusMapPage({String? focusLocationId, TourSetup? tour}) => CampusMapWebScreen(focusLocationId: focusLocationId, tour: tour);
