import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'localized_text.dart';

/// A landmark/building on the UMS campus map, backed by Firestore's
/// `locations` collection. Quests are a separate model/collection
/// (see CampusQuest) -- this class only covers points of interest
/// (mosque, library, chancellery, etc.).
///
/// Every location is created and edited in the admin web portal (Location
/// Management). Fields added there -- category, full description, address,
/// opening hours, tags, status, cover photo -- are all optional here, so
/// documents created before the portal existed still load fine.
///
/// The cover photo is stored in two sizes:
///   - coverThumb: a small base64 JPEG right on this document (used
///     immediately, no extra download)
///   - locationImages/{id}.image: the full-size photo, fetched only when the
///     info card is opened (see LocationsService.fetchCoverImage).
/// Up to 12 more photos can sit in the location's gallery (LocationPhoto).
class CampusLocation {
  final String id;

  // The English texts, exactly as stored (use these for anything saved or
  // matched, e.g. the "Bike Rental" tag). The getters below give the
  // app's language.
  final String nameEn;
  final String descriptionEn;
  final String fullDescriptionEn;
  final String addressEn;
  final String openingHoursEn;
  final List<String> tagsEn;

  /// The location's Bahasa Melayu (translations.ms). Its tags line up with
  /// the English tags by position.
  final Map<String, dynamic> ms;

  String get name => AppLanguage.pick(nameEn, ms['name']);

  /// The short description (one or two sentences) shown on the map card.
  String get description => AppLanguage.pick(descriptionEn, ms['description']);
  String get fullDescription => AppLanguage.pick(fullDescriptionEn, ms['fullDescription']);
  String get address => AppLanguage.pick(addressEn, ms['address']);
  String get openingHours => AppLanguage.pick(openingHoursEn, ms['openingHours']);

  /// The tags to show, in the app's language.
  List<String> get tags {
    final malay = ms['tags'];
    if (!AppLanguage.isMalay || malay is! List) return tagsEn;
    return [for (var i = 0; i < tagsEn.length; i++) AppLanguage.pick(tagsEn[i], i < malay.length ? malay[i] : null)];
  }

  final double latitude;
  final double longitude;
  final String type;

  /// One of the portal's category keys: landmark, cultural, academic,
  /// museum, nature, sports, dining, facilities. Older documents used
  /// 'exploration', which is treated as 'landmark'.
  final String category;

  /// 'active', 'draft' or 'inactive'. Only active locations reach players.
  final String status;
  final bool isActive;
  final String? coverThumb;
  final bool hasCoverImage;

  /// How many extra gallery photos the location has (see LocationPhoto).
  /// 0 means the app doesn't need to look for any.
  final int galleryCount;

  const CampusLocation({
    required this.id,
    required String name,
    required String description,
    required this.latitude,
    required this.longitude,
    required this.type,
    required this.category,
    String fullDescription = '',
    String address = '',
    String openingHours = '',
    List<String> tags = const [],
    this.status = 'active',
    this.isActive = true,
    this.coverThumb,
    this.hasCoverImage = false,
    this.galleryCount = 0,
    this.ms = const {},
  })  : nameEn = name,
        descriptionEn = description,
        fullDescriptionEn = fullDescription,
        addressEn = address,
        openingHoursEn = openingHours,
        tagsEn = tags;

  // The Mapbox `point` getter lives in lib/map/mapbox_points.dart
  // (mobile-only), so this model stays free of Mapbox for the web build.

  /// Shown to players only when published in the portal. Documents from
  /// before the portal have no status, so isActive decides for them.
  bool get isVisibleToPlayers => status == 'active' && isActive;

  /// Decoded thumbnail bytes, or null when there's no photo.
  Uint8List? get coverThumbBytes => decodeBase64Image(coverThumb);

  LocationCategory get categoryInfo => LocationCategory.of(category);

  factory CampusLocation.fromFirestore(String id, Map<String, dynamic> data) {
    final isActive = data['isActive'] as bool? ?? true;
    final rawStatus = data['status'] as String?;
    final status = const ['active', 'draft', 'inactive'].contains(rawStatus)
        ? rawStatus!
        : (isActive ? 'active' : 'inactive');

    return CampusLocation(
      id: id,
      name: data['name'] as String? ?? '',
      description: data['description'] as String? ?? '',
      fullDescription: data['fullDescription'] as String? ?? '',
      latitude: (data['latitude'] as num?)?.toDouble() ?? 0,
      longitude: (data['longitude'] as num?)?.toDouble() ?? 0,
      type: data['type'] as String? ?? 'landmark',
      category: data['category'] as String? ?? 'landmark',
      address: data['address'] as String? ?? '',
      openingHours: data['openingHours'] as String? ?? '',
      tags: (data['tags'] as List<dynamic>?)?.whereType<String>().toList() ?? const [],
      status: status,
      isActive: isActive,
      coverThumb: data['coverThumb'] as String?,
      hasCoverImage: data['hasCoverImage'] as bool? ?? false,
      galleryCount: (data['galleryCount'] as num?)?.toInt() ?? 0,
      ms: msOf(data),
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'name': nameEn,
      'description': descriptionEn,
      'fullDescription': fullDescriptionEn,
      'latitude': latitude,
      'longitude': longitude,
      'type': type,
      'category': category,
      'address': addressEn,
      'openingHours': openingHoursEn,
      'tags': tagsEn,
      'status': status,
      'isActive': isActive,
      'hasCoverImage': hasCoverImage,
      'galleryCount': galleryCount,
    };
  }
}

/// Display label + icon for each category key used by the admin portal.
class LocationCategory {
  final String key;
  final String labelEn;
  final String labelMs;
  final IconData icon;

  /// The name in the app's language.
  String get label => tr(labelEn, labelMs);

  const LocationCategory(this.key, this.labelEn, this.labelMs, this.icon);

  static const all = [
    LocationCategory('landmark', 'Landmark', 'Mercu Tanda', Icons.account_balance),
    LocationCategory('cultural', 'Religious & Cultural', 'Keagamaan & Budaya', Icons.mosque),
    LocationCategory('academic', 'Academic & Administrative', 'Akademik & Pentadbiran', Icons.school),
    LocationCategory('museum', 'Museum & Education', 'Muzium & Pendidikan', Icons.museum),
    LocationCategory('nature', 'Nature & Outdoor', 'Alam Semula Jadi & Luar', Icons.park),
    LocationCategory('sports', 'Sports & Recreation', 'Sukan & Rekreasi', Icons.sports_soccer),
    LocationCategory('dining', 'Food & Dining', 'Makanan & Minuman', Icons.restaurant),
    LocationCategory('facilities', 'Facilities & Services', 'Kemudahan & Perkhidmatan', Icons.business),
  ];

  static LocationCategory of(String key) =>
      all.firstWhere((c) => c.key == key, orElse: () => all.first);
}

/// The portal stores photos as base64 JPEG (optionally with a data: prefix).
Uint8List? decodeBase64Image(String? value) {
  if (value == null || value.isEmpty) return null;
  try {
    final comma = value.indexOf(',');
    return base64Decode(value.startsWith('data:') && comma != -1 ? value.substring(comma + 1) : value);
  } catch (_) {
    return null;
  }
}
