import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/directions_service.dart';
import 'campus_location.dart' show decodeBase64Image;
import 'localized_text.dart';

/// What a tour (or a place) is about: the portal's fixed interest codes
/// (locationsData.js TOUR_INTERESTS), with their built-in Malay names.
enum TourInterest {
  nature('nature', 'Nature', 'Alam Semula Jadi', Icons.park_rounded, 'forest'),
  heritage('heritage', 'Heritage & Culture', 'Warisan & Budaya', Icons.account_balance_rounded, 'mosque'),
  architecture('architecture', 'Architecture', 'Seni Bina', Icons.domain_rounded, 'library'),
  food('food', 'Food', 'Makanan', Icons.restaurant_rounded, 'library'),
  views('views', 'Views & Photos', 'Pemandangan', Icons.photo_camera_rounded, 'beach'),
  learning('learning', 'Learning', 'Pembelajaran', Icons.school_rounded, 'library');

  const TourInterest(this.key, this.labelEn, this.labelMs, this.icon, this.campusTheme);
  final String key;
  final String labelEn;
  final String labelMs;
  final IconData icon;

  /// The campus theme artwork for a tour about this (campus_theme.dart).
  final String campusTheme;

  String get label => tr(labelEn, labelMs);

  static TourInterest? of(String key) {
    for (final i in values) {
      if (i.key == key) return i;
    }
    return null;
  }
}

/// A curated tour from the admin portal (`tours/{id}`, toursData.js): a
/// themed SET of stops. The app works out their order from each player's
/// position; [stopIds] has no order of its own.
class CampusTour {
  const CampusTour({
    required this.id,
    required this.nameEn,
    required this.descriptionEn,
    required this.stopIds,
    this.nameMs,
    this.descriptionMs,
    this.theme = 'highlights',
    this.startLocationId,
    this.endLocationId,
    this.travelMode = TravelMode.walking,
    this.displayOrder,
    this.coverThumbBytes,
  });

  factory CampusTour.fromFirestore(String id, Map<String, dynamic> data) {
    final ms = msOf(data);
    String? idOrNull(Object? v) => v is String && v.isNotEmpty ? v : null;
    final name = data['name'];
    return CampusTour(
      id: id,
      nameEn: name is String && name.trim().isNotEmpty ? name.trim() : 'Campus tour',
      nameMs: msText(ms, 'name'),
      descriptionEn: (data['description'] as String?)?.trim() ?? '',
      descriptionMs: msText(ms, 'description'),
      theme: TourInterest.of(data['theme'] as String? ?? '')?.key ?? 'highlights',
      stopIds: [
        ...{
          for (final s in data['stopIds'] as List<dynamic>? ?? const [])
            if (s is String && s.isNotEmpty) s,
        },
      ],
      startLocationId: idOrNull(data['startLocationId']),
      endLocationId: idOrNull(data['endLocationId']),
      travelMode: data['travelMode'] == 'cycling' ? TravelMode.cycling : TravelMode.walking,
      displayOrder: (data['displayOrder'] as num?)?.toDouble(),
      coverThumbBytes: decodeBase64Image(data['coverThumb'] as String?),
    );
  }

  final String id;
  final String nameEn;
  final String? nameMs;
  final String descriptionEn;
  final String? descriptionMs;

  /// 'highlights' or a [TourInterest] key.
  final String theme;
  final List<String> stopIds;
  final String? startLocationId;
  final String? endLocationId;

  /// The suggested way to travel (walking or cycling).
  final TravelMode travelMode;
  final double? displayOrder;
  final Uint8List? coverThumbBytes;

  String get name => AppLanguage.pick(nameEn, nameMs);
  String get description => AppLanguage.pick(descriptionEn, descriptionMs);

  TourInterest? get interest => TourInterest.of(theme);
  String get themeLabel => interest?.label ?? tr('Campus highlights', 'Sorotan Kampus');
  IconData get themeIcon => interest?.icon ?? Icons.star_rounded;

  /// The campus theme artwork when there's no cover photo.
  String get campusTheme => interest?.campusTheme ?? 'forest';

  /// The portal's order: lower first, unordered last, then by name.
  static int compare(CampusTour a, CampusTour b) {
    final byOrder = (a.displayOrder ?? 9999).compareTo(b.displayOrder ?? 9999);
    return byOrder != 0 ? byOrder : a.nameEn.toLowerCase().compareTo(b.nameEn.toLowerCase());
  }
}
