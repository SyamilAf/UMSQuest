import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/campus_badge.dart';
import '../models/badge_summary.dart';
import '../models/campus_location.dart' show decodeBase64Image;
import '../models/campus_quest.dart';
import '../models/campus_title.dart';
import '../models/localized_text.dart';
import '../models/quest_progress.dart';
import '../models/user_badge.dart';
import '../models/user_stats.dart';
import 'leaderboard_service.dart';
import 'notifications_service.dart';
import 'quest_progress_service.dart';
import 'quests_service.dart';
import 'session_cache.dart';
import 'tour_run.dart';

/// Badge/title DEFINITIONS (`badges`, `titles` collections) are admin-owned
/// and read-only from this app, same pattern as LocationsService/
/// QuestsService. Which badges a user has actually EARNED (`userBadges`)
/// is genuinely written by the app -- but only ever as the direct result
/// of evaluating real progress against a badge's criteria, the same
/// principle as QuestProgressService: the app confirms something is
/// genuinely true (via computeUserStats/QuestProgress), then records that
/// fact -- it never lets a badge be claimed without its criteria actually
/// being met.
class BadgesService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final QuestProgressService _progressService = QuestProgressService();
  final QuestsService _questsService = QuestsService();
  final NotificationsService _notificationsService = NotificationsService();

  CollectionReference<Map<String, dynamic>> get _badgesCollection => _db.collection('badges');
  CollectionReference<Map<String, dynamic>> get _titlesCollection => _db.collection('titles');
  CollectionReference<Map<String, dynamic>> get _userBadgesCollection => _db.collection('userBadges');

  /// Every badge (any status), in the admin's display order. Screens show
  /// the active ones plus any inactive ones the player already earned.
  ///
  /// Read once and shared for five minutes (an admin edits them rarely);
  /// [force]: read the server now (pull to refresh).
  Future<List<CampusBadge>> fetchAllBadges({bool force = false}) async {
    return List.of(await _allBadges.get(_readAllBadges, force: force));
  }

  static final _allBadges = SessionCache<List<CampusBadge>>(const Duration(minutes: 5), keep: (b) => b.isNotEmpty);

  Future<List<CampusBadge>> _readAllBadges() async {
    final snapshot = await _badgesCollection.get();
    final badges = snapshot.docs
        .map((doc) => CampusBadge.fromFirestore(doc.id, doc.data()))
        .where((badge) => badge.status != 'draft')
        .toList();
    badges.sort((a, b) {
      final order = (a.displayOrder ?? 1 << 30).compareTo(b.displayOrder ?? 1 << 30);
      return order != 0 ? order : a.name.compareTo(b.name);
    });
    return badges;
  }

  // Badge definitions for other players' popups, one read per session (an
  // admin edits them rarely). The player's own screens read them fresh.
  static Future<List<CampusBadge>>? _badgesCache;

  Future<List<CampusBadge>> fetchAllBadgesCached() {
    return _badgesCache ??= fetchAllBadges().catchError((Object error) {
      _badgesCache = null;
      throw error;
    });
  }

  // Players whose badge summary this session already published.
  static final Set<String> _summaryPublished = {};

  /// Puts the player's public badge summary on their leaderboard entry
  /// (BadgeSummary): after new badges ([force], from
  /// [checkAndAwardBadges]) and otherwise once per session, which also
  /// fills it in for entries written before it existed. Best effort: a
  /// failure never blocks play, and is retried next session.
  Future<void> publishBadgeSummary(
    String userId, {
    bool force = false,
    List<UserBadge>? earned,
    List<CampusBadge>? definitions,
  }) async {
    if (!force && _summaryPublished.contains(userId)) return;
    try {
      final summary = BadgeSummary.of(earned ?? await getUserBadges(userId), definitions ?? await fetchAllBadges());
      await LeaderboardService().publishBadgeSummary(userId, summary);
      _summaryPublished.add(userId);
    } catch (_) {
      // No entry yet, a guest, or offline: the next sync tries again.
    }
  }

  /// Badges to show to this player: active ones they can earn, plus every
  /// badge they've earned (even if it was deactivated since).
  static List<CampusBadge> visibleBadges(List<CampusBadge> all, Set<String> earnedIds, {required bool isStudent}) {
    return all
        .where((b) => earnedIds.contains(b.id) || (b.isAvailable && (!b.isStudentOnly || isStudent)))
        .toList();
  }

  // Titles change rarely (an admin edits them), so the player's own
  // screens share one read per session; Rewards reads them fresh.
  static Future<List<CampusTitle>>? _titlesCache;

  /// Active titles, read once per session. A failed read is retried next
  /// time.
  Future<List<CampusTitle>> fetchTitlesCached() {
    return _titlesCache ??= fetchAllTitles().catchError((Object error) {
      _titlesCache = null;
      throw error;
    });
  }

  Future<List<CampusTitle>> fetchAllTitles() async {
    final snapshot = await _titlesCollection.get();
    return snapshot.docs
        .map((doc) => CampusTitle.fromFirestore(doc.id, doc.data()))
        .where((title) => title.isActive)
        .toList();
  }

  ///
  /// One read shared for a minute (Profile, Rewards, the stats); awarding a
  /// badge forgets it. [force]: read the server now (pull to refresh).
  Future<List<UserBadge>> getUserBadges(String userId, {bool force = false}) async {
    return List.of(await _userBadges[userId].get(() => _readUserBadges(userId), force: force));
  }

  static final _userBadges = SessionCaches<List<UserBadge>>(const Duration(minutes: 1));

  Future<List<UserBadge>> _readUserBadges(String userId) async {
    final snapshot = await _userBadgesCollection.where('userId', isEqualTo: userId).get();
    return snapshot.docs.map((doc) => UserBadge.fromFirestore(doc.data())).toList();
  }

  // Badge art is downloaded once per session (animated files included).
  static final Map<String, Future<Uint8List?>> _imageCache = {};

  /// The uploaded badge art, exactly as uploaded (animated GIF/WebP play
  /// with Image.memory), or null.
  Future<Uint8List?> fetchBadgeImage(String badgeId) {
    return _imageCache.putIfAbsent(badgeId, () async {
      try {
        final doc = await _db.collection('badgeImages').doc(badgeId).get();
        return decodeBase64Image(doc.data()?['image'] as String?);
      } catch (_) {
        _imageCache.remove(badgeId); // try again next time
        return null;
      }
    });
  }

  /// Evaluates every not-yet-earned badge's criteria against this user's
  /// REAL current progress, awards any that are now genuinely met, and
  /// returns just the newly-earned ones (for the "Badge unlocked!"
  /// celebration -- callers that don't need that can ignore the result).
  Future<List<CampusBadge>> checkAndAwardBadges(String userId, {bool? isStudent}) async {
    final firstReads = await Future.wait<Object>([fetchAllBadges(), getUserBadges(userId)]);
    final everyBadge = firstReads[0] as List<CampusBadge>;
    final allBadges = everyBadge.where((b) => b.isAvailable).toList();
    final earnedRecords = firstReads[1] as List<UserBadge>;
    final earnedBadgeIds = earnedRecords.map((b) => b.badgeId).toSet();

    var student = isStudent;
    if (student == null) {
      try {
        final profile = await _db.collection('users').doc(userId).get();
        student = profile.data()?['userType'] == 'student';
      } catch (_) {
        student = false;
      }
    }
    final unearnedBadges =
        allBadges.where((b) => !earnedBadgeIds.contains(b.id) && (!b.isStudentOnly || student == true)).toList();
    if (unearnedBadges.isEmpty) return [];

    // Finished campus tours, read only when a badge asks for them.
    final toursNeeded = unearnedBadges.any((b) => b.criteriaType == 'toursCompleted');
    final reads = await Future.wait<Object>([
      _progressService.computeUserStats(userId),
      if (toursNeeded) TourRunStore.completedCount(userId) else Future.value(0),
      _progressService.getAllProgressForUser(userId),
      // Every quest, including deactivated ones, so past completions still count.
      _questsService.fetchAllQuestsIncludingInactive(),
    ]);
    final stats = reads[0] as UserStats;
    final toursCompleted = reads[1] as int;
    final progressByQuestId = reads[2] as Map<String, QuestProgress>;
    final completedProgress = progressByQuestId.values.where((p) => p.completionCount > 0).toList();
    final allQuests = reads[3] as List<CampusQuest>;
    final questsById = {for (final quest in allQuests) quest.id: quest};

    final newlyEarned = <CampusBadge>[];
    final awarded = <UserBadge>[];
    var earnedCount = earnedBadgeIds.length;

    // Repeat until nothing new unlocks, so "collect N badges" badges count
    // the ones earned a moment ago.
    var changed = true;
    while (changed) {
      changed = false;
      for (final badge in unearnedBadges) {
        if (newlyEarned.contains(badge)) continue;
        if (!_isCriteriaMet(badge, stats, completedProgress, questsById, earnedCount, toursCompleted)) continue;

        final userBadge = UserBadge(userId: userId, badgeId: badge.id, earnedAt: DateTime.now());
        await _userBadgesCollection
            .doc(UserBadge.docId(userId, badge.id))
            .set(userBadge.toFirestoreMap(), SetOptions(merge: true));
        _userBadges.invalidate(userId);
        newlyEarned.add(badge);
        awarded.add(userBadge);
        earnedCount++;
        changed = true;

        // Best-effort -- a notification failing to send should never
        // block the badge itself from being genuinely awarded.
        try {
          await _notificationsService.notifyBadgeUnlocked(userId: userId, badgeId: badge.id, badgeName: badge.nameEn, badgeNameMs: msText(badge.ms, 'name'));
        } catch (_) {
          // Not critical.
        }
      }
    }

    // The leaderboard popup's public summary follows the new badges.
    if (awarded.isNotEmpty) {
      await publishBadgeSummary(userId, force: true, earned: [...earnedRecords, ...awarded], definitions: everyBadge);
    }

    return newlyEarned;
  }

  /// Progress toward a badge, as (current, target), for a progress bar on
  /// still-locked badges. Null for yes/no requirements (a specific quest
  /// or location, time of day).
  (int, int)? progressTowardBadge(
    CampusBadge badge,
    UserStats stats,
    List<QuestProgress> completedProgress,
    Map<String, CampusQuest> questsById, {
    int earnedBadgeCount = 0,
    int toursCompleted = 0,
  }) {
    final target = badge.criteriaThreshold;
    switch (badge.criteriaType) {
      case 'questCount':
        return (stats.questsCompletedCount, target);
      case 'points':
        return (stats.totalPoints, target);
      case 'level':
        return (stats.level, target);
      case 'modeCount':
        return (_modeCompletions(badge.criteriaMode, completedProgress, questsById), target);
      case 'uniqueLocations':
        return (_visitedLocations(completedProgress, questsById).length, target);
      case 'categoryCount':
        return (_categoryCompletions(badge.criteriaCategory, completedProgress, questsById), target);
      case 'streak':
        return (_longestStreak(completedProgress), target);
      case 'badgeCount':
        return (earnedBadgeCount, target);
      case 'toursCompleted':
        return (toursCompleted, target);
      default:
        return null;
    }
  }

  bool _isCriteriaMet(
    CampusBadge badge,
    UserStats stats,
    List<QuestProgress> completedProgress,
    Map<String, CampusQuest> questsById,
    int earnedBadgeCount,
    int toursCompleted,
  ) {
    final target = badge.criteriaThreshold;
    switch (badge.criteriaType) {
      case 'specificQuest':
        return badge.criteriaQuestId != null && completedProgress.any((p) => p.questId == badge.criteriaQuestId);
      case 'specificLocation':
        final id = badge.criteriaLocationId;
        return id != null && _visitedLocations(completedProgress, questsById).contains(id);
      case 'timeOfDay':
        return completedProgress.any((p) {
          final times = p.completions.isNotEmpty
              ? p.completions.map((c) => c.completedAt)
              : [if (p.completedAt != null) p.completedAt!];
          return times.any((at) {
            final hour = at.hour;
            if (badge.criteriaAfterHour != null) return hour >= badge.criteriaAfterHour!;
            if (badge.criteriaBeforeHour != null) return hour < badge.criteriaBeforeHour!;
            return false;
          });
        });
      default:
        final progress = progressTowardBadge(badge, stats, completedProgress, questsById, earnedBadgeCount: earnedBadgeCount, toursCompleted: toursCompleted);
        return progress != null && target > 0 && progress.$1 >= target;
    }
  }

  /// Completions of quests of one type. Every completion counts, so repeating
  /// a daily quest also counts towards a type badge. Uses the type saved at
  /// completion if the quest has since been removed.
  int _modeCompletions(String? mode, List<QuestProgress> completedProgress, Map<String, CampusQuest> questsById) {
    var count = 0;
    for (final p in completedProgress) {
      final questMode = questsById[p.questId]?.mode ?? p.questMode;
      if (questMode != null && questMode == mode) count += p.completionCount;
    }
    return count;
  }

  int _categoryCompletions(String? category, List<QuestProgress> completedProgress, Map<String, CampusQuest> questsById) {
    if (category == null) return 0;
    var count = 0;
    for (final p in completedProgress) {
      if (questsById[p.questId]?.category == category) count += p.completionCount;
    }
    return count;
  }

  /// Places the player has been: the location of every quest they
  /// completed, and the checkpoints they checked in at. Older quests with
  /// no linked location count by their location name.
  Set<String> _visitedLocations(List<QuestProgress> completedProgress, Map<String, CampusQuest> questsById) {
    final places = <String>{};
    for (final p in completedProgress) {
      final quest = questsById[p.questId];
      if (quest == null) continue;
      if (quest.checkpoints.isNotEmpty) {
        for (final checkpoint in quest.checkpoints) {
          if (!p.completedCheckpointIds.contains(checkpoint.id)) continue;
          places.add(checkpoint.locationId ?? 'name:${checkpoint.nameEn.trim().toLowerCase()}');
        }
      } else if (quest.locationId != null) {
        places.add(quest.locationId!);
      } else if (quest.locationNameEn.trim().isNotEmpty && quest.hasMapPosition) {
        // Matched on the English, so the count never depends on the language.
        places.add('name:${quest.locationNameEn.trim().toLowerCase()}');
      }
    }
    return places;
  }

  /// The most days in a row with at least one completion, ever.
  int _longestStreak(List<QuestProgress> completedProgress) {
    final days = <DateTime>{};
    for (final p in completedProgress) {
      final times = p.completions.isNotEmpty ? p.completions.map((c) => c.completedAt) : [if (p.completedAt != null) p.completedAt!];
      for (final at in times) {
        days.add(DateTime(at.year, at.month, at.day));
      }
    }
    final sorted = days.toList()..sort();
    var best = 0;
    var run = 0;
    DateTime? previous;
    for (final day in sorted) {
      run = previous != null && DateTime(previous.year, previous.month, previous.day + 1) == day ? run + 1 : 1;
      if (run > best) best = run;
      previous = day;
    }
    return best;
  }
}
