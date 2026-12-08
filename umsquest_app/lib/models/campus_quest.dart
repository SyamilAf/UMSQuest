import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'campus_location.dart' show decodeBase64Image;
import 'localized_text.dart';
import 'quest_quiz.dart';

/// A single visitable step within an "explore" mode quest (e.g. the
/// checkpoints along the Eco Trail Challenge). Kept as a plain sub-object
/// on the quest document rather than its own collection, since checkpoints
/// only ever make sense in the context of their parent quest.
///
/// isCompleted is the admin's template-level flag only -- the REAL,
/// per-user completion state comes from QuestProgress.completedCheckpointIds
/// (see applyUserProgress in quest_progress_service.dart), same principle
/// as CampusQuest.state.
class QuestCheckpoint {
  final String id;

  /// The English name (saved back as it is) and its Bahasa Melayu, if any.
  final String nameEn;
  final String? nameMs;

  /// The name in the app's language (see AppLanguage).
  String get name => AppLanguage.pick(nameEn, nameMs);

  final double latitude;
  final double longitude;
  final bool isCompleted;

  /// Set when the admin picked this checkpoint from Location Management.
  final String? locationId;

  const QuestCheckpoint({
    required this.id,
    required String name,
    required this.latitude,
    required this.longitude,
    this.isCompleted = false,
    this.locationId,
    this.nameMs,
  }) : nameEn = name;

  QuestCheckpoint copyWith({bool? isCompleted}) {
    return QuestCheckpoint(
      id: id,
      name: nameEn,
      nameMs: nameMs,
      latitude: latitude,
      longitude: longitude,
      isCompleted: isCompleted ?? this.isCompleted,
      locationId: locationId,
    );
  }

  /// [ms]: this checkpoint's item from translations.ms.checkpoints, if any.
  factory QuestCheckpoint.fromMap(Map<String, dynamic> map, {Map<String, dynamic>? ms}) {
    return QuestCheckpoint(
      id: map['id'] as String? ?? '',
      name: map['name'] as String? ?? '',
      nameMs: ms == null ? null : msText(ms, 'name'),
      latitude: (map['latitude'] as num?)?.toDouble() ?? 0,
      longitude: (map['longitude'] as num?)?.toDouble() ?? 0,
      isCompleted: map['isCompleted'] as bool? ?? false,
      locationId: map['locationId'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': nameEn,
      'latitude': latitude,
      'longitude': longitude,
      'isCompleted': isCompleted,
      if (locationId != null) 'locationId': locationId,
    };
  }
}

/// A quest on the UMS campus map, backed by its own Firestore `quests`
/// collection. Created and edited in the admin portal's Quest Management --
/// the mobile app only ever reads this data, never writes it.
///
/// Fields added by Quest Management (status, category, instructions, cover
/// photo, availability dates, attempts, time limit, GPS radius, photo
/// requirements, checkpoint rules, rulesVersion) are all optional here, so
/// quests created before the portal existed still load exactly as before.
class CampusQuest {
  final String id;

  // The English texts, exactly as stored (use these for anything saved
  // back to Firestore). The getters below give the app's language.
  final String nameEn;
  final String descriptionEn;
  final String locationNameEn;
  final String instructionsEn;
  final String photoRequirementsEn;

  /// The quest's Bahasa Melayu (translations.ms). Checkpoint and quiz
  /// Malay is applied to those items when the quest is read.
  final Map<String, dynamic> ms;

  String get name => AppLanguage.pick(nameEn, ms['name']);
  String get description => AppLanguage.pick(descriptionEn, ms['description']);

  /// Display label for where this quest happens, e.g. "Pantai UMS" or
  /// "Eco Trail, UMS" -- shown directly in the UI.
  String get locationName => AppLanguage.pick(locationNameEn, ms['locationName']);

  /// Step-by-step "how to complete" text.
  String get instructions => AppLanguage.pick(instructionsEn, ms['instructions']);

