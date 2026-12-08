import 'dart:typed_data';
import 'dart:ui' show Color;

import 'campus_location.dart' show decodeBase64Image;
import 'localized_text.dart';

/// A reward from the `rewards` collection, created in the admin portal's
/// Reward Management. Claiming one spends points from the player's single
/// points balance: Available = total points - points paid for claimed
/// rewards (see UserReward.pointsSpent). Total points themselves never go
/// down, since they drive level, titles and badges.
///
/// rewardType decides what the player gets and how it's used:
///   certificate       a certificate with the player's name (view/download)
///   profile_frame     a frame around the profile photo (equip/unequip)
///   challenge_access  unlocks reward-only quests
///   memory_album      an album for photo challenge photos
///   app_theme         new app colours
///
/// Rewards from before Reward Management have no rewardType; it comes from
/// their old `icon` instead, so they keep working.
class CampusReward {
  final String id;

  // The English as stored (use it for anything saved back) and the
  // Bahasa Melayu (translations.ms); the getters give the app's language.
  final String nameEn;
  final String descriptionEn;
  final Map<String, dynamic> ms;

  String get name => AppLanguage.pick(nameEn, ms['name']);
  String get description => AppLanguage.pick(descriptionEn, ms['description']);

  /// Old subtitle field (e.g. "Downloadable"); the portal keeps it set to
  /// the type's label.
  final String type;
  final int pointsCost;

  /// Old icon key, see reward_theme.dart.
  final String icon;

  /// Only student accounts see and claim it. Paid from the same balance.
  final bool isStudentOnly;
  final bool isActive;

  final String rewardType;

  /// 'draft' | 'active' | 'inactive'. Only active rewards are in the
  /// catalogue; players who claimed one keep it whatever its status.
  final String status;

  /// Catalogue position, lowest first (null for old rewards).
  final int? displayOrder;

  /// Reward image thumbnail, else the certificate/frame thumbnail.
  final String? imageThumb;
  final String? assetThumb;

  /// The certificate design or frame PNG is in rewardAssets/{id}.
  final bool hasAsset;

  /// Settings for the reward type, as saved by the portal.
  final Map<String, dynamic> config;

  const CampusReward({
    required this.id,
    required String name,
    required String description,
    required this.type,
    required this.pointsCost,
    required this.icon,
    this.isStudentOnly = false,
    this.isActive = true,
    this.rewardType = 'certificate',
    this.status = 'active',
    this.displayOrder,
    this.imageThumb,
    this.assetThumb,
    this.hasAsset = false,
    this.config = const {},
    this.ms = const {},
  })  : nameEn = name,
        descriptionEn = description;

  static const _typeByIcon = {
    'certificate': 'certificate',
    'frame': 'profile_frame',
    'access': 'challenge_access',
    'album': 'memory_album',
    'theme': 'app_theme',
  };

  static const _iconByType = {
    'certificate': 'certificate',
    'profile_frame': 'frame',
    'challenge_access': 'access',
    'memory_album': 'album',
    'app_theme': 'theme',
  };

  bool get isAvailable => status == 'active' && isActive;

  /// Short label for the type, shown under the name.
  String get typeLabel {
    switch (rewardType) {
      case 'profile_frame':
        return tr('Profile Frame', 'Bingkai Profil');
      case 'challenge_access':
        return tr('Challenge Access', 'Akses Cabaran');
      case 'memory_album':
        return tr('Memory Album', 'Album Kenangan');
      case 'app_theme':
        return tr('App Theme', 'Tema Aplikasi');
      default:
        return tr('Certificate', 'Sijil');
    }
  }

  // Thumbnails are decoded once, so list rebuilds stay cheap.
  static final Map<String, Uint8List?> _thumbCache = {};

  Uint8List? get thumbBytes {
    final thumb = (imageThumb?.isNotEmpty ?? false) ? imageThumb : assetThumb;
    if (thumb == null || thumb.isEmpty) return null;
    return _thumbCache.putIfAbsent(thumb, () => decodeBase64Image(thumb));
  }

