import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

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
  final String name;

  /// The short description (one or two sentences) shown on the map card.
  final String description;
  final String fullDescription;
  final double latitude;
  final double longitude;
  final String type;

  /// One of the portal's category keys: landmark, cultural, academic,
  /// museum, nature, sports, dining, facilities. Older documents used
  /// 'exploration', which is treated as 'landmark'.
  final String category;
  final String address;
  final String openingHours;
  final List<String> tags;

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
    required this.name,
    required this.description,
    required this.latitude,
    required this.longitude,
    required this.type,
    required this.category,
    this.fullDescription = '',
    this.address = '',
    this.openingHours = '',
    this.tags = const [],
    this.status = 'active',
    this.isActive = true,
    this.coverThumb,
    this.hasCoverImage = false,
    this.galleryCount = 0,
  });

  /// Mapbox coordinates are (longitude, latitude), the opposite order from
  /// how most people write "latitude, longitude" -- this getter keeps that
  /// ordering mistake from being repeated all over the codebase.
  Point get point => Point(coordinates: Position(longitude, latitude));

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
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'name': name,
      'description': description,
      'fullDescription': fullDescription,
      'latitude': latitude,
      'longitude': longitude,
      'type': type,
      'category': category,
      'address': address,
      'openingHours': openingHours,
      'tags': tags,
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
  final String label;
  final IconData icon;

  const LocationCategory(this.key, this.label, this.icon);

  static const all = [
    LocationCategory('landmark', 'Landmark', Icons.account_balance),
    LocationCategory('cultural', 'Religious & Cultural', Icons.mosque),
    LocationCategory('academic', 'Academic & Administrative', Icons.school),
    LocationCategory('museum', 'Museum & Education', Icons.museum),
    LocationCategory('nature', 'Nature & Outdoor', Icons.park),
    LocationCategory('sports', 'Sports & Recreation', Icons.sports_soccer),
    LocationCategory('dining', 'Food & Dining', Icons.restaurant),
    LocationCategory('facilities', 'Facilities & Services', Icons.business),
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
