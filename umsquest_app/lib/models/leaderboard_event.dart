import 'package:cloud_firestore/cloud_firestore.dart';

import 'localized_text.dart';

/// Where a seasonal leaderboard is in its life.
enum EventPhase { upcoming, live, ended }

/// A seasonal / time-limited leaderboard created in the admin portal
/// (`leaderboardEvents`). Only published ones are readable by the app.
///
/// Scores start at zero for everyone and only count quests completed
/// between [startAt] (inclusive) and [endAt] (exclusive). Permanent points
/// and the General/Student leaderboards are never affected.
class LeaderboardEvent {
  final String id;

  // The English as stored and the Bahasa Melayu (translations.ms); the
  // getters give the app's language.
  final String nameEn;
  final String descriptionEn;
  final Map<String, dynamic> ms;

  String get name => AppLanguage.pick(nameEn, ms['name']);
  String get description => AppLanguage.pick(descriptionEn, ms['description']);
  final String icon;

  /// 'seasonal' or 'custom'.
  final String type;

  /// 'all', 'student' or 'external'.
  final String eligibility;

  /// 'points', 'quests' or 'challenges' (points from [questIds] only).
  final String scoring;
  final List<String> questIds;

  /// 'weekly', 'monthly' or 'custom'.
  final String duration;
  final DateTime startAt;
  final DateTime endAt;
  final int season;
  final bool autoRepeat;

  final bool prizeEnabled;
  final int prizeTopN;

  /// 'badge' or 'reward'.
  final String prizeKind;
  final String? prizeBadgeId;
  final String? prizeRewardId;

  /// True once the admin portal has saved the final results.
  final bool finalized;
  final int? participants;

  const LeaderboardEvent({
    required this.id,
    required String name,
    String description = '',
    this.icon = '🏆',
    this.type = 'seasonal',
    this.eligibility = 'all',
    this.scoring = 'points',
    this.questIds = const [],
    this.duration = 'custom',
    required this.startAt,
    required this.endAt,
    this.season = 1,
    this.autoRepeat = false,
    this.prizeEnabled = false,
    this.prizeTopN = 3,
    this.prizeKind = 'badge',
    this.prizeBadgeId,
    this.prizeRewardId,
    this.finalized = false,
    this.participants,
    this.ms = const {},
  })  : nameEn = name,
        descriptionEn = description;

  /// Null if the document is missing its dates.
  static LeaderboardEvent? fromFirestore(String id, Map<String, dynamic> d) {
    final start = (d['startAt'] as Timestamp?)?.toDate();
    final end = (d['endAt'] as Timestamp?)?.toDate();
    if (start == null || end == null) return null;
    return LeaderboardEvent(
      id: id,
      name: d['name'] as String? ?? 'Leaderboard',
      description: d['description'] as String? ?? '',
      icon: (d['icon'] as String?)?.isNotEmpty == true ? d['icon'] as String : '🏆',
      type: d['type'] as String? ?? 'seasonal',
      eligibility: d['eligibility'] as String? ?? 'all',
      scoring: d['scoring'] as String? ?? 'points',
      questIds: (d['questIds'] as List?)?.whereType<String>().toList() ?? const [],
      duration: d['duration'] as String? ?? 'custom',
      startAt: start,
      endAt: end,
      season: (d['season'] as num?)?.toInt() ?? 1,
      autoRepeat: d['autoRepeat'] == true,
      prizeEnabled: d['prizeEnabled'] == true,
      prizeTopN: (d['prizeTopN'] as num?)?.toInt() ?? 3,
      prizeKind: d['prizeKind'] == 'reward' ? 'reward' : 'badge',
      prizeBadgeId: d['prizeBadgeId'] as String?,
      prizeRewardId: d['prizeRewardId'] as String?,
      finalized: d['finalized'] == true,
      participants: (d['participants'] as num?)?.toInt(),
      ms: msOf(d),
    );
  }

