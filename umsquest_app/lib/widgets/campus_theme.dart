import 'package:flutter/material.dart';

import '../utils/app_dates.dart';
import '../models/localized_text.dart';

/// Shared visual theme for quest/location photo banners -- one lookup used
/// by the dashboard's Featured Locations, the quest cards, and the map's
/// marker generation, so a given theme always looks the same everywhere.
class CampusThemeStyle {
  final List<Color> gradient;
  final IconData icon;
  const CampusThemeStyle(this.gradient, this.icon);
}

const Map<String, CampusThemeStyle> campusThemeStyles = {
  'beach': CampusThemeStyle([Color(0xFF5FD0EE), Color(0xFF0C5B86)], Icons.waves),
  'library': CampusThemeStyle([Color(0xFFF6B23E), Color(0xFF7A3E0A)], Icons.menu_book),
  'forest': CampusThemeStyle([Color(0xFF6EE7A0), Color(0xFF114A2C)], Icons.park),
  'mosque': CampusThemeStyle([Color(0xFFF4D47C), Color(0xFF8A5A15)], Icons.account_balance),
};

CampusThemeStyle campusThemeStyle(String theme) =>
    campusThemeStyles[theme] ?? campusThemeStyles['forest']!;

/// Difficulty pill colors: a simple, deliberate "traffic light" progression.
Color difficultyBackground(String difficulty) {
  switch (difficulty) {
    case 'medium':
      return const Color(0xFFFEF3C7);
    case 'hard':
      return const Color(0xFFFEE2E2);
    case 'easy':
    default:
      return const Color(0xFFDCFCE7);
  }
}

Color difficultyForeground(String difficulty) {
  switch (difficulty) {
    case 'medium':
      return const Color(0xFFD97706);
    case 'hard':
      return const Color(0xFFDC2626);
    case 'easy':
    default:
      return const Color(0xFF15803D);
  }
}

String difficultyLabel(String difficulty) {
  switch (difficulty) {
    case 'medium':
      return tr('Medium', 'Sederhana');
    case 'hard':
      return tr('Hard', 'Sukar');
    case 'easy':
    default:
      return tr('Easy', 'Mudah');
  }
}

String frequencyLabel(String frequency) {
  switch (frequency) {
    case 'weekly':
      return tr('Weekly', 'Mingguan');
    case 'special':
      return tr('Special', 'Istimewa');
    case 'daily':
    default:
      return tr('Daily', 'Harian');
  }
}

IconData frequencyIcon(String frequency) {
  switch (frequency) {
    case 'weekly':
      return Icons.calendar_today;
    case 'special':
      return Icons.auto_awesome;
    case 'daily':
    default:
      return Icons.bolt;
  }
}

IconData questModeIcon(String mode) {
  switch (mode) {
    case 'gps':
      return Icons.location_on;
    case 'photo':
      return Icons.camera_alt;
    case 'quiz':
      return Icons.quiz;
    case 'explore':
    default:
      return Icons.menu_book;
  }
}

String questModeLabel(String mode) {
  switch (mode) {
    case 'gps':
      return 'GPS';
    case 'photo':
      return tr('Photo', 'Foto');
    case 'quiz':
      return tr('Quiz', 'Kuiz');
    case 'explore':
    default:
      return tr('Explore', 'Teroka');
  }
}

/// "9:05 AM" ("9:05 PG" in Malay)
String formatQuestTime(DateTime time) => AppDates.clock(time.hour, time.minute);

/// "20 Oct" (plus the year when it isn't this year), with the time unless
/// it's midnight: "20 Oct, 9:00 AM".
String formatQuestDate(DateTime time) {
  final now = DateTime.now();
  final day = '${time.day} ${AppDates.monthShort(time.month)}${time.year != now.year ? ' ${time.year}' : ''}';
  if (time.hour == 0 && time.minute == 0) return day;
  return '$day, ${formatQuestTime(time)}';
}

/// When the daily quests renew, said calmly: to the hour, never a ticking
/// clock with seconds (DESIGN.md: no casino-style pressure).
String dailyResetLabel([DateTime? now]) {
  final time = now ?? DateTime.now();
  final left = DateTime(time.year, time.month, time.day + 1).difference(time);
  if (left.inHours >= 1) return tr('New daily quests in ${left.inHours} h', 'Misi harian baharu dalam ${left.inHours} jam');
  return tr('New daily quests within the hour', 'Misi harian baharu dalam sejam lagi');
}
