import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/campus_location.dart';
import '../models/location_photo.dart';

/// Reads landmark data from Firestore's `locations` collection.
/// Quests now live in their own collection -- see QuestsService.
///
/// Read-only by design: content management (adding/editing/removing
/// locations) is owned entirely by the admin web portal, not this app.
class LocationsService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _collection => _db.collection('locations');

  /// Only published locations: drafts and deactivated locations from the
  /// admin portal never reach players.
  Future<List<CampusLocation>> fetchAllLocations() async {
    final snapshot = await _collection.get();
    return snapshot.docs
        .map((doc) => CampusLocation.fromFirestore(doc.id, doc.data()))
        .where((location) => location.isVisibleToPlayers)
        .toList();
  }

  // Full-size photos are only downloaded when a card is opened, and kept for
  // the rest of the session so reopening the same card is instant.
  final Map<String, Uint8List?> _imageCache = {};

  /// The full-size cover photo from locationImages/{id}, or null.
  Future<Uint8List?> fetchCoverImage(String locationId) async {
    if (_imageCache.containsKey(locationId)) return _imageCache[locationId];
    final doc = await _db.collection('locationImages').doc(locationId).get();
    final bytes = decodeBase64Image(doc.data()?['image'] as String?);
    _imageCache[locationId] = bytes;
    return bytes;
  }

  // ---------------------------------------------------------------------
  // Photo gallery (extra photos after the cover)
  // ---------------------------------------------------------------------

  final Map<String, List<LocationPhoto>> _galleryCache = {};
  final Map<String, Uint8List?> _galleryImageCache = {};

  /// The gallery's small photos (thumbnail + caption), in the admin's order.
  /// Sorted here rather than in the query, so no Firestore index is needed.
  Future<List<LocationPhoto>> fetchGalleryPhotos(String locationId) async {
    final cached = _galleryCache[locationId];
    if (cached != null) return cached;
    final snapshot =
        await _db.collection('locationPhotos').where('locationId', isEqualTo: locationId).get();
    final photos = snapshot.docs.map((doc) => LocationPhoto.fromFirestore(doc.id, doc.data())).toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    _galleryCache[locationId] = photos;
    return photos;
  }

  /// A gallery photo at full size, only fetched when it's opened in the viewer.
  Future<Uint8List?> fetchGalleryImage(String photoId) async {
    if (_galleryImageCache.containsKey(photoId)) return _galleryImageCache[photoId];
    final doc = await _db.collection('locationPhotoImages').doc(photoId).get();
    final bytes = decodeBase64Image(doc.data()?['image'] as String?);
    _galleryImageCache[photoId] = bytes;
    return bytes;
  }
}