  EventPhase phaseAt(DateTime now) {
    if (now.isBefore(startAt)) return EventPhase.upcoming;
    if (!now.isBefore(endAt)) return EventPhase.ended;
    return EventPhase.live;
  }

  bool isOpenTo({required bool isStudent}) {
    if (eligibility == 'student') return isStudent;
    if (eligibility == 'external') return !isStudent;
    return true;
  }

  bool get countsQuests => scoring == 'quests';

  /// 'points' or 'quests', for labels.
  String get unit => countsQuests ? 'quests' : 'pts';

  String get scoringText {
    switch (scoring) {
      case 'quests':
        return tr('Most quests completed during the event wins. Repeats count.', 'Pemain yang paling banyak menyelesaikan misi sepanjang acara menang. Misi yang diulang turut dikira.');
      case 'challenges':
        return tr('Only points from the selected challenges count.', 'Hanya mata daripada cabaran terpilih dikira.');
      default:
        return tr('Every point you earn from quests during the event counts.', 'Setiap mata yang anda peroleh daripada misi sepanjang acara dikira.');
    }
  }

  String get eligibilityText {
    switch (eligibility) {
      case 'student':
        return tr('Students only', 'Pelajar sahaja');
      case 'external':
        return tr('External users only', 'Pengguna luar sahaja');
      default:
        return tr('Open to everyone', 'Terbuka kepada semua');
    }
  }

  String get title => season > 1 ? tr('$name · Season $season', '$name · Musim $season') : name;
}

/// One player's row in an event's standings.
class EventStanding {
  final String userId;
  final String name;
  final String userType;
  final int score;
  final int quests;
  final int points;
  final int rank;
  final DateTime? reachedAt;

  const EventStanding({
    required this.userId,
    required this.name,
    required this.userType,
    required this.score,
    required this.quests,
    required this.points,
    required this.rank,
    this.reachedAt,
  });

  factory EventStanding.fromMap(Map<String, dynamic> m) {
    return EventStanding(
      userId: m['userId'] as String? ?? '',
      name: m['name'] as String? ?? tr('Explorer', 'Penjelajah'),
      userType: m['userType'] as String? ?? 'external',
      score: (m['score'] as num?)?.toInt() ?? 0,
      quests: (m['quests'] as num?)?.toInt() ?? 0,
      points: (m['points'] as num?)?.toInt() ?? 0,
      rank: (m['rank'] as num?)?.toInt() ?? 0,
      reachedAt: (m['reachedAt'] as Timestamp?)?.toDate(),
    );
  }
}

/// An event's standings (`leaderboardEventResults`), calculated by the
/// admin portal from completion records. [isFinal] once the event ended.
class EventResults {
  final bool isFinal;
  final DateTime? calculatedAt;
  final int participants;
  final List<EventStanding> rows;

  /// Prize winners: userId -> 'awarded' or 'alreadyHad'.
  final Map<String, String> prizes;

  const EventResults({
    required this.isFinal,
    this.calculatedAt,
    this.participants = 0,
    this.rows = const [],
    this.prizes = const {},
  });

  factory EventResults.fromFirestore(Map<String, dynamic> d) {
    final rows = (d['rows'] as List?) ?? const [];
    final prizes = (d['prizes'] as List?) ?? const [];
    return EventResults(
      isFinal: d['final'] == true,
      calculatedAt: (d['calculatedAt'] as Timestamp?)?.toDate(),
      participants: (d['participants'] as num?)?.toInt() ?? rows.length,
      rows: rows.whereType<Map>().map((m) => EventStanding.fromMap(Map<String, dynamic>.from(m))).toList(),
      prizes: {
        for (final p in prizes.whereType<Map>())
          if (p['userId'] is String) p['userId'] as String: p['status'] as String? ?? 'awarded',
      },
    );
  }

  EventStanding? rowFor(String userId) {
    for (final r in rows) {
      if (r.userId == userId) return r;
    }
    return null;
  }
}
