/// Android/iOS: links can't be opened from the app without url_launcher,
/// a plugin with native Android code (it would force a full Shorebird
/// release instead of a patch), so the caller copies the link instead.
/// Returns whether the link was opened.
bool openExternalLink(String url) => false;
