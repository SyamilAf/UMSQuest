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

  Map<String, dynamic> toFirestoreMap() {
    return {
      'name': name,
      'pointsThreshold': pointsThreshold,
      'isActive': isActive,
    };
  }
}