  /// Photo challenge: what the photo should show.
  String get photoRequirements => AppLanguage.pick(photoRequirementsEn, ms['photoRequirements']);

  final double latitude;
  final double longitude;

  /// The location document this quest belongs to (Location Management).
  final String? locationId;

  /// The underlying interaction type: 'gps' (check in at a point), 'photo'
  /// (submit a photo), 'explore' (visit a series of checkpoints) or 'quiz'.
  final String mode;

  /// How often this quest can be completed: 'daily' (again every day),
  /// 'weekly' (again every week) or 'special' (once).
  final String frequency;

  /// 'easy', 'medium', or 'hard' -- shown as a colored pill.
  final String difficulty;

  /// Per-user display state: 'locked', 'available', or 'completed'.
  /// Starts as the admin value and is replaced with the player's real state
  /// by applyUserProgress.
  final String state;

  final int xpReward;
  final int points;
  final int estimatedMinutes;

  /// Name of the badge awarded on completion, if any.
  final String? badgeName;

  /// Only meaningful for 'explore' mode quests; empty for other modes.
  final List<QuestCheckpoint> checkpoints;

  /// Which themed banner/icon to use when there's no cover photo
  /// (beach/library/forest/mosque). Derived from [category] for quests made
  /// in the admin portal.
  final String theme;

  /// Admin-set: true if this quest is exclusively for student accounts.
  /// External users never see these quests at all. Points earned from a
  /// student-only quest count toward BOTH totalPoints AND studentPoints
  /// (see UserStats) -- counted twice for different purposes, never
  /// double-awarded.
  final bool isStudentOnly;

  final bool isActive;

  // ---- Quest Management fields ---------------------------------------

  /// 'active' (published), 'draft' or 'inactive'.
  final String status;

  /// nature, culture, education, landmark, sports, food, eco.
  final String? category;

  final String? coverThumb;
  final bool hasCoverImage;

  /// Optional availability window.
  final DateTime? startAt;
  final DateTime? endAt;

  /// Max number of completions per player (null = unlimited for repeating
  /// quests). For quizzes: tries per round (per day/week, or in total for a
  /// one-time quiz).
  final int? maxAttempts;

  /// Exploration: minutes allowed from the first checkpoint to the last.
  /// Quiz: minutes allowed to answer all the questions.
  final int? timeLimitMinutes;

  /// How close (metres) players must be to check in. Default 100.
  final double gpsRadiusMeters;

  /// Exploration: how many checkpoints complete the quest (null = all).
  final int? requiredCheckpoints;

  /// Exploration: checkpoints must be visited in order.
  final bool orderedCheckpoints;

  /// Bumped by the admin portal whenever points or rules change; recorded
  /// on each completion.
  final int rulesVersion;

  /// Quiz quests: questions, passing score and shuffle setting.
  final QuestQuiz? quiz;

  /// Quiz quests: must be answered at the quest's location.
  final bool requireLocation;

  /// Set when a Challenge Access reward unlocks this quest: players who
  /// haven't claimed that reward see it locked.
  final String? requiresRewardId;

  const CampusQuest({
    required this.id,
    required String name,
    required String description,
    required this.latitude,
    required this.longitude,
    required String locationName,
    required this.mode,
    required this.frequency,
    required this.difficulty,
    required this.state,
    required this.theme,
    this.xpReward = 0,
    this.points = 0,
    this.estimatedMinutes = 10,
    this.badgeName,
    this.checkpoints = const [],
    this.isStudentOnly = false,
    this.isActive = true,
    this.locationId,
    this.status = 'active',
    this.category,
    String instructions = '',
    this.coverThumb,
    this.hasCoverImage = false,
    this.startAt,
    this.endAt,
    this.maxAttempts,
    this.timeLimitMinutes,
    this.gpsRadiusMeters = 100,
    String photoRequirements = '',
    this.requiredCheckpoints,
    this.orderedCheckpoints = false,
    this.rulesVersion = 1,
    this.quiz,
    this.requireLocation = false,
    this.requiresRewardId,
    this.ms = const {},
  })  : nameEn = name,
        descriptionEn = description,
        locationNameEn = locationName,
        instructionsEn = instructions,
        photoRequirementsEn = photoRequirements;

