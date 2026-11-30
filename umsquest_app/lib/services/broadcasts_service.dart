import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/broadcast_read_record.dart';
import '../models/campus_broadcast.dart';
import '../models/campus_location.dart' show decodeBase64Image;

/// Broadcast DEFINITIONS (`broadcastNotifications`) are admin-owned and
/// read-only from this app, same pattern as CampusQuest/CampusBadge/
/// CampusReward. Which broadcasts a specific user has read
/// (`userBroadcastReads`) is written by the app, strictly for that user's
/// own record.
class BroadcastsService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _broadcastsCollection => _db.collection('broadcastNotifications');
  CollectionReference<Map<String, dynamic>> get _readsCollection => _db.collection('userBroadcastReads');

  /// Announcements this player should see now: published, inside their
  /// start/end dates and meant for their account type.
  Future<List<CampusBroadcast>> fetchVisibleBroadcasts({required bool isStudent}) async {
    final snapshot = await _broadcastsCollection.get();
    final now = DateTime.now();
    return snapshot.docs
        .map((doc) => CampusBroadcast.fromFirestore(doc.id, doc.data()))
        .where((broadcast) => broadcast.isVisibleTo(isStudent: isStudent, now: now))
        .toList();
  }

  static final Map<String, Future<Uint8List?>> _imageCache = {};

  /// The full banner image (broadcastImages/{id}), loaded once per session.
  Future<Uint8List?> fetchImage(String broadcastId) {
    return _imageCache.putIfAbsent(broadcastId, () async {
      try {
        final doc = await _db.collection('broadcastImages').doc(broadcastId).get();
        return decodeBase64Image(doc.data()?['image'] as String?);
      } catch (_) {
        _imageCache.remove(broadcastId);
        return null;
      }
    });
  }

  /// IDs of broadcasts this specific user has already read.
  Future<Set<String>> fetchReadBroadcastIds(String userId) async {
    final snapshot = await _readsCollection.where('userId', isEqualTo: userId).get();
    return snapshot.docs.map((doc) => doc.data()['broadcastId'] as String? ?? '').toSet();
  }

  Future<void> markBroadcastRead(String userId, String broadcastId) async {
    final record = BroadcastReadRecord(userId: userId, broadcastId: broadcastId);
    await _readsCollection.doc(BroadcastReadRecord.docId(userId, broadcastId)).set(record.toFirestoreMap(), SetOptions(merge: true));
  }

  Future<void> markAllBroadcastsRead(String userId, List<String> broadcastIds) async {
    final batch = _db.batch();
    for (final broadcastId in broadcastIds) {
      final record = BroadcastReadRecord(userId: userId, broadcastId: broadcastId);
      batch.set(_readsCollection.doc(BroadcastReadRecord.docId(userId, broadcastId)), record.toFirestoreMap(), SetOptions(merge: true));
    }
    await batch.commit();
  }
}