  /// The thumbnail is the frame itself (transparent PNG), not a photo.
  bool get thumbIsFrame => rewardType == 'profile_frame' && !(imageThumb?.isNotEmpty ?? false);

  double _num(String key, double fallback) => (config[key] as num?)?.toDouble() ?? fallback;

  CertificateLayout get certificateLayout => CertificateLayout(
        nameX: _num('nameX', 0.5),
        nameY: _num('nameY', 0.5),
        nameSize: _num('nameSize', 0.05),
        nameColor: parseHexColor(config['nameColor'] as String?, const Color(0xFF1F2937)),
        serif: (config['nameFont'] as String? ?? 'serif') == 'serif',
        nameBold: config['nameBold'] as bool? ?? true,
        showDate: config['showDate'] as bool? ?? true,
        dateX: _num('dateX', 0.5),
        dateY: _num('dateY', 0.68),
        dateSize: _num('dateSize', 0.022),
        dateColor: parseHexColor(config['dateColor'] as String?, const Color(0xFF374151)),
      );

  /// Profile frame: size of the photo inside the frame (0.5-1).
  double get framePhotoScale => _num('photoScale', 0.78).clamp(0.5, 1.0).toDouble();

  factory CampusReward.fromFirestore(String id, Map<String, dynamic> data) {
    final icon = data['icon'] as String? ?? 'certificate';
    final rawType = data['rewardType'] as String?;
    final rewardType = _iconByType.containsKey(rawType) ? rawType! : (_typeByIcon[icon] ?? 'certificate');
    final isActive = data['isActive'] as bool? ?? true;
    final rawStatus = data['status'] as String?;
    return CampusReward(
      id: id,
      name: data['name'] as String? ?? '',
      description: data['description'] as String? ?? '',
      type: data['type'] as String? ?? '',
      pointsCost: (data['pointsCost'] as num?)?.toInt() ?? 0,
      icon: _iconByType[rewardType] ?? icon,
      isStudentOnly: data['isStudentOnly'] as bool? ?? false,
      isActive: isActive,
      rewardType: rewardType,
      status: const ['draft', 'active', 'inactive'].contains(rawStatus) ? rawStatus! : (isActive ? 'active' : 'inactive'),
      displayOrder: (data['displayOrder'] as num?)?.toInt(),
      imageThumb: data['imageThumb'] as String?,
      assetThumb: data['assetThumb'] as String?,
      hasAsset: data['hasAsset'] as bool? ?? false,
      config: data['config'] is Map ? Map<String, dynamic>.from(data['config'] as Map) : const {},
      ms: msOf(data),
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'name': nameEn,
      'description': descriptionEn,
      'type': type,
      'pointsCost': pointsCost,
      'icon': icon,
      'isStudentOnly': isStudentOnly,
      'isActive': isActive,
    };
  }
}

/// Where the player's name (and the claim date) go on a certificate.
/// Positions are fractions of the design (text centred on the point);
/// sizes are fractions of its width -- the same numbers the admin portal
/// uses, so the app draws exactly what the admin placed.
class CertificateLayout {
  final double nameX;
  final double nameY;
  final double nameSize;
  final Color nameColor;
  final bool serif;
  final bool nameBold;
  final bool showDate;
  final double dateX;
  final double dateY;
  final double dateSize;
  final Color dateColor;

  const CertificateLayout({
    required this.nameX,
    required this.nameY,
    required this.nameSize,
    required this.nameColor,
    required this.serif,
    required this.nameBold,
    required this.showDate,
    required this.dateX,
    required this.dateY,
    required this.dateSize,
    required this.dateColor,
  });
}

/// '#1f2937' -> Color. Falls back when the value isn't a 6-digit hex colour.
Color parseHexColor(String? hex, Color fallback) {
  if (hex == null || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(hex)) return fallback;
  return Color(int.parse(hex.substring(1), radix: 16) | 0xFF000000);
}