  // The Mapbox `point` getter lives in lib/map/mapbox_points.dart
  // (mobile-only), so this model stays free of Mapbox for the web build.

  /// Quizzes playable from anywhere have no map position.
  bool get hasMapPosition => !(latitude == 0 && longitude == 0);

  int get completedCheckpointCount => checkpoints.where((c) => c.isCompleted).length;

  /// How many checkpoints finish an exploration quest.
  int get requiredCheckpointCount {
    final count = requiredCheckpoints;
    if (count == null || count <= 0 || count > checkpoints.length) return checkpoints.length;
    return count;
  }

  bool get repeats => frequency == 'daily' || frequency == 'weekly';

  bool get isQuiz => mode == 'quiz';

  /// Reward-only quest the player hasn't unlocked yet.
  bool isRewardLocked(Set<String> claimedRewardIds) =>
      requiresRewardId != null && !claimedRewardIds.contains(requiresRewardId);

  /// A quiz answered at the quest's place (needs a GPS check first).
  bool get quizNeedsLocation => isQuiz && requireLocation && hasMapPosition;

  /// Published in the admin portal. Quests from before the portal have no
  /// status, so isActive decides for them.
  bool get isPublished => status == 'active' && isActive;

  bool isScheduled([DateTime? now]) => startAt != null && (now ?? DateTime.now()).isBefore(startAt!);
  bool hasEnded([DateTime? now]) => endAt != null && (now ?? DateTime.now()).isAfter(endAt!);

  /// Open for players to complete right now.
  bool isOpen([DateTime? now]) => isPublished && !isScheduled(now) && !hasEnded(now);

  // Decoded once per photo, so list cards don't decode on every rebuild.
  static final Map<String, Uint8List?> _thumbCache = {};

  Uint8List? get coverThumbBytes {
    final thumb = coverThumb;
    if (thumb == null || thumb.isEmpty) return null;
    return _thumbCache.putIfAbsent(thumb, () => decodeBase64Image(thumb));
  }

  CampusQuest copyWith({String? state, List<QuestCheckpoint>? checkpoints}) {
    return CampusQuest(
      id: id,
      name: nameEn,
      description: descriptionEn,
      latitude: latitude,
      longitude: longitude,
      locationName: locationNameEn,
      mode: mode,
      frequency: frequency,
      difficulty: difficulty,
      state: state ?? this.state,
      theme: theme,
      xpReward: xpReward,
      points: points,
      estimatedMinutes: estimatedMinutes,
      badgeName: badgeName,
      checkpoints: checkpoints ?? this.checkpoints,
      isStudentOnly: isStudentOnly,
      isActive: isActive,
      locationId: locationId,
      status: status,
      category: category,
      instructions: instructionsEn,
      coverThumb: coverThumb,
      hasCoverImage: hasCoverImage,
      startAt: startAt,
      endAt: endAt,
      maxAttempts: maxAttempts,
      timeLimitMinutes: timeLimitMinutes,
      gpsRadiusMeters: gpsRadiusMeters,
      photoRequirements: photoRequirementsEn,
      requiredCheckpoints: requiredCheckpoints,
      orderedCheckpoints: orderedCheckpoints,
      rulesVersion: rulesVersion,
      quiz: quiz,
      requireLocation: requireLocation,
      requiresRewardId: requiresRewardId,
      ms: ms,
    );
  }

  /// Banner theme for quests made in the admin portal (by category).
  static String themeForCategory(String? category) {
    switch (category) {
      case 'culture':
      case 'landmark':
        return 'mosque';
      case 'education':
        return 'library';
      case 'sports':
      case 'food':
        return 'beach';
      case 'nature':
      case 'eco':
      default:
        return 'forest';
    }
  }

