import 'dart:typed_data';

import 'campus_location.dart';
import 'localized_text.dart';

/// One extra photo in a location's gallery (shown after the cover photo).
/// Added, ordered and captioned in the admin portal's Location Management.
///
/// Stored in two parts so the card stays fast:
///   locationPhotos/{id}       small thumbnail + caption + order (this class)
///   locationPhotoImages/{id}  the full-size image, fetched only in the viewer
///                             (see LocationsService.fetchGalleryImage).
class LocationPhoto {
  final String id;
  final String locationId;

  /// The English caption and its Bahasa Melayu (translations.ms.caption).
  final String captionEn;
  final String? captionMs;

  /// The caption in the app's language.
  String get caption => AppLanguage.pick(captionEn, captionMs);

  final int order;

  /// Decoded once here rather than on every rebuild.
  final Uint8List? thumbBytes;

  const LocationPhoto({
    required this.id,
    required this.locationId,
    required String caption,
    required this.order,
    this.thumbBytes,
    this.captionMs,
  }) : captionEn = caption;

  factory LocationPhoto.fromFirestore(String id, Map<String, dynamic> data) {
    return LocationPhoto(
      id: id,
      locationId: data['locationId'] as String? ?? '',
      caption: data['caption'] as String? ?? '',
      captionMs: msText(msOf(data), 'caption'),
      order: (data['order'] as num?)?.toInt() ?? 0,
      thumbBytes: decodeBase64Image(data['thumb'] as String?),
    );
  }
}
