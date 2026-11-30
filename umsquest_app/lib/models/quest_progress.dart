import 'package:cloud_firestore/cloud_firestore.dart';

/// One completion of a quest, with the rewards exactly as they were at that
/// moment. If the admin later changes the quest's points (or deactivates
/// it), what the player already earned never changes.
class QuestCompletion {
  final DateTime completedAt;
  final int points;
  final int xp;
  final int rulesVersion;

  const QuestCompletion({
    required this.completedAt,
    required this.points,
    required this.xp,
    this.rulesVersion = 1,
  });

  factory QuestCompletion.fromMap(Map<String, dynamic> map) {
    return QuestCompletion(
      completedAt: (map['completedAt'] as Timestamp?)?.toDate() ?? DateTime.fromMillisecondsSinceEpoch(0),
      points: (map['points'] as num?)?.toInt() ?? 0,
      xp: (map['xp'] as num?)?.toInt() ?? 0,
      rulesVersion: (map['rulesVersion'] as num?)?.toInt() ?? 1,
    );
  }

  Map<String, dynamic> toMap() => {
        'completedAt': Timestamp.fromDate(completedAt),
        'points': points,
        'xp': xp,
        'rulesVersion': rulesVersion,
      };
}

/// One try at a quiz quest. Saved when the quiz starts (so leaving half-way
/// still uses the try) and filled in when it's submitted.
class QuizAttempt {
  final DateTime startedAt;
  final DateTime? finishedAt;
  final int correct;
  final int total;

  /// Score out of 100.
  final int score;
  final bool passed;

  const QuizAttempt({
    required this.startedAt,
    this.finishedAt,
    this.correct = 0,
    this.total = 0,
    this.score = 0,
    this.passed = false,
  });

  bool get isFinished => finishedAt != null;

