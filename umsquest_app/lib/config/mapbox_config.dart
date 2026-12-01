/// Mapbox configuration for UMSQuest.
///
/// This is the PUBLIC Mapbox access token (starts with "pk."). Public tokens
/// are designed to ship inside a compiled client app -- that is different
/// from the SECRET "downloads" token (starts with "sk.") that is only used
/// during the build to fetch the native Mapbox SDK. The secret token must
/// NEVER go in Dart source; it belongs in:
///   - Android: gradle.properties (as MAPBOX_DOWNLOADS_TOKEN)
///   - iOS: ~/.netrc
///
/// TODO (later hardening, not required for Stage 1): move this public token
/// out of source too, e.g. via --dart-define=ACCESS_TOKEN=... at build/run
/// time, so it isn't hard-coded in version control. Fine to leave as-is
/// while we're getting the map working.
class MapboxConfig {
  MapboxConfig._();

  static const String accessToken =
      'pk.eyJ1Ijoic2FtZWwwNCIsImEiOiJjbXQ1ZXc0MTMxa2tjMzRwdG96ZHVxN3d0In0.yKe74vd--6-rmuxBVjsagQ';
  /// Web build only: a SEPARATE public token for the browser map, with URL
  /// restrictions in the Mapbox account so it only works on the hosting
  /// domain (anyone can read a token out of a web page). It's passed at
  /// build time, never written in source:
  ///   flutter build web --dart-define=MAPBOX_WEB_TOKEN=pk....
  /// (tool/build_web_hosting.ps1 reads it from .env.web; see
  /// DEPLOY_WEB.md). Without it
  /// -- e.g. `flutter run -d chrome` -- the web map falls back to
  /// [accessToken]. The Android/iOS app never uses this.
  static const String webAccessToken = String.fromEnvironment('MAPBOX_WEB_TOKEN', defaultValue: accessToken);

  static const String campusStyleUri = 'mapbox://styles/samel04/cmtpz9kxw003i01sda2uj2l7k';
  static const String campusStyleUriDark = 'mapbox://styles/samel04/cmu1edzcb002f01sfhn98cit7';
}
