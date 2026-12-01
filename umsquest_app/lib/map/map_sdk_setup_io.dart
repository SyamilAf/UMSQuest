import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../config/mapbox_config.dart';

/// Android/iOS: give the Mapbox SDK its public access token at startup.
void setUpMapSdk() {
  MapboxOptions.setAccessToken(MapboxConfig.accessToken);
}
