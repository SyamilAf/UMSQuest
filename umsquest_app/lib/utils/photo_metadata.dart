import 'dart:typed_data';

import 'package:image/image.dart' as img;
import '../models/localized_text.dart';

/// Removes hidden metadata from a photo before it is saved, above all the
/// GPS position a phone camera writes into it.
///
/// Why: on Android the photo picker copies the original EXIF tags (GPS
/// included) into the resized photo, and profile photos and banners are
/// readable by every signed-in player. The Privacy Policy says the app
/// never stores a player's location, and this keeps that true.
///
/// - JPEG: the picture data is copied untouched (no quality loss). Only
///   the metadata segments go: EXIF and XMP (APP1), IPTC (APP13), other
///   vendor segments and comments, and anything after the end of the
///   picture (extra images some cameras attach, each with its own EXIF).
///   Kept: JFIF (APP0), the colour profile (APP2 ICC_PROFILE) and Adobe
///   (APP14). The EXIF orientation is written back on its own, so a
///   sideways camera photo still shows upright.
/// - PNG: the metadata chunks (eXIf, tEXt, zTXt, iTXt, tIME) go; the
///   picture chunks are copied untouched.
/// - Anything else: decoded and saved again as a JPEG without metadata.
///
/// Throws a [StateError] with a message for the player when the photo
/// can't be read.
Uint8List stripPhotoMetadata(Uint8List bytes) {
  if (_isJpeg(bytes)) {
    final stripped = _stripJpeg(bytes);
    if (stripped != null) return stripped;
  } else if (_isPng(bytes)) {
    final stripped = _stripPng(bytes);
    if (stripped != null) return stripped;
  }
  return _reencode(bytes);
}

bool _isJpeg(Uint8List b) => b.length > 4 && b[0] == 0xFF && b[1] == 0xD8;

bool _isPng(Uint8List b) =>
    b.length > 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47 && b[4] == 0x0D && b[5] == 0x0A;

Uint8List _reencode(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw StateError(tr('This photo couldn\'t be read. Please choose a JPEG or PNG photo.', 'Foto ini tidak dapat dibaca. Sila pilih foto JPEG atau PNG.'));
  final upright = img.bakeOrientation(decoded)..exif = img.ExifData();
  return img.encodeJpg(upright, quality: 90);
}

// ---------------------------------------------------------------------------
// JPEG
// ---------------------------------------------------------------------------

/// Null when the file isn't laid out as expected (then it is re-encoded).
Uint8List? _stripJpeg(Uint8List b) {
  final orientation = img.decodeJpgExif(b)?.imageIfd.orientation ?? 1;
  final out = BytesBuilder(copy: false)..add(const [0xFF, 0xD8]);
  var orientationWritten = orientation < 2 || orientation > 8;

  void writeOrientation() {
    if (orientationWritten) return;
    out.add(_orientationSegment(orientation));
    orientationWritten = true;
  }

  var i = 2;
  while (i + 1 < b.length) {
    if (b[i] != 0xFF) return null;
    final marker = b[i + 1];
    if (marker == 0xFF) {
      i++; // Fill byte.
      continue;
    }
    // Standalone markers (no length).
    if (marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7)) {
      out.add(b.sublist(i, i + 2));
      i += 2;
      continue;
    }
    if (marker == 0xD9) break; // End of image before any picture data.
    if (marker == 0xDA) {
      // Start of scan: the picture data runs to the end-of-image marker
      // (inside it, 0xFF is always followed by 0x00 or a restart marker,
      // and progressive files' later DHT/SOS markers are copied as is).
      writeOrientation();
      final end = _findEoi(b, i + 2);
      if (end == null) return null;
      out.add(b.sublist(i, end));
      return out.takeBytes();
    }
    if (i + 3 >= b.length) return null;
    final segmentEnd = i + 2 + ((b[i + 2] << 8) | b[i + 3]);
    if (segmentEnd > b.length) return null;

    if (_keepJpegSegment(b, marker, i + 4, segmentEnd)) {
      // The orientation goes after JFIF (APP0), which must come first.
      if (marker != 0xE0) writeOrientation();
      out.add(b.sublist(i, segmentEnd));
    }
    i = segmentEnd;
  }
  return null;
}

bool _keepJpegSegment(Uint8List b, int marker, int dataStart, int dataEnd) {
  if (marker == 0xFE) return false; // Comment.
  if (marker < 0xE0 || marker > 0xEF) return true; // Tables, frame headers...
  if (marker == 0xE0 || marker == 0xEE) return true; // JFIF, Adobe.
  if (marker == 0xE2) return _startsWith(b, dataStart, dataEnd, 'ICC_PROFILE\u0000');
  return false; // APP1 EXIF/XMP, APP13 IPTC, other vendor data.
}

bool _startsWith(Uint8List b, int start, int end, String ascii) {
  if (end - start < ascii.length) return false;
  for (var k = 0; k < ascii.length; k++) {
    if (b[start + k] != ascii.codeUnitAt(k)) return false;
  }
  return true;
}

/// The index just after the end-of-image marker, or null if it's missing.
int? _findEoi(Uint8List b, int from) {
  for (var k = from; k + 1 < b.length; k++) {
    if (b[k] == 0xFF && b[k + 1] == 0xD9) return k + 2;
  }
  return null;
}

/// An APP1 EXIF segment holding only the orientation tag.
Uint8List _orientationSegment(int orientation) {
  return Uint8List.fromList([
    0xFF, 0xE1, 0x00, 0x22, // APP1, length 34
    0x45, 0x78, 0x69, 0x66, 0x00, 0x00, // "Exif\0\0"
    0x4D, 0x4D, 0x00, 0x2A, 0x00, 0x00, 0x00, 0x08, // TIFF, big-endian, IFD0 at 8
    0x00, 0x01, // one entry
    0x01, 0x12, 0x00, 0x03, 0x00, 0x00, 0x00, 0x01, // Orientation, SHORT, 1 value
    0x00, orientation, 0x00, 0x00, // the value
    0x00, 0x00, 0x00, 0x00, // no next IFD
  ]);
}

// ---------------------------------------------------------------------------
// PNG
// ---------------------------------------------------------------------------

const _pngMetadataChunks = {'eXIf', 'tEXt', 'zTXt', 'iTXt', 'tIME'};

Uint8List? _stripPng(Uint8List b) {
  final out = BytesBuilder(copy: false)..add(b.sublist(0, 8));
  var i = 8;
  while (i + 8 <= b.length) {
    final length = (b[i] << 24) | (b[i + 1] << 16) | (b[i + 2] << 8) | b[i + 3];
    final type = String.fromCharCodes(b.sublist(i + 4, i + 8));
    final chunkEnd = i + 12 + length; // length, type, data, CRC
    if (length < 0 || chunkEnd > b.length) return null;
    if (!_pngMetadataChunks.contains(type)) out.add(b.sublist(i, chunkEnd));
    i = chunkEnd;
    if (type == 'IEND') return out.takeBytes();
  }
  return null;
}
