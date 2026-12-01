import 'package:http/http.dart' as http;

/// Web: the browser's fetch-based client. Browsers don't expose a separate
/// connection timeout; the request's overall timeout still applies.
http.Client createDirectionsClient() => http.Client();
