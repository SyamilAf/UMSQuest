import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/campus_quest.dart';
import '../models/quest_progress.dart';
import '../models/quest_quiz.dart';
import '../models/user_stats.dart';
import 'badges_service.dart';
import 'quests_service.dart';
import 'rewards_service.dart';
import 'session_cache.dart';
import '../models/localized_text.dart';

// ---------------------------------------------------------------------------
// Rounds: daily quests can be completed again every day, weekly quests every
// week (weeks start on Monday), one-time ('special') quests once.
// ---------------------------------------------------------------------------

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Identifies the round a moment falls in for a quest's repeat rule.
String questPeriodKey(String frequency, DateTime time) {
  switch (frequency) {
    case 'daily':
      return _ymd(time);
    case 'weekly':
      final monday = DateTime(time.year, time.month, time.day - (time.weekday - 1));
      return 'week-${_ymd(monday)}';
    default:
      return 'once';
  }
}

/// The admin's "max attempts" limit on how many times a quest can be
/// completed has been reached. (For quizzes, max attempts limits tries per
/// round instead -- see quizAttemptsLeft.)
bool hasReachedMaxCompletions(CampusQuest quest, QuestProgress? progress) {
  if (quest.isQuiz) return false;
  final max = quest.maxAttempts;
  return max != null && progress != null && progress.completionCount >= max;
}

/// Already completed in the current round (or completed for good).
bool isCompletedThisRound(CampusQuest quest, QuestProgress? progress, [DateTime? now]) {
  if (progress == null || progress.completionCount == 0) return false;
  if (hasReachedMaxCompletions(quest, progress)) return true;
  if (!quest.repeats) return true;
  final last = progress.completedAt;
  if (last == null) return false;
  final current = now ?? DateTime.now();
  return questPeriodKey(quest.frequency, last) == questPeriodKey(quest.frequency, current);
}

/// Checkpoints visited in the CURRENT round of an exploration quest. A new
/// day/week starts a fresh round, and a round that ran past the quest's time
/// limit starts over.
List<String> currentCheckpointIds(CampusQuest quest, QuestProgress? progress, [DateTime? now]) {
  if (progress == null || progress.completedCheckpointIds.isEmpty) return const [];
  final current = now ?? DateTime.now();
  final period = questPeriodKey(quest.frequency, current);
  final recorded = progress.checkpointPeriod ??
      (progress.completedAt != null ? questPeriodKey(quest.frequency, progress.completedAt!) : period);
  if (recorded != period) return const [];
  if (isTimeLimitExpired(quest, progress, current)) return const [];
  return progress.completedCheckpointIds;
}

/// An exploration round with a time limit that ran out before finishing.
bool isTimeLimitExpired(CampusQuest quest, QuestProgress? progress, [DateTime? now]) {
  final limit = quest.timeLimitMinutes;
  final started = progress?.startedAt;
  if (limit == null || started == null) return false;
  if (isCompletedThisRound(quest, progress, now)) return false;
  return (now ?? DateTime.now()).isAfter(started.add(Duration(minutes: limit)));
}

/// Quiz tries started in the current round (today / this week / ever for a
/// one-time quiz).
List<QuizAttempt> quizAttemptsThisRound(CampusQuest quest, QuestProgress? progress, [DateTime? now]) {
  if (progress == null) return const [];
  final period = questPeriodKey(quest.frequency, now ?? DateTime.now());
  return progress.quizAttempts.where((a) => questPeriodKey(quest.frequency, a.startedAt) == period).toList();
}

/// Tries left this round, or null when the admin set no limit.
int? quizAttemptsLeft(CampusQuest quest, QuestProgress? progress, [DateTime? now]) {
  final max = quest.maxAttempts;
  if (max == null) return null;
  final left = max - quizAttemptsThisRound(quest, progress, now).length;
  return left < 0 ? 0 : left;
}

/// Monday 00:00 of the week containing [d] (weeks run Monday to Sunday).
DateTime startOfWeek(DateTime d) => DateTime(d.year, d.month, d.day - (d.weekday - DateTime.monday));

