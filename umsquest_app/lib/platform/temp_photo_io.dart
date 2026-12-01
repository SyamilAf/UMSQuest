import 'dart:io';

import 'package:image_picker/image_picker.dart';

/// Android/iOS: deletes the camera's temporary file once it's no longer
/// needed (the same cleanup the photo challenge always did).
Future<void> deleteTemporaryPhoto(XFile photo) async {
  try {
    final tempFile = File(photo.path);
    if (await tempFile.exists()) {
      await tempFile.delete();
    }
  } catch (_) {
    // Not critical if cleanup fails -- device temp storage clears
    // out on its own regardless.
  }
}
