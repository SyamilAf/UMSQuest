import 'package:http/http.dart' as http;

import '../config/mapbox_config.dart';

/// Web: the browser's fetch-based client. Browsers don't expose a separate
/// connection timeout; the request's overall timeout still applies.
http.Client createDirectionsClient() => http.Client();

/// Web: the website's own token, which Mapbox only accepts from the
/// website's address (the same one the web map's tiles use).
String get directionsAccessToken => MapboxConfig.webAccessToken;
