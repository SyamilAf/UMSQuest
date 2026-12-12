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

  /// When [openingHoursEn] applies, e.g. "Semester": set only when there are
  /// [extraHoursEn] too.
  final String openingHoursLabelEn;

  /// Hours at other times of the year (semester break, public holidays...).
  final List<LocationHours> extraHoursEn;

  /// Closed until further notice (renovation, construction...). The place
  /// stays on the map, marked closed, and tours leave it out.
  final bool temporarilyClosed;

  /// Why it's closed, in English ('' when the admin gave no reason).
  final String closureNoteEn;

  /// Why it's closed, in the app's language.
  String get closureNote => AppLanguage.pick(closureNoteEn, ms['closureNote']);

  /// The day it opens again by itself (a date only, campus calendar), or
  /// null: closed until an admin switches it off.
  final DateTime? reopensOn;

  /// The moment it opens again: midnight starting [reopensOn], campus time.
  DateTime? get reopensAt {
    final day = reopensOn;
    return day == null ? null : DateTime.utc(day.year, day.month, day.day).subtract(const Duration(hours: 8));
  }

  /// Closed for now at [instant] (before its reopening day, if it has one).
  bool isClosedAt(DateTime instant) {
    final reopens = reopensAt;
    return temporarilyClosed && (reopens == null || instant.isBefore(reopens));
  }

  /// Closed for now at this moment: marked closed on the map and its card.
  bool get isClosedNow => isClosedAt(DateTime.now());

  /// "2027-03-01" from the portal, as a date; null for anything else.
  static DateTime? parseDay(Object? value) {
    final match = value is String ? RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value.trim()) : null;
    if (match == null) return null;
    final (y, m, d) = (int.parse(match[1]!), int.parse(match[2]!), int.parse(match[3]!));
    if (m < 1 || m > 12 || d < 1 || d > 31) return null;
    return DateTime(y, m, d);
  }
  final List<String> tagsEn;

  /// The location's Bahasa Melayu (translations.ms). Its tags line up with
  /// the English tags by position.
  final Map<String, dynamic> ms;

  String get name => AppLanguage.pick(nameEn, ms['name']);

  /// The short description (one or two sentences) shown on the map card.
  String get description => AppLanguage.pick(descriptionEn, ms['description']);
  String get fullDescription => AppLanguage.pick(fullDescriptionEn, ms['fullDescription']);
  String get address => AppLanguage.pick(addressEn, ms['address']);

  /// Every line of opening hours, in the app's language: the usual hours
  /// (with no label when they're the only ones), then the extra ones. The
  /// app can't tell which applies today, so it always shows them all.
  List<LocationHours> get hoursLines {
    final malay = msById(ms['extraHours']);
    return [
      if (openingHoursEn.trim().isNotEmpty)
        LocationHours(
          id: '',
          label: extraHoursEn.isEmpty ? '' : AppLanguage.pick(openingHoursLabelEn, ms['openingHoursLabel']),
          hours: AppLanguage.pick(openingHoursEn, ms['openingHours']),
        ),
      for (final h in extraHoursEn)
        LocationHours(
          id: h.id,
          label: AppLanguage.pick(h.label, malay[h.id]?['label']),
          hours: AppLanguage.pick(h.hours, malay[h.id]?['hours']),
        ),
    ];
  }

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

  // Campus Tours (set in the portal's Tours card). Missing = not in tours.

  /// The app may suggest this place as a tour stop.
  final bool touristHighlight;

  /// 'must_see', 'recommended' or 'optional' (read only when
  /// [touristHighlight] is true).
  final String tourPriority;

  /// Typical minutes a visitor spends here.
  final int visitMinutes;

  /// A good place to start a tour (e.g. the main gate), even if it isn't a
  /// stop itself.
  final bool isEntryPoint;

  /// Interest codes: nature, heritage, architecture, food, views, learning.
  final List<String> interests;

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
    String openingHoursLabel = '',
    List<LocationHours> extraHours = const [],
    this.temporarilyClosed = false,
    String closureNote = '',
    this.reopensOn,
    List<String> tags = const [],
    this.status = 'active',
    this.isActive = true,
    this.coverThumb,
    this.hasCoverImage = false,
    this.galleryCount = 0,
    this.ms = const {},
    this.touristHighlight = false,
    this.tourPriority = 'recommended',
    this.visitMinutes = 15,
    this.isEntryPoint = false,
    this.interests = const [],
  })  : nameEn = name,
        descriptionEn = description,
        fullDescriptionEn = fullDescription,
        addressEn = address,
        openingHoursEn = openingHours,
        openingHoursLabelEn = openingHoursLabel,
        extraHoursEn = extraHours,
        closureNoteEn = closureNote,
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
      openingHoursLabel: data['openingHoursLabel'] as String? ?? '',
      extraHours: LocationHours.listFrom(data['extraHours']),
      temporarilyClosed: data['temporarilyClosed'] == true,
      closureNote: (data['closureNote'] as String? ?? '').trim(),
      reopensOn: parseDay(data['reopensOn']),
      tags: (data['tags'] as List<dynamic>?)?.whereType<String>().toList() ?? const [],
      status: status,
      isActive: isActive,
      coverThumb: data['coverThumb'] as String?,
      hasCoverImage: data['hasCoverImage'] as bool? ?? false,
      galleryCount: (data['galleryCount'] as num?)?.toInt() ?? 0,
      ms: msOf(data),
      touristHighlight: data['touristHighlight'] == true,
      tourPriority: const ['must_see', 'recommended', 'optional'].contains(data['tourPriority'])
          ? data['tourPriority'] as String
          : 'recommended',
      visitMinutes: switch (data['visitMinutes']) {
        final num n when n > 0 => n.round(),
        _ => 15,
      },
      isEntryPoint: data['isEntryPoint'] == true,
      interests: (data['interests'] as List<dynamic>?)?.whereType<String>().toList() ?? const [],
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
      'openingHoursLabel': openingHoursLabelEn,
      'extraHours': [for (final h in extraHoursEn) {'id': h.id, 'label': h.label, 'hours': h.hours}],
      'temporarilyClosed': temporarilyClosed,
      'closureNote': closureNoteEn,
      'reopensOn': switch (reopensOn) {
        final d? => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}',
        null => '',
      },
      'tags': tagsEn,
      'status': status,
      'isActive': isActive,
      'hasCoverImage': hasCoverImage,
      'galleryCount': galleryCount,
    };
  }
}

/// One line of a location's opening hours: when it applies ("Semester
/// break"; '' when the place has only one) and the hours as typed.
class LocationHours {
  const LocationHours({required this.id, required this.label, required this.hours});

  final String id;
  final String label;
  final String hours;

  /// The document's extraHours; lines without hours are left out.
  static List<LocationHours> listFrom(Object? list) {
    if (list is! List) return const [];
    return [
      for (final item in list)
        if (item is Map && item['hours'] is String && (item['hours'] as String).trim().isNotEmpty)
          LocationHours(
            id: item['id'] is String ? item['id'] as String : '',
            label: item['label'] is String ? (item['label'] as String).trim() : '',
            hours: (item['hours'] as String).trim(),
          ),
    ];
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
