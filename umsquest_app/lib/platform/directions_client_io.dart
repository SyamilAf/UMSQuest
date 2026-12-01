import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import '../config/mapbox_config.dart';

/// Android/iOS: the same dart:io client the app always used, with the same
/// 8-second connection timeout.
http.Client createDirectionsClient() => IOClient(HttpClient()..connectionTimeout = const Duration(seconds: 8));

/// Android/iOS: the app's own Mapbox token, as before.
String get directionsAccessToken => MapboxConfig.accessToken;
