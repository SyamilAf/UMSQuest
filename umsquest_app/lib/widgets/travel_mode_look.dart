import 'package:flutter/material.dart';

import '../services/directions_service.dart';

/// How each travel mode looks and moves on the map: names, icons, and the
/// 2.5D navigation camera and trail. Walking keeps the original values.
extension TravelModeLook on TravelMode {
  String get label => switch (this) {
        TravelMode.walking => 'Walk',
        TravelMode.cycling => 'Bike',
        TravelMode.driving => 'Car',
      };

  IconData get icon => switch (this) {
        TravelMode.walking => Icons.directions_walk_rounded,
        TravelMode.cycling => Icons.directions_bike_rounded,
        TravelMode.driving => Icons.directions_car_rounded,
      };

  /// "walking route", "bike route", "car route".
  String get routeNoun => switch (this) {
        TravelMode.walking => 'walking route',
        TravelMode.cycling => 'bike route',
        TravelMode.driving => 'car route',
      };

  /// The web map's reminder when navigation starts.
  String get keepScreenOpenText => switch (this) {
        TravelMode.walking => 'Keep this screen open while walking',
        TravelMode.cycling => 'Keep this screen open while cycling',
        TravelMode.driving => 'Keep this screen open. Let a passenger navigate',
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
