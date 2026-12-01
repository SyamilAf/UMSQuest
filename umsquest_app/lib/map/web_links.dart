import 'package:web/web.dart' as web;

// Web only (imported only by CampusMapWebScreen): opens links in a new
// browser tab. Used instead of url_launcher, which would add native
// Android code to the app.

/// Google Maps walking directions to a place. Call it straight from a tap,
/// so the browser doesn't treat the new tab as an unwanted popup.
void openWalkingDirections(double latitude, double longitude) {
  openInNewTab('https://www.google.com/maps/dir/?api=1&destination=$latitude,$longitude&travelmode=walking');
}

void openInNewTab(String url) {
  web.window.open(url, '_blank');
}
