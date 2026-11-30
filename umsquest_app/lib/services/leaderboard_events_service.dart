import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/campus_quest.dart';
import '../models/leaderboard_entry.dart';
import '../models/leaderboard_event.dart';
import '../models/quest_progress.dart';
import 'quest_progress_service.dart';
import 'quests_service.dart';

/// The player's own score in an event, worked out on this phone from their
/// own completion records with exactly the same rules the admin portal
/// uses for the official standings. Shown straight away, before the next
/// official calculation; never written anywhere.
class MyEventScore {
  final int score;
  final int quests;
  final int points;

  const MyEventScore({this.score = 0, this.quests = 0, this.points = 0});
}

/// Seasonal leaderboards. Read-only: events and their standings are
/// written by the admin portal, which calculates scores from completion
/// records -- the app never submits a score.
class LeaderboardEventsService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final QuestProgressService _progressService = QuestProgressService();
  final QuestsService _questsService = QuestsService();

  /// Published events, live first, then upcoming (soonest first), then
  /// past ones (most recent first).
  Future<List<LeaderboardEvent>> fetchEvents() async {
    final snapshot = await _db.collection('leaderboardEvents').where('status', isEqualTo: 'published').get();
    final events = snapshot.docs
        .map((doc) => LeaderboardEvent.fromFirestore(doc.id, doc.data()))
        .whereType<LeaderboardEvent>()
        .toList();
    final now = DateTime.now();
    int order(LeaderboardEvent e) => switch (e.phaseAt(now)) {
          EventPhase.live => 0,
          EventPhase.upcoming => 1,
          EventPhase.ended => 2,
        };
    events.sort((a, b) {
      final byPhase = order(a).compareTo(order(b));
      if (byPhase != 0) return byPhase;
      if (a.phaseAt(now) == EventPhase.upcoming) return a.startAt.compareTo(b.startAt);
      return b.endAt.compareTo(a.endAt);
    });
    return events;
  }

  Future<LeaderboardEvent?> fetchEvent(String id) async {
    final doc = await _db.collection('leaderboardEvents').doc(id).get();
    final data = doc.data();
    return data == null ? null : LeaderboardEvent.fromFirestore(doc.id, data);
  }

  /// The latest calculated standings, or null before the first calculation.
  Future<EventResults?> fetchResults(String eventId) async {
    final doc = await _db.collection('leaderboardEventResults').doc(eventId).get();
    final data = doc.data();
    return data == null ? null : EventResults.fromFirestore(data);
  }

  /// Leaderboard entries (photo, frame, level, profile) for these players,
  /// 30 per read.
  Future<Map<String, LeaderboardEntry>> fetchEntries(Iterable<String> userIds) async {
    final ids = userIds.toSet().toList();
    final result = <String, LeaderboardEntry>{};
    for (var i = 0; i < ids.length; i += 30) {
      final chunk = ids.sublist(i, i + 30 > ids.length ? ids.length : i + 30);
      final snap = await _db.collection('leaderboardEntries').where(FieldPath.documentId, whereIn: chunk).get();
      for (final doc in snap.docs) {
        result[doc.id] = LeaderboardEntry.fromFirestore(doc.data());
      }
    }
    return result;
  }

  /// Everything needed to work out the player's own scores, loaded once.
  Future<(Map<String, QuestProgress>, Map<String, CampusQuest>)> loadMyRecords(String userId) async {
    final results = await Future.wait<Object?>([
      _progressService.getAllProgressForUser(userId),
      _questsService.fetchAllQuestsIncludingInactive(),
    ]);
    final progress = results[0] as Map<String, QuestProgress>;
    final quests = results[1] as List<CampusQuest>;
    return (progress, {for (final q in quests) q.id: q});
  }

  /// The player's score in [event] from their own completion records.
  static MyEventScore myScore(
    LeaderboardEvent event,
    Map<String, QuestProgress> progressByQuestId,
    Map<String, CampusQuest> questsById,
  ) {
    final only = event.scoring == 'challenges' ? event.questIds.toSet() : null;
    var quests = 0;
    var points = 0;
    for (final progress in progressByQuestId.values) {
      if (only != null && !only.contains(progress.questId)) continue;
      for (final c in completionsOf(progress, questsById[progress.questId])) {
        if (c.completedAt.isBefore(event.startAt) || !c.completedAt.isBefore(event.endAt)) continue;
        quests++;
        points += c.points;
      }
    }
    return MyEventScore(score: event.countsQuests ? quests : points, quests: quests, points: points);
  }

  /// Where [score] would place among the latest standings (other players
  /// with a higher score, plus one). Only an estimate between calculations.
  static int estimateRank(EventResults? results, String userId, int score) {
    if (results == null) return 1;
    var ahead = 0;
    for (final r in results.rows) {
      if (r.userId != userId && r.score > score) ahead++;
    }
    return ahead + 1;
  }
}
