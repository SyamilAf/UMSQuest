import 'package:flutter/material.dart';

import '../services/directions_service.dart';
import '../models/localized_text.dart';

/// How each travel mode looks and moves on the map: names, icons, and the
/// 2.5D navigation camera and trail. Walking keeps the original values.
extension TravelModeLook on TravelMode {
  String get label => switch (this) {
        TravelMode.walking => tr('Walk', 'Jalan Kaki'),
        TravelMode.cycling => tr('Bike', 'Basikal'),
        TravelMode.driving => tr('Car', 'Kereta'),
      };

  IconData get icon => switch (this) {
        TravelMode.walking => Icons.directions_walk_rounded,
        TravelMode.cycling => Icons.directions_bike_rounded,
        TravelMode.driving => Icons.directions_car_rounded,
      };

  /// "walking route", "bike route", "car route".
  String get routeNoun => switch (this) {
        TravelMode.walking => tr('walking route', 'laluan pejalan kaki'),
        TravelMode.cycling => tr('bike route', 'laluan basikal'),
        TravelMode.driving => tr('car route', 'laluan kereta'),
      };

  /// The web map's reminder when navigation starts.
  String get keepScreenOpenText => switch (this) {
        TravelMode.walking => tr('Keep this screen open while walking', 'Biarkan skrin ini terbuka semasa berjalan'),
        TravelMode.cycling => tr('Keep this screen open while cycling', 'Biarkan skrin ini terbuka semasa berbasikal'),
        TravelMode.driving => tr('Keep this screen open. Let a passenger navigate', 'Biarkan skrin ini terbuka. Biar penumpang yang menavigasi'),
      };

  /// Added to the follow camera's zoom: a little further out on a bike and
  /// in a car, so more of the road shows.
  double get followZoomOffset => switch (this) {
        TravelMode.walking => 0,
        TravelMode.cycling => -0.5,
        TravelMode.driving => -1.0,
      };

  /// How much further down the screen the player sits (a share of the map's
  /// height) so the camera looks further ahead.
  double get lookAheadShare => switch (this) {
        TravelMode.walking => 0,
        TravelMode.cycling => 0.05,
        TravelMode.driving => 0.1,
      };

  /// How fast the trail's arrows slide, relative to walking.
  double get arrowSpeed => switch (this) {
        TravelMode.walking => 1.0,
        TravelMode.cycling => 1.6,
        TravelMode.driving => 2.2,
      };
}