  static DateTime? _date(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }

  factory CampusQuest.fromFirestore(String id, Map<String, dynamic> data) {
    final isActive = data['isActive'] as bool? ?? true;
    final rawStatus = data['status'] as String?;
    final category = data['category'] as String?;
    final ms = msOf(data);
    final checkpointsMs = msById(ms['checkpoints']);
    return CampusQuest(
      id: id,
      name: data['name'] as String? ?? '',
      description: data['description'] as String? ?? '',
      latitude: (data['latitude'] as num?)?.toDouble() ?? 0,
      longitude: (data['longitude'] as num?)?.toDouble() ?? 0,
      locationName: data['locationName'] as String? ?? '',
      locationId: data['locationId'] as String?,
      mode: data['mode'] as String? ?? 'explore',
      frequency: data['frequency'] as String? ?? 'daily',
      difficulty: data['difficulty'] as String? ?? 'easy',
      state: data['state'] as String? ?? 'available',
      theme: data['theme'] as String? ?? themeForCategory(category),
      xpReward: (data['xpReward'] as num?)?.toInt() ?? 0,
      points: (data['points'] as num?)?.toInt() ?? 0,
      estimatedMinutes: (data['estimatedMinutes'] as num?)?.toInt() ?? 10,
      badgeName: data['badgeName'] as String?,
      checkpoints: (data['checkpoints'] as List<dynamic>?)
              ?.map((c) {
                final map = Map<String, dynamic>.from(c as Map);
                return QuestCheckpoint.fromMap(map, ms: checkpointsMs[map['id']]);
              })
              .toList() ??
          const [],
      isStudentOnly: data['isStudentOnly'] as bool? ?? false,
      isActive: isActive,
      status: const ['active', 'draft', 'inactive'].contains(rawStatus)
          ? rawStatus!
          : (isActive ? 'active' : 'inactive'),
      category: category,
      instructions: data['instructions'] as String? ?? '',
      coverThumb: data['coverThumb'] as String?,
      hasCoverImage: data['hasCoverImage'] as bool? ?? false,
      startAt: _date(data['startAt']),
      endAt: _date(data['endAt']),
      maxAttempts: (data['maxAttempts'] as num?)?.toInt(),
      timeLimitMinutes: (data['timeLimitMinutes'] as num?)?.toInt(),
      gpsRadiusMeters: (data['gpsRadiusMeters'] as num?)?.toDouble() ?? 100,
      photoRequirements: data['photoRequirements'] as String? ?? '',
      requiredCheckpoints: (data['requiredCheckpoints'] as num?)?.toInt(),
      orderedCheckpoints: data['orderedCheckpoints'] as bool? ?? false,
      rulesVersion: (data['rulesVersion'] as num?)?.toInt() ?? 1,
      quiz: QuestQuiz.fromData(data['quiz'], ms: ms['quiz']),
      requireLocation: data['requireLocation'] as bool? ?? true,
      requiresRewardId: data['requiresRewardId'] as String?,
      ms: ms,
    );
  }

  /// This quest as a Firestore map (the admin portal is what normally writes quests).
  Map<String, dynamic> toFirestoreMap() {
    return {
      'name': nameEn,
      'description': descriptionEn,
      'latitude': latitude,
      'longitude': longitude,
      'locationName': locationNameEn,
      'mode': mode,
      'frequency': frequency,
      'difficulty': difficulty,
      'state': state,
      'theme': theme,
      'xpReward': xpReward,
      'points': points,
      'estimatedMinutes': estimatedMinutes,
      'badgeName': badgeName,
      'checkpoints': checkpoints.map((c) => c.toMap()).toList(),
      'isStudentOnly': isStudentOnly,
      'isActive': isActive,
    };
  }
}
