import 'dart:typed_data';

/// Android/iOS save certificates with the gal plugin (see CertificateScreen);
/// this browser path is never used there.
Future<String?> saveCertificateInBrowser(Uint8List png, String fileName) {
  throw UnsupportedError('Browser certificate saving is only used on the web.');
}
