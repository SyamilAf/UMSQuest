import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/campus_location.dart' show decodeBase64Image;
import '../models/campus_quest.dart';

/// Reads quest data from Firestore's `quests` collection.
///
/// Read-only in normal app use: content management (adding/editing/
/// removing quests) is owned entirely by the admin web portal (Quest
/// Management).
class QuestsService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _collection => _db.collection('quests');

  /// Quest types this version of the app can play.
  static const supportedModes = {'gps', 'photo', 'explore', 'quiz'};

  /// The quests players can see: published, not past their end date, and
  /// of a type this app supports. A quest that hasn't started yet is still
  /// listed, as 'locked' with its opening date (see applyUserProgress).
  Future<List<CampusQuest>> fetchAllQuests() async {
    final snapshot = await _collection.get();
    final now = DateTime.now();
    return snapshot.docs
        .map((doc) => CampusQuest.fromFirestore(doc.id, doc.data()))
        .where((quest) => quest.isPublished && !quest.hasEnded(now) && supportedModes.contains(quest.mode))
        .toList();
  }

  /// EVERY quest, including deactivated, ended and draft ones. Used for
  /// anything about the past -- points, levels, badges, quest history --
  /// so deactivating a quest never erases what players already earned.
  Future<List<CampusQuest>> fetchAllQuestsIncludingInactive() async {
    final snapshot = await _collection.get();
    return snapshot.docs.map((doc) => CampusQuest.fromFirestore(doc.id, doc.data())).toList();
  }

  // Full-size cover photos are only downloaded for the detail screen, and
  // kept for the session.
  static final Map<String, Uint8List?> _coverCache = {};

  /// The quest's full-size cover photo (questImages/{id}), or null.
  Future<Uint8List?> fetchCoverImage(String questId) async {
    if (_coverCache.containsKey(questId)) return _coverCache[questId];
    final doc = await _db.collection('questImages').doc(questId).get();
    final bytes = decodeBase64Image(doc.data()?['image'] as String?);
    _coverCache[questId] = bytes;
    return bytes;
  }
}
