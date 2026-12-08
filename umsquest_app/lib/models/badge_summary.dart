import 'campus_badge.dart';
import 'user_badge.dart';

/// One badge in a player's public summary: its id and how rare it is.
class SummaryBadge {
  const SummaryBadge({required this.id, required this.rarity});

  final String id;
  final String rarity;

  Map<String, dynamic> toMap() => {'id': id, 'rarity': rarity};

  static SummaryBadge? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    if (id is! String || id.isEmpty) return null;
    final rarity = raw['rarity'];
    return SummaryBadge(id: id, rarity: rarity is String && rarity.isNotEmpty ? rarity : 'common');
  }
}

/// The public part of a player's badge collection, kept on their own
/// `leaderboardEntries` document so the player popup can show it without
/// reading anyone's `userBadges` (DESIGN.md, "Player popup"). Written only
/// by the player's own app, whenever their badges change and once per
/// session (see BadgesService.publishBadgeSummary).
///
/// Firestore fields on the entry: `badgeCount`, `recentBadges` (up to four
/// `{id, rarity}`, newest first) and `badgeIds` (every earned badge,
/// newest first, for "View All"). Entries written before this existed
/// simply have none of them: zero badges.
class BadgeSummary {
  const BadgeSummary({this.count = 0, this.recent = const [], this.ids = const []});

  static const recentLimit = 4;

  final int count;
  final List<SummaryBadge> recent;
  final List<String> ids;

  /// From the player's own earned badges. Badges the admin has since
  /// deleted are left out; [definitions] is every badge, any status.
  factory BadgeSummary.of(List<UserBadge> earned, List<CampusBadge> definitions) {
    final byId = {for (final badge in definitions) badge.id: badge};
    final known = earned.where((b) => byId.containsKey(b.badgeId)).toList()
      ..sort((a, b) => b.earnedAt.compareTo(a.earnedAt));
    final ids = <String>[];
    for (final badge in known) {
      if (!ids.contains(badge.badgeId)) ids.add(badge.badgeId);
    }
    return BadgeSummary(
      count: ids.length,
      recent: [
        for (final id in ids.take(recentLimit)) SummaryBadge(id: id, rarity: byId[id]!.rarity),
      ],
      ids: ids,
    );
  }

  factory BadgeSummary.fromEntry(Map<String, dynamic> data) {
    final recent = data['recentBadges'];
    final ids = data['badgeIds'];
    return BadgeSummary(
      count: (data['badgeCount'] as num?)?.toInt() ?? 0,
      recent: recent is List ? recent.map(SummaryBadge.fromMap).whereType<SummaryBadge>().take(recentLimit).toList() : const [],
      ids: ids is List ? ids.whereType<String>().toList() : const [],
    );
  }

  /// The entry fields [toEntryFields] writes (removed for a private
  /// player, LeaderboardEntry.isPrivate).
  static const entryFieldNames = ['badgeCount', 'recentBadges', 'badgeIds'];

  Map<String, dynamic> toEntryFields() => {
        'badgeCount': count,
        'recentBadges': [for (final badge in recent) badge.toMap()],
        'badgeIds': ids,
      };
}
