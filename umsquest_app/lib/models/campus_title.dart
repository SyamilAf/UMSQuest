/// A named title unlocked at a points threshold, backed by its own
/// Firestore `titles` collection -- created entirely by the admin, same
/// pattern as CampusBadge. A user's "current title" is the highest-
/// threshold title they've reached; if they haven't reached any yet, the
/// UI falls back to a generic "Level {N} Explorer" label computed from
/// their level instead (see RewardsScreen).
class CampusTitle {
  final String id;
  final String name;
  final int pointsThreshold;
  final bool isActive;

  const CampusTitle({
    required this.id,
    required this.name,
    required this.pointsThreshold,
    this.isActive = true,
  });

  factory CampusTitle.fromFirestore(String id, Map<String, dynamic> data) {
    return CampusTitle(
      id: id,
      name: data['name'] as String? ?? '',
      pointsThreshold: (data['pointsThreshold'] as num?)?.toInt() ?? 0,
      isActive: data['isActive'] as bool? ?? true,
    );
  }

  /// The highest title [points] has reached, or null when none yet.
  static CampusTitle? reachedBy(List<CampusTitle> titles, int points) {
    CampusTitle? best;
    for (final title in titles) {
      if (points >= title.pointsThreshold && (best == null || title.pointsThreshold > best.pointsThreshold)) best = title;
    }
    return best;
  }

  /// The title to show for a player with [points]: their highest earned
  /// title, or "Explorer" before they've earned one. The level is shown
  /// beside it separately, never folded into the name.
  static String nameFor(List<CampusTitle> titles, int points) => reachedBy(titles, points)?.name ?? 'Explorer';

  Map<String, dynamic> toFirestoreMap() {
    return {
      'name': name,
      'pointsThreshold': pointsThreshold,
      'isActive': isActive,
    };
  }
}
