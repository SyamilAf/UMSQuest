import 'package:flutter/widgets.dart';

import '../screens/campus_map_screen.dart';

/// Android/iOS: the Mapbox campus map, unchanged.
Widget campusMapPage({String? focusLocationId}) => CampusMapScreen(focusLocationId: focusLocationId);
