import 'dart:typed_data';

import 'campus_location.dart' show decodeBase64Image;
import 'localized_text.dart';

/// A badge definition, backed by its own Firestore `badges` collection --
/// created entirely by the admin (this app only ever reads them, same
/// pattern as CampusLocation/CampusQuest). Real, per-user unlocking is
/// evaluated automatically against actual quest progress (see
/// BadgesService.checkAndAwardBadges) -- not something a user manually
/// claims or something this app fabricates.
///
/// criteriaType covers every unlock condition shown in the reference
/// design:
///   'questCount'    -- total quests completed >= criteriaThreshold
///   'points'        -- total points >= criteriaThreshold
///   'level'         -- level >= criteriaThreshold
///   'specificQuest' -- the exact quest criteriaQuestId has been completed
///   'modeCount'     -- quests of criteriaMode ('gps'/'photo'/'explore')
///                      completed >= criteriaThreshold (used as a proxy
///                      for e.g. "photos taken", since individual photos
///                      are never saved -- see the photo-quest design)
///   'timeOfDay'     -- any quest completed at/after criteriaAfterHour,
///                      or at/before criteriaBeforeHour (24-hour clock)
///   'uniqueLocations'  -- different locations visited (quests completed
///                         there, or checkpoints visited) >= threshold
///   'specificLocation' -- a quest completed at criteriaLocationId
///   'categoryCount'    -- quests of criteriaCategory completed >= threshold
///   'streak'           -- quests completed on threshold days in a row
///   'badgeCount'       -- other badges earned >= threshold
///   'toursCompleted'   -- campus tours finished (tourProgress records
///                         with status 'completed') >= threshold
///
/// Badge Management (admin portal) also sets rarity, student-only,
/// secret, status, display order and the badge art -- kept exactly as
/// uploaded in badgeImages/{id} (animated GIF/WebP included), with a
/// still PNG thumbnail here for lists and the greyed-out locked look.
class CampusBadge {
  final String id;

  // The English as stored (use it for anything saved back) and the
  // Bahasa Melayu (translations.ms); the getters give the app's language.
  final String nameEn;
  final String descriptionEn;
  final Map<String, dynamic> ms;

  String get name => AppLanguage.pick(nameEn, ms['name']);
  String get description => AppLanguage.pick(descriptionEn, ms['description']);
  final String category; // 'exploration' | 'eco' | 'academic' | 'special'
  final String icon; // looked up in badge_theme.dart (badges without art)

  final String criteriaType;
  final int criteriaThreshold;
  final String? criteriaQuestId;
  final String? criteriaMode;
  final int? criteriaAfterHour;
  final int? criteriaBeforeHour;
  final String? criteriaCategory;
  final String? criteriaLocationId;

  final bool isActive;

  /// 'draft' | 'active' | 'inactive'. Only active badges can be earned;
  /// players keep badges they earned before one was deactivated.
  final String status;

  /// 'common' | 'rare' | 'epic' | 'legendary' -- the ring colour.
  final String rarity;
  final bool isStudentOnly;

  /// Shown as "???" until earned.
  final bool isSecret;
  final int? displayOrder;

  final bool hasImage;
  final String? imageThumb;
  final bool animated;

  const CampusBadge({
    required this.id,
    required String name,
    required String description,
    required this.category,
    required this.icon,
    required this.criteriaType,
    this.criteriaThreshold = 0,
    this.criteriaQuestId,
    this.criteriaMode,
    this.criteriaAfterHour,
    this.criteriaBeforeHour,
    this.criteriaCategory,
    this.criteriaLocationId,
    this.isActive = true,
    this.status = 'active',
    this.rarity = 'common',
    this.isStudentOnly = false,
    this.isSecret = false,
    this.displayOrder,
    this.hasImage = false,
    this.imageThumb,
    this.animated = false,
    this.ms = const {},
  })  : nameEn = name,
        descriptionEn = description;

  bool get isAvailable => status == 'active' && isActive;

  static final Map<String, Uint8List?> _thumbCache = {};

  /// Still PNG of the art (first frame for animated badges).
  Uint8List? get thumbBytes {
    final thumb = imageThumb;
    if (thumb == null || thumb.isEmpty) return null;
    return _thumbCache.putIfAbsent(thumb, () => decodeBase64Image(thumb));
  }

  factory CampusBadge.fromFirestore(String id, Map<String, dynamic> data) {
    final isActive = data['isActive'] as bool? ?? true;
    final rawStatus = data['status'] as String?;
    return CampusBadge(
      id: id,
      name: data['name'] as String? ?? '',
      description: data['description'] as String? ?? '',
      category: data['category'] as String? ?? 'exploration',
      icon: data['icon'] as String? ?? 'trophy',
      criteriaType: data['criteriaType'] as String? ?? 'questCount',
      criteriaThreshold: (data['criteriaThreshold'] as num?)?.toInt() ?? 0,
      criteriaQuestId: data['criteriaQuestId'] as String?,
      criteriaMode: data['criteriaMode'] as String?,
      criteriaAfterHour: (data['criteriaAfterHour'] as num?)?.toInt(),
      criteriaBeforeHour: (data['criteriaBeforeHour'] as num?)?.toInt(),
      criteriaCategory: data['criteriaCategory'] as String?,
      criteriaLocationId: data['criteriaLocationId'] as String?,
      isActive: isActive,
      status: const ['draft', 'active', 'inactive'].contains(rawStatus) ? rawStatus! : (isActive ? 'active' : 'inactive'),
      rarity: data['rarity'] as String? ?? 'common',
      isStudentOnly: data['isStudentOnly'] as bool? ?? false,
      isSecret: data['isSecret'] as bool? ?? false,
      displayOrder: (data['displayOrder'] as num?)?.toInt(),
      hasImage: data['hasImage'] as bool? ?? false,
      imageThumb: data['imageThumb'] as String?,
      animated: data['animated'] as bool? ?? false,
      ms: msOf(data),
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'name': nameEn,
      'description': descriptionEn,
      'category': category,
      'icon': icon,
      'criteriaType': criteriaType,
      'criteriaThreshold': criteriaThreshold,
      'criteriaQuestId': criteriaQuestId,
      'criteriaMode': criteriaMode,
      'criteriaAfterHour': criteriaAfterHour,
      'criteriaBeforeHour': criteriaBeforeHour,
      'isActive': isActive,
    };
  }
}