/// '2026-10-19': the Monday the week of [d] starts on. Saved on the
/// leaderboard entry so last week's points never count as this week's.
String weekKeyFor(DateTime d) {
  final m = startOfWeek(d);
  return '${m.year}-${m.month.toString().padLeft(2, '0')}-${m.day.toString().padLeft(2, '0')}';
}

/// '2026-10'
String monthKeyFor(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';

/// Completions with their reward snapshots. A record from before snapshots
/// existed counts as one completion at the quest's values.
List<QuestCompletion> completionsOf(QuestProgress progress, CampusQuest? quest) {
  if (progress.completions.isNotEmpty) return progress.completions;
  if (!progress.isCompleted) return const [];
  return [
    QuestCompletion(
      completedAt: progress.completedAt ?? DateTime.fromMillisecondsSinceEpoch(0),
      points: quest?.points ?? 0,
      xp: quest?.xpReward ?? 0,
      rulesVersion: quest?.rulesVersion ?? 1,
    ),
  ];
}

/// Reads and writes the SIGNED-IN USER's OWN quest progress.
///
/// Unlike LocationsService/QuestsService (read-only, admin owns writes),
/// this one genuinely writes from the mobile app -- because progress is
/// the player's own data, not admin-managed content. Firestore rules
/// enforce that a user can only ever read/write their own progress
/// documents (see the /questProgress rule).
class QuestProgressService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final QuestsService _questsService = QuestsService();

  CollectionReference<Map<String, dynamic>> get _collection => _db.collection('questProgress');

  Future<QuestProgress?> getProgress(String userId, String questId) async {
    final doc = await _collection.doc(QuestProgress.docId(userId, questId)).get();
    if (!doc.exists) return null;
    return QuestProgress.fromFirestore(doc.data()!);
  }

  // The player's progress is read by every tab (quest states, stats,
  // badges), so one read is shared for a minute. Every write below forgets
  // it, so the player's own play always shows at once.
  static final _progress = SessionCaches<Map<String, QuestProgress>>(const Duration(minutes: 1));

  /// The stats computed last for each player this session, for a screen to
  /// show at once while it reads them again ([lastUserStats]).
  static final Map<String, UserStats> _lastStats = {};

  /// This player's stats as last computed this session (null before),
  /// shown while [computeUserStats] runs again.
  static UserStats? lastUserStats(String userId) => _lastStats[userId];

  void _forget(String userId) => _progress.invalidate(userId);

  /// All of this user's progress records, keyed by questId.
  ///
  /// [force]: read the server now (pull to refresh).
  Future<Map<String, QuestProgress>> getAllProgressForUser(String userId, {bool force = false}) async {
    final progress = await _progress[userId].get(() async {
      final snapshot = await _collection.where('userId', isEqualTo: userId).get();
      final entries = snapshot.docs.map((doc) => QuestProgress.fromFirestore(doc.data()));
      return {for (final progress in entries) progress.questId: progress};
    }, force: force);
    return Map.of(progress);
  }

  /// Records a completion of [quest] with a snapshot of its rewards right
  /// now. Does nothing (and returns the existing record) if it was already
  /// completed this round, so a double tap can never award points twice.
  Future<QuestProgress> markQuestCompleted(String userId, CampusQuest quest) async {
    final now = DateTime.now();
    final existing = await getProgress(userId, quest.id);
    if (existing != null && isCompletedThisRound(quest, existing, now)) return existing;

    final progress = QuestProgress(
      userId: userId,
      questId: quest.id,
      isCompleted: true,
      completedAt: now,
      completedCheckpointIds: existing?.completedCheckpointIds ?? const [],
      checkpointPeriod: existing?.checkpointPeriod,
      startedAt: existing?.startedAt,
      completions: [
        if (existing != null) ...completionsOf(existing, quest),
        QuestCompletion(completedAt: now, points: quest.points, xp: quest.xpReward, rulesVersion: quest.rulesVersion),
      ],
      questName: quest.nameEn,
      questMode: quest.mode,
      isStudentOnly: quest.isStudentOnly,
    );
    await _collection.doc(QuestProgress.docId(userId, quest.id)).set(progress.toFirestoreMap(), SetOptions(merge: true));
    _forget(userId);
    return progress;
  }

  static const _maxStoredQuizAttempts = 100;

  /// Uses up one quiz try. Called as the quiz opens, so leaving half-way
  /// still counts as a try. Throws a StateError with a message for the
  /// player when the quiz can't be started.
  Future<QuestProgress> startQuizAttempt(String userId, CampusQuest quest) async {
    final now = DateTime.now();
    final existing = await getProgress(userId, quest.id);
    if (isCompletedThisRound(quest, existing, now)) {
      throw StateError(tr('You\'ve already passed this quiz.', 'Anda sudah lulus kuiz ini.'));
    }
    if (quizAttemptsLeft(quest, existing, now) == 0) {
      throw StateError(tr('You have no tries left for this quiz.', 'Anda tiada cubaan lagi untuk kuiz ini.'));
    }

    var attempts = [...?existing?.quizAttempts, QuizAttempt(startedAt: now)];
    if (attempts.length > _maxStoredQuizAttempts) {
      attempts = attempts.sublist(attempts.length - _maxStoredQuizAttempts);
    }

    final progress = (existing ?? QuestProgress(userId: userId, questId: quest.id)).copyWith(
      quizAttempts: attempts,
      questName: quest.nameEn,
      questMode: quest.mode,
      isStudentOnly: quest.isStudentOnly,
    );
    await _collection.doc(QuestProgress.docId(userId, quest.id)).set({
      'userId': userId,
      'questId': quest.id,
      'quizAttempts': attempts.map((a) => a.toMap()).toList(),
      'questName': quest.nameEn,
      'questMode': quest.mode,
      'isStudentOnly': quest.isStudentOnly,
      if (existing == null) 'isCompleted': false,
    }, SetOptions(merge: true));
    _forget(userId);
    return progress;
  }

  /// Saves the result of the quiz try started last. Passing records a
  /// completion with a snapshot of the quest's rewards (at most once per
  /// round, like every other quest type).
  Future<QuestProgress> finishQuizAttempt(
    String userId,
    CampusQuest quest, {
    required int correct,
    required int total,
  }) async {
    final now = DateTime.now();
    final existing = await getProgress(userId, quest.id) ?? QuestProgress(userId: userId, questId: quest.id);
    final quiz = quest.quiz ?? const QuestQuiz();
    final passed = quiz.passes(correct, total);

    final result = QuizAttempt(
      startedAt: now,
      finishedAt: now,
      correct: correct,
      total: total,
      score: QuestQuiz.scoreFor(correct, total),
      passed: passed,
    );
    final attempts = [...existing.quizAttempts];
    final openIndex = attempts.lastIndexWhere((a) => !a.isFinished);
    if (openIndex >= 0) {
      attempts[openIndex] = QuizAttempt(
        startedAt: attempts[openIndex].startedAt,
        finishedAt: now,
        correct: result.correct,
        total: result.total,
        score: result.score,
        passed: result.passed,
      );
    } else {
      attempts.add(result);
    }

    final completesNow = passed && !isCompletedThisRound(quest, existing, now);
    final progress = existing.copyWith(
      quizAttempts: attempts,
      isCompleted: completesNow ? true : null,
      completedAt: completesNow ? now : null,
      completions: completesNow
          ? [
              ...completionsOf(existing, quest),
              QuestCompletion(completedAt: now, points: quest.points, xp: quest.xpReward, rulesVersion: quest.rulesVersion),
            ]
          : null,
      questName: quest.nameEn,
      questMode: quest.mode,
      isStudentOnly: quest.isStudentOnly,
    );

    await _collection.doc(QuestProgress.docId(userId, quest.id)).set({
      'userId': userId,
      'questId': quest.id,
      'quizAttempts': attempts.map((a) => a.toMap()).toList(),
      'questName': quest.nameEn,
      'questMode': quest.mode,
      'isStudentOnly': quest.isStudentOnly,
      if (completesNow) ...{
        'isCompleted': true,
        'completedAt': Timestamp.fromDate(now),
        'completions': progress.completions.map((c) => c.toMap()).toList(),
      },
    }, SetOptions(merge: true));
    _forget(userId);
    return progress;
  }

  /// Checks in at one checkpoint of an exploration quest. The quest
  /// completes itself once enough checkpoints are visited this round
  /// ([CampusQuest.requiredCheckpointCount]: all of them, or "any N").
  /// With "visit in order", only the next checkpoint can be checked in.
  Future<QuestProgress> markCheckpointCompleted(String userId, CampusQuest quest, String checkpointId) async {
    final now = DateTime.now();
    final existing = await getProgress(userId, quest.id);
    if (existing != null && isCompletedThisRound(quest, existing, now)) return existing;

    final visited = currentCheckpointIds(quest, existing, now);
    if (quest.orderedCheckpoints) {
      final next = quest.checkpoints.map((c) => c.id).firstWhere((id) => !visited.contains(id), orElse: () => '');
      if (next != checkpointId) {
        throw StateError(tr('Visit the checkpoints in order.', 'Lawati titik semak mengikut urutan.'));
      }
    }

    final ids = <String>{...visited, checkpointId}.toList();
    final done = ids.length >= quest.requiredCheckpointCount;
    final freshRound = visited.isEmpty;

    final progress = QuestProgress(
      userId: userId,
      questId: quest.id,
      isCompleted: done || (existing?.isCompleted ?? false),
      completedAt: done ? now : existing?.completedAt,
      completedCheckpointIds: ids,
      checkpointPeriod: questPeriodKey(quest.frequency, now),
      startedAt: freshRound ? now : (existing?.startedAt ?? now),
      completions: [
        if (existing != null) ...completionsOf(existing, quest),
        if (done)
          QuestCompletion(completedAt: now, points: quest.points, xp: quest.xpReward, rulesVersion: quest.rulesVersion),
      ],
      questName: quest.nameEn,
      questMode: quest.mode,
      isStudentOnly: quest.isStudentOnly,
    );

    await _collection.doc(QuestProgress.docId(userId, quest.id)).set(progress.toFirestoreMap(), SetOptions(merge: true));
    _forget(userId);
    return progress;
  }

  /// Quests as THIS player sees them: their progress applied, and
  /// reward-only quests locked unless they've claimed the reward.
  ///
  /// [force]: read the server now (pull to refresh).
  Future<List<CampusQuest>> questsForPlayer(String? userId, List<CampusQuest> quests, {bool force = false}) async {
    if (userId == null) return quests;
    final results = await Future.wait([
      getAllProgressForUser(userId, force: force),
      RewardsService().getClaimedRewardIds(userId, force: force),
    ]);
    return applyUserProgress(
      quests,
      results[0] as Map<String, QuestProgress>,
      claimedRewardIds: results[1] as Set<String>,
    );
  }

  /// Saves the reward snapshot for a completion recorded before snapshots
  /// existed, so later changes to the quest can't alter it. Best-effort.
  Future<void> _saveLegacySnapshot(QuestProgress progress, CampusQuest quest) async {
    try {
      await _collection.doc(QuestProgress.docId(progress.userId, progress.questId)).set({
        'completions': completionsOf(progress, quest).map((c) => c.toMap()).toList(),
        'questName': quest.nameEn,
        'questMode': quest.mode,
        'isStudentOnly': quest.isStudentOnly,
      }, SetOptions(merge: true));
    } catch (_) {
      // Not critical: the values are recomputed the same way next time.
    }
  }

  /// This user's REAL aggregate stats, summed from their completion
  /// snapshots -- so points already earned never change when a quest is
  /// edited or deactivated. See UserStats's doc comment for how
  /// currentStreak is derived.
  ///
  /// The three reads (progress, quests, badges) go out together.
  /// [force]: read the server now (pull to refresh).
  Future<UserStats> computeUserStats(String userId, {bool force = false}) async {
    final stats = await _computeUserStats(userId, force: force);
    _lastStats[userId] = stats;
    return stats;
  }

  Future<UserStats> _computeUserStats(String userId, {required bool force}) async {
    final progressRead = getAllProgressForUser(userId, force: force);
    // Every quest, including deactivated ones, so old completions still count.
    final questsRead = _questsService.fetchAllQuestsIncludingInactive(force: force);
    // Badges really earned (userBadges), not guessed from quests; shown as
    // 0 until they can be read.
    final badgesRead = BadgesService().getUserBadges(userId, force: force).then((b) => b.length, onError: (_) => 0);
    // Wait on the others too, so a failure among them is never unhandled.
    unawaited(questsRead.then((_) {}, onError: (_) {}));

    final progressList = (await progressRead).values.where((p) => p.completionCount > 0).toList();
    if (progressList.isEmpty) return const UserStats();

    final allQuests = await questsRead;
    final questsById = {for (final quest in allQuests) quest.id: quest};

    var totalXp = 0;
    var totalPoints = 0;
    var weeklyPoints = 0;
    var monthlyPoints = 0;
    var studentPoints = 0;
    var completedToday = 0;
    var completionCount = 0;
    final now = DateTime.now();
    // Fixed periods: this week (Monday 00:00) and this calendar month.
    final weekStart = startOfWeek(now);
    final monthStart = DateTime(now.year, now.month, 1);
    final activeDays = <DateTime>{};

    for (final progress in progressList) {
      final quest = questsById[progress.questId];
      if (progress.needsSnapshot && quest != null) {
        _saveLegacySnapshot(progress, quest);
      }

      final isStudentQuest = progress.isStudentOnly ?? quest?.isStudentOnly ?? false;

      for (final completion in completionsOf(progress, quest)) {
        completionCount++;
        totalXp += completion.xp;
        totalPoints += completion.points;
        if (isStudentQuest) studentPoints += completion.points;

        final at = completion.completedAt;
        if (!at.isBefore(weekStart)) weeklyPoints += completion.points;
        if (!at.isBefore(monthStart)) monthlyPoints += completion.points;
        activeDays.add(DateTime(at.year, at.month, at.day));
        if (at.year == now.year && at.month == now.month && at.day == now.day) {
          completedToday++;
        }
      }
    }

    // Consecutive calendar days with at least one completion, ending today
    // or yesterday -- yesterday still counts as "on a streak", so it
    // doesn't look broken before today is even over yet.
    var streak = 0;
    var cursor = DateTime(now.year, now.month, now.day);
    if (!activeDays.contains(cursor)) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    while (activeDays.contains(cursor)) {
      streak++;
      cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
    }

    final badgesEarned = await badgesRead;

    return UserStats(
      totalXp: totalXp,
      totalPoints: totalPoints,
      weeklyPoints: weeklyPoints,
      monthlyPoints: monthlyPoints,
      studentPoints: studentPoints,
      // Every completion counts, including repeats of daily/weekly quests.
      questsCompletedCount: completionCount,
      badgesEarnedCount: badgesEarned,
      questsCompletedToday: completedToday,
      currentStreak: streak,
    );
  }
}

