import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../models/campus_location.dart' show decodeBase64Image;
import 'rewards_service.dart';

/// One photo in a player's Memory Album.
class MemoryPhoto {
  final String id;
  final String userId;
  final String? questId;
  final String? questName;
  final String? locationName;
  final String caption;
  final DateTime takenAt;
  final String thumb;

  const MemoryPhoto({
    required this.id,
    required this.userId,
    required this.takenAt,
    required this.thumb,
    this.questId,
    this.questName,
    this.locationName,
    this.caption = '',
  });

  static final Map<String, Uint8List?> _thumbCache = {};
  Uint8List? get thumbBytes => _thumbCache.putIfAbsent(id, () => decodeBase64Image(thumb));

  factory MemoryPhoto.fromFirestore(String id, Map<String, dynamic> data) {
    return MemoryPhoto(
      id: id,
      userId: data['userId'] as String? ?? '',
      questId: data['questId'] as String?,
      questName: data['questName'] as String?,
      locationName: data['locationName'] as String?,
      caption: data['caption'] as String? ?? '',
      takenAt: (data['takenAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      thumb: data['thumb'] as String? ?? '',
    );
  }
}

/// Largest edge to ask the photo picker for, for a photo that may go into
/// the album. On the web the browser shrinks the photo straight to the
/// album's 1280 px (fast), so the slower resize below has less to do. The
/// saved photo's size limits are the same on every platform.
final double albumPickEdge = kIsWeb ? 1280 : 2000;

class _Prepared {
  final Uint8List full;
  final Uint8List thumb;
  const _Prepared(this.full, this.thumb);
}

// Runs in a background isolate: resizes the photo (upright, max 1280px,
// JPEG) and makes a small thumbnail, so each fits in a Firestore document.
_Prepared? _preparePhoto(Uint8List source) {
  final decoded = img.decodeImage(source);
  if (decoded == null) return null;
  final upright = img.bakeOrientation(decoded);

  img.Image fit(img.Image image, int edge) {
    if (image.width <= edge && image.height <= edge) return image;
    return image.width >= image.height ? img.copyResize(image, width: edge) : img.copyResize(image, height: edge);
  }

  final large = fit(upright, 1280);
  var full = img.encodeJpg(large, quality: 82);
  if (full.length > 650 * 1024) full = img.encodeJpg(large, quality: 65);
  if (full.length > 650 * 1024) full = img.encodeJpg(fit(upright, 960), quality: 65);

  final thumb = img.encodeJpg(fit(upright, 320), quality: 70);
  return _Prepared(Uint8List.fromList(full), Uint8List.fromList(thumb));
}

/// The Memory Album reward: players who claimed it keep photos from their
/// photo challenges (and their own photos), with the quest, place and date.
/// Photos are stored in Firestore like every other image in the app (no
/// paid Storage plan): memoryPhotos/{id} holds the details and a small
/// thumbnail, memoryPhotoImages/{id} the full photo. Only the owner can
/// read them (see the Firestore rules).
class MemoryAlbumService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _photos => _db.collection('memoryPhotos');
  CollectionReference<Map<String, dynamic>> get _images => _db.collection('memoryPhotoImages');

  /// How many photos the player's album holds: the sizes of all the Memory
  /// Album rewards they've claimed added together (0 = no album).
  Future<int> capacityFor(String userId) async {
    final rewardsService = RewardsService();
    final claimed = await rewardsService.getClaimedRewardIds(userId);
    if (claimed.isEmpty) return 0;
    final rewards = await rewardsService.fetchAllRewards();
    var capacity = 0;
    for (final reward in rewards) {
      if (reward.rewardType != 'memory_album' || !claimed.contains(reward.id)) continue;
      capacity += (reward.config['capacity'] as num?)?.toInt() ?? 50;
    }
    return capacity;
  }

  /// Newest first.
  Future<List<MemoryPhoto>> fetchPhotos(String userId) async {
    final snapshot = await _photos.where('userId', isEqualTo: userId).get();
    final photos = snapshot.docs.map((d) => MemoryPhoto.fromFirestore(d.id, d.data())).toList();
    photos.sort((a, b) => b.takenAt.compareTo(a.takenAt));
    return photos;
  }

  static final Map<String, Uint8List?> _imageCache = {};

  Future<Uint8List?> fetchImage(MemoryPhoto photo) async {
    if (_imageCache.containsKey(photo.id)) return _imageCache[photo.id];
    final doc = await _images.doc(photo.id).get();
    final bytes = decodeBase64Image(doc.data()?['image'] as String?);
    _imageCache[photo.id] = bytes;
    return bytes;
  }

  /// Adds a photo, if there's room. Throws a StateError with a message for
  /// the player when the album is full or the photo can't be read.
  Future<MemoryPhoto> addPhoto({
    required String userId,
    required Uint8List source,
    required int capacity,
    String? questId,
    String? questName,
    String? locationName,
    String caption = '',
  }) async {
    final count = (await _photos.where('userId', isEqualTo: userId).count().get()).count ?? 0;
    if (count >= capacity) {
      throw StateError('Your album is full ($capacity photos). Delete a photo to make room.');
    }

    final prepared = await compute(_preparePhoto, source);
    if (prepared == null) throw StateError('This photo couldn\'t be read.');

    final ref = _photos.doc();
    final takenAt = DateTime.now();
    final thumb = base64Encode(prepared.thumb);
    final batch = _db.batch();
    batch.set(ref, {
      'userId': userId,
      if (questId != null) 'questId': questId,
      if (questName != null) 'questName': questName,
      if (locationName != null && locationName.isNotEmpty) 'locationName': locationName,
      'caption': caption.trim(),
      'takenAt': Timestamp.fromDate(takenAt),
      'thumb': thumb,
    });
    batch.set(_images.doc(ref.id), {'userId': userId, 'image': base64Encode(prepared.full)});
    await batch.commit();

    _imageCache[ref.id] = prepared.full;
    return MemoryPhoto(
      id: ref.id,
      userId: userId,
      questId: questId,
      questName: questName,
      locationName: locationName,
      caption: caption.trim(),
      takenAt: takenAt,
      thumb: thumb,
    );
  }

  Future<void> updateCaption(MemoryPhoto photo, String caption) async {
    await _photos.doc(photo.id).update({'caption': caption.trim()});
  }

  Future<void> deletePhoto(MemoryPhoto photo) async {
    final batch = _db.batch();
    batch.delete(_photos.doc(photo.id));
    batch.delete(_images.doc(photo.id));
    await batch.commit();
    _imageCache.remove(photo.id);
  }
}