  factory QuizAttempt.fromMap(Map<String, dynamic> map) {
    return QuizAttempt(
      startedAt: (map['startedAt'] as Timestamp?)?.toDate() ?? DateTime.fromMillisecondsSinceEpoch(0),
      finishedAt: (map['finishedAt'] as Timestamp?)?.toDate(),
      correct: (map['correct'] as num?)?.toInt() ?? 0,
      total: (map['total'] as num?)?.toInt() ?? 0,
      score: (map['score'] as num?)?.toInt() ?? 0,
      passed: map['passed'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toMap() => {
        'startedAt': Timestamp.fromDate(startedAt),
        if (finishedAt != null) 'finishedAt': Timestamp.fromDate(finishedAt!),
        'correct': correct,
        'total': total,
        'score': score,
        'passed': passed,
      };
}

/// A single user's real progress on a single quest, backed by its own
/// Firestore `questProgress` collection -- kept separate from `quests`
/// itself (which stays admin-owned/global: is this quest open at all,
/// what does it reward, etc.) since per-user completion is fundamentally
/// different, user-generated data.
///
/// Document ID is deterministic: "{userId}_{questId}" -- this makes "has
/// this user completed this quest" a direct lookup, and naturally prevents
/// duplicate records for the same user+quest pair.
///
/// Repeating quests (daily/weekly) keep every completion in [completions],
/// each with its own reward snapshot. Records from before snapshots
/// existed only have isCompleted/completedAt; QuestProgressService turns
/// those into a single snapshotted completion the first time it reads them.
class QuestProgress {
  final String userId;
  final String questId;

  /// True once the quest has been completed at least once (ever).
  final bool isCompleted;

  /// The most recent completion.
  final DateTime? completedAt;

  /// IDs of checkpoints visited in the current round, for 'explore' quests.
  final List<String> completedCheckpointIds;

  /// Which round [completedCheckpointIds] belongs to ('2026-10-17' for a
  /// daily quest, 'week-2026-10-12' for weekly, 'once' for one-time).
  final String? checkpointPeriod;

  /// When the current exploration round started (first checkpoint), for
  /// quests with a time limit.
  final DateTime? startedAt;

  /// Every completion, oldest first, each with its reward snapshot.
  final List<QuestCompletion> completions;

  /// Snapshot of the quest at the latest completion, so history still
  /// reads correctly if the quest is later renamed, deactivated or removed.
  final String? questName;
  final String? questMode;
  final bool? isStudentOnly;

  /// Quiz quests: every try, oldest first (the most recent 100 are kept).
  final List<QuizAttempt> quizAttempts;

  const QuestProgress({
    required this.userId,
    required this.questId,
    this.isCompleted = false,
    this.completedAt,
    this.completedCheckpointIds = const [],
    this.checkpointPeriod,
    this.startedAt,
    this.completions = const [],
    this.questName,
    this.questMode,
    this.isStudentOnly,
    this.quizAttempts = const [],
  });

  static String docId(String userId, String questId) => '${userId}_$questId';

  /// How many times this quest has been completed (records from before
  /// snapshots count as one).
  int get completionCount => completions.isNotEmpty ? completions.length : (isCompleted ? 1 : 0);

  /// True for an old record that still needs its snapshot written.
  bool get needsSnapshot => isCompleted && completions.isEmpty;

  /// Best quiz score so far (null before any finished try).
  int? get bestQuizScore {
    final finished = quizAttempts.where((a) => a.isFinished);
    if (finished.isEmpty) return null;
    return finished.map((a) => a.score).reduce((a, b) => a > b ? a : b);
  }

  QuestProgress copyWith({
    bool? isCompleted,
    DateTime? completedAt,
    List<QuestCompletion>? completions,
    List<QuizAttempt>? quizAttempts,
    String? questName,
    String? questMode,
    bool? isStudentOnly,
  }) {
    return QuestProgress(
      userId: userId,
      questId: questId,
      isCompleted: isCompleted ?? this.isCompleted,
      completedAt: completedAt ?? this.completedAt,
      completedCheckpointIds: completedCheckpointIds,
      checkpointPeriod: checkpointPeriod,
      startedAt: startedAt,
      completions: completions ?? this.completions,
      questName: questName ?? this.questName,
      questMode: questMode ?? this.questMode,
      isStudentOnly: isStudentOnly ?? this.isStudentOnly,
      quizAttempts: quizAttempts ?? this.quizAttempts,
    );
  }

  factory QuestProgress.fromFirestore(Map<String, dynamic> data) {
    return QuestProgress(
      userId: data['userId'] as String? ?? '',
      questId: data['questId'] as String? ?? '',
      isCompleted: data['isCompleted'] as bool? ?? false,
      completedAt: (data['completedAt'] as Timestamp?)?.toDate(),
      completedCheckpointIds: (data['completedCheckpointIds'] as List<dynamic>?)?.cast<String>() ?? const [],
      checkpointPeriod: data['checkpointPeriod'] as String?,
      startedAt: (data['startedAt'] as Timestamp?)?.toDate(),
      completions: (data['completions'] as List<dynamic>?)
              ?.map((c) => QuestCompletion.fromMap(Map<String, dynamic>.from(c as Map)))
              .toList() ??
          const [],
      questName: data['questName'] as String?,
      questMode: data['questMode'] as String?,
      isStudentOnly: data['isStudentOnly'] as bool?,
      quizAttempts: (data['quizAttempts'] as List<dynamic>?)
              ?.map((a) => QuizAttempt.fromMap(Map<String, dynamic>.from(a as Map)))
              .toList() ??
          const [],
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'userId': userId,
      'questId': questId,
      'isCompleted': isCompleted,
      'completedAt': completedAt != null ? Timestamp.fromDate(completedAt!) : null,
      'completedCheckpointIds': completedCheckpointIds,
      'checkpointPeriod': checkpointPeriod,
      'startedAt': startedAt != null ? Timestamp.fromDate(startedAt!) : null,
      'completions': completions.map((c) => c.toMap()).toList(),
      if (questName != null) 'questName': questName,
      if (questMode != null) 'questMode': questMode,
      if (isStudentOnly != null) 'isStudentOnly': isStudentOnly,
      if (quizAttempts.isNotEmpty) 'quizAttempts': quizAttempts.map((a) => a.toMap()).toList(),
    };
  }
}