/// Turns each quest's admin-set state into THIS player's real state, the
/// single shared place this logic lives -- so every screen that shows
/// quests (list, dashboard, map markers, detail) reflects it identically:
///   - 'locked' until the quest's start date, or while it's a reward-only
///     quest whose Challenge Access reward this player hasn't claimed
///   - 'completed' if done this round (today / this week / ever for a
///     one-time quest), or the max number of completions is reached
///   - exploration checkpoints visited in the current round
List<CampusQuest> applyUserProgress(
  List<CampusQuest> quests,
  Map<String, QuestProgress> progressByQuestId, {
  Set<String> claimedRewardIds = const {},
}) {
  final now = DateTime.now();
  return quests.map((quest) {
    final progress = progressByQuestId[quest.id];

    final String state;
    if (isCompletedThisRound(quest, progress, now)) {
      state = 'completed';
    } else if (quest.isScheduled(now) || quest.isRewardLocked(claimedRewardIds)) {
      state = 'locked';
    } else if (quest.state == 'completed' || quest.state == 'locked') {
      // A state left over from an earlier round (or an old admin value):
      // the player's real state is the one worked out above.
      state = 'available';
    } else {
      state = quest.state;
    }

    // Checkpoints reflect only this round's visits, so a new day/week (or a
    // run past the time limit) starts with every checkpoint open again.
    final visited = currentCheckpointIds(quest, progress, now);
    return quest.copyWith(
      state: state,
      checkpoints: quest.checkpoints.isEmpty
          ? null
          : quest.checkpoints.map((checkpoint) => checkpoint.copyWith(isCompleted: visited.contains(checkpoint.id))).toList(),
    );
  }).toList();
}
