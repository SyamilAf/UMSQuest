import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

/// Android/iOS: the same dart:io client the app always used, with the same
/// 8-second connection timeout.
http.Client createDirectionsClient() => IOClient(HttpClient()..connectionTimeout = const Duration(seconds: 8));
