import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;
import '../models/localized_text.dart';

/// Web: hands the certificate PNG to the browser. Returns the message to
/// show, or null when there's nothing to say (the visitor closed the share
/// sheet).
///
/// Must be called straight from the button tap, before any `await`, so
/// the browser still treats it as the visitor's own action.
Future<String?> saveCertificateInBrowser(Uint8List png, String fileName) async {
  final parts = <JSAny>[png.toJS].toJS;

  // iPhone/iPad: the share sheet has "Save Image", which puts it straight
  // into Photos. Downloads on iOS go to the Files app instead.
  if (_isAppleMobile()) {
    final file = web.File(parts, fileName, web.FilePropertyBag(type: 'image/png'));
    final data = web.ShareData(files: <web.File>[file].toJS);
    if (web.window.navigator.canShare(data)) {
      try {
        await web.window.navigator.share(data).toDart;
        return null;
      } catch (error) {
        // Closing the share sheet isn't an error worth reporting.
        if (error.toString().contains('AbortError')) return null;
        // Otherwise fall through to a normal download.
      }
    }
  }

  final url = web.URL.createObjectURL(web.Blob(parts, web.BlobPropertyBag(type: 'image/png')));
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = fileName
    ..style.display = 'none';
  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  // Give the browser time to start the download before releasing it.
  Timer(const Duration(seconds: 30), () => web.URL.revokeObjectURL(url));

  return _isAppleMobile()
      ? tr('Certificate downloaded. You can find it in the Files app, in Downloads.', 'Sijil dimuat turun. Anda boleh menemuinya dalam aplikasi Fail, di folder Muat Turun.')
      : tr('Certificate downloaded.', 'Sijil dimuat turun.');
}

bool _isAppleMobile() {
  final navigator = web.window.navigator;
  final agent = navigator.userAgent;
  // iPadOS reports itself as a Mac, but Macs have no touch screen.
  return RegExp('iPhone|iPad|iPod').hasMatch(agent) || (agent.contains('Macintosh') && navigator.maxTouchPoints > 1);
}
