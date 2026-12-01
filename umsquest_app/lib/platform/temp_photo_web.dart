import 'package:image_picker/image_picker.dart';
import 'package:web/web.dart' as web;

/// Web: a picked photo lives in browser memory behind a blob: URL rather
/// than in a file, so "deleting" it means releasing that URL.
Future<void> deleteTemporaryPhoto(XFile photo) async {
  try {
    if (photo.path.startsWith('blob:')) web.URL.revokeObjectURL(photo.path);
  } catch (_) {
    // Not critical -- the browser frees it when the page is closed.
  }
}
