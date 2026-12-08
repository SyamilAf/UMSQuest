import 'package:web/web.dart' as web;

/// Web: opens the link in a new browser tab. Call it straight from a tap,
/// so the browser doesn't block the new tab as a popup. Returns whether
/// the link was opened.
bool openExternalLink(String url) {
  web.window.open(url, '_blank', 'noopener');
  return true;
}
