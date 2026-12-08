import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/campus_location.dart';
import '../models/campus_quest.dart';
import '../services/quest_progress_service.dart';
import '../services/quests_service.dart';
import 'map_pin_rules.dart';
import '../utils/friendly_error.dart';
import '../models/localized_text.dart';

// Web maps only (CampusMapWebScreen and its flat fallback): the campus
// places and quests, kept up to date while the map is open.
//
// Why not a one-off read like the phone app: in the browser, Firestore's
// get() on a collection doesn't fail while it can't reach the server (for
// example right after an iPhone home-screen app comes back from the
// background). It "succeeds" with whatever is in its memory cache, which is
// usually nothing. A one-off read then left the map with no pins and no
// error until it was opened again. Listening instead means the real data
// arrives as soon as the connection is back, and an empty answer that came
// only from the cache is treated as "still loading", not "no places".

/// What the map shows: published places, and the quests that have a spot
/// on the map (with this player's progress).
class WebMapContent {
  const WebMapContent({required this.locations, required this.mapQuests});

  final List<CampusLocation> locations;
  final List<CampusQuest> mapQuests;
}

class WebMapData {
  WebMapData({
    required this.userId,
    required this.isStudent,
    required this.onContent,
    required this.onError,
  });

  final String? userId;

  /// Read each time the quests are filtered, so a profile that loads late
  /// still hides or shows student-only quests correctly.
  final bool Function() isStudent;
  final void Function(WebMapContent content) onContent;
  final void Function(String message) onError;

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final QuestProgressService _progressService = QuestProgressService();

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _locationsSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _questsSub;

  List<CampusLocation>? _locations;
  List<CampusQuest>? _quests; // published, with progress applied
  List<CampusQuest>? _rawQuests;
  bool _questsFromServer = false;
  int _progressRun = 0;
  bool _disposed = false;

  void start() {
    _locationsSub = _db.collection('locations').snapshots(includeMetadataChanges: true).listen(
      (snapshot) {
        // Nothing but an empty cache: keep waiting for the server.
        if (snapshot.metadata.isFromCache && snapshot.docs.isEmpty) return;
        _locations = snapshot.docs
            .map((doc) => CampusLocation.fromFirestore(doc.id, doc.data()))
            // Same rule as LocationsService.fetchAllLocations.
            .where((location) => location.isVisibleToPlayers)
            .toList();
        _emit();
      },
      onError: (Object error) => onError(tr('Could not load campus locations. ${friendlyError(error)}', 'Lokasi kampus tidak dapat dimuatkan. ${friendlyError(error)}')),
    );

    _questsSub = _db.collection('quests').snapshots(includeMetadataChanges: true).listen(
      (snapshot) {
        if (snapshot.metadata.isFromCache && snapshot.docs.isEmpty) return;
        final now = DateTime.now();
        final quests = snapshot.docs
            .map((doc) => CampusQuest.fromFirestore(doc.id, doc.data()))
            // Same rule as QuestsService.fetchAllQuests.
            .where((quest) =>
                quest.isPublished && !quest.hasEnded(now) && QuestsService.supportedModes.contains(quest.mode))
            .toList();
        final cameFromServer = !snapshot.metadata.isFromCache;
        // Progress is read again when the quests change, or when the server
        // has just confirmed them (then the progress read reaches it too).
        final changed = snapshot.docChanges.isNotEmpty || _rawQuests == null;
        final justOnline = cameFromServer && !_questsFromServer;
        _rawQuests = quests;
        _questsFromServer = cameFromServer;
        if (changed || justOnline) _applyProgress();
      },
      onError: (Object error) => onError(tr('Could not load campus quests. ${friendlyError(error)}', 'Misi kampus tidak dapat dimuatkan. ${friendlyError(error)}')),
    );
  }

  Future<void> _applyProgress() async {
    final raw = _rawQuests;
    if (raw == null) return;
    final run = ++_progressRun;
    try {
      final withProgress = await _progressService.questsForPlayer(userId, raw);
      if (_disposed || run != _progressRun) return;
      _quests = withProgress;
    } catch (error) {
      if (_disposed || run != _progressRun) return;
      // Still show the quests' places, just without this player's progress.
      _quests = raw;
      onError(tr('Could not load your quest progress. ${friendlyError(error)}', 'Kemajuan misi anda tidak dapat dimuatkan. ${friendlyError(error)}'));
    }
    _emit();
  }

  /// Filters again (e.g. the player's profile has just loaded).
  void refresh() => _emit();

  void _emit() {
    final locations = _locations;
    final quests = _quests;
    // Wait for both, so pins don't appear and then change colour.
    if (_disposed || locations == null || quests == null) return;
    onContent(WebMapContent(
      locations: locations,
      // Student-only quests hidden from visitors, and quests with no place
      // left off: the same rules as the phone map.
      mapQuests: questsForMap(quests, isStudent: isStudent()),
    ));
  }

  void dispose() {
    _disposed = true;
    _locationsSub?.cancel();
    _questsSub?.cancel();
  }
}
