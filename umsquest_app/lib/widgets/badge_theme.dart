import 'package:flutter/material.dart';
import '../models/localized_text.dart';

/// Icon + background color per badge icon name, looked up by CampusBadge's
/// `icon` string field. A locked badge always renders in grayscale
/// regardless of this lookup (see BadgeGridItem) -- these colors are only
/// used once a badge is genuinely earned.
class BadgeIconStyle {
  final IconData icon;
  final Color background;
  const BadgeIconStyle(this.icon, this.background);
}

const Map<String, BadgeIconStyle> badgeIconStyles = {
  'book': BadgeIconStyle(Icons.menu_book, Color(0xFF22A559)),
  'leaf': BadgeIconStyle(Icons.eco, Color(0xFF14A06E)),
  'beach': BadgeIconStyle(Icons.beach_access, Color(0xFF2E9BE6)),
  'library': BadgeIconStyle(Icons.local_library, Color(0xFF6D5CE8)),
  'compass': BadgeIconStyle(Icons.explore, Color(0xFFEA580C)),
  'sunrise': BadgeIconStyle(Icons.wb_twilight, Color(0xFFF59E0B)),
  'moon': BadgeIconStyle(Icons.nightlight_round, Color(0xFF4C1D95)),
  'camera': BadgeIconStyle(Icons.camera_alt, Color(0xFFDB2777)),
  'trophy': BadgeIconStyle(Icons.emoji_events, Color(0xFFCA8A04)),
};

BadgeIconStyle badgeIconStyle(String icon) => badgeIconStyles[icon] ?? badgeIconStyles['trophy']!;

String badgeCategoryLabel(String category) {
  switch (category) {
    case 'eco':
      return tr('Eco', 'Eko');
    case 'academic':
      return tr('Academic', 'Akademik');
    case 'special':
      return tr('Special', 'Istimewa');
    case 'exploration':
    default:
      return tr('Exploration', 'Penerokaan');
  }
}
