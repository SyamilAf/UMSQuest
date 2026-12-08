import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'app_icon.dart';
import '../models/localized_text.dart';

/// Maps a quest's category ('exploration' | 'photo' | 'checkin' | 'special')
/// to the icon shown on its marker and in its info card. Using real Material
/// icons here (rather than emoji) per the brief, now that the project has an
/// icon rendering approach established (Stage 3's marker bitmaps).
IconData questCategoryIcon(String? questCategory) {
  switch (questCategory) {
    case 'photo':
      return Icons.camera_alt;
    case 'checkin':
    case 'gps':
      return Icons.location_on;
    case 'quiz':
      return Icons.quiz;
    case 'special':
      return Icons.star;
    case 'exploration':
    default:
      return Icons.travel_explore;
  }
}

String questCategoryLabel(String? questCategory) {
  switch (questCategory) {
    case 'photo':
      return tr('Photo Challenge', 'Cabaran Foto');
    case 'checkin':
    case 'gps':
      return tr('GPS Check-In', 'Daftar Masuk GPS');
    case 'quiz':
      return tr('Quiz Challenge', 'Cabaran Kuiz');
    case 'special':
      return tr('Special Challenge', 'Cabaran Istimewa');
    case 'exploration':
    default:
      return tr('Exploration Quest', 'Misi Penerokaan');
  }
}

/// Maps a quest's state to its marker's base color. Locked/completed also
/// get a small badge icon layered on top (see createQuestMarkerImage);
/// available/special are distinguished by color and (for available) a
/// pulsing halo drawn separately by the map screen, rather than a badge.
Color questStateColor(String? questState) {
  switch (questState) {
    case 'locked':
      return const Color(0xFF9CA3AF); // muted gray
    case 'completed':
      return const Color(0xFF22C55E); // green
    case 'special':
      return const Color(0xFFEAB308); // gold
    case 'available':
    default:
      return const Color(0xFFF59E0B); // amber
  }
}

String questStateLabel(String? questState) {
  switch (questState) {
    case 'locked':
      return tr('Locked', 'Dikunci');
    case 'completed':
      return tr('Completed', 'Selesai');
    case 'special':
      return tr('Special', 'Istimewa');
    case 'available':
    default:
      return tr('Available', 'Tersedia');
  }
}

/// Renders a quest marker (category icon inside a state-colored circle,
/// with a small badge for locked/completed) to a PNG, entirely in Dart --
/// no image asset files needed.
Future<Uint8List> createQuestMarkerImage({
  required String? questCategory,
  required String? questState,
}) async {
  const double size = 104;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  const center = Offset(size / 2, size / 2);

  final baseColor = questStateColor(questState);
  final isLocked = questState == 'locked';
  final isSpecial = questState == 'special';

  // Locked quests read as visually muted, per the brief ("darker
  // appearance, reduced opacity"), achieved here by lowering the alpha of
  // the fill/icon directly rather than compositing a translucent layer.
  final fillColor = isLocked ? baseColor.withValues(alpha: 0.55) : baseColor;
  final iconColor = isLocked ? Colors.white.withValues(alpha: 0.75) : Colors.white;

  if (isSpecial) {
    // A second, larger ring behind the marker gives "special" quests a
    // distinct look without reusing the star icon as a badge (the star is
    // already the category icon for actual Special Challenges).
    final ringPaint = Paint()
      ..color = baseColor.withValues(alpha: 0.35)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, size / 2, ringPaint);
  }

  final circleRadius = isSpecial ? size / 2 - 8 : size / 2 - 4;
  final fillPaint = Paint()..color = fillColor;
  canvas.drawCircle(center, circleRadius, fillPaint);

  final borderPaint = Paint()
    ..color = Colors.white
    ..style = PaintingStyle.stroke
    ..strokeWidth = 6;
  canvas.drawCircle(center, circleRadius - 3, borderPaint);

  final icon = questCategoryIcon(questCategory);
  // From the icon's outline, not the icon font (see AppIcon).
  AppIcon.paintCentered(canvas, icon, center, size * 0.42, iconColor);

  // Small state badge, bottom-right, for locked/completed only.
  IconData? badgeIcon;
  Color badgeColor = Colors.black87;
  if (questState == 'locked') {
    badgeIcon = Icons.lock;
    badgeColor = const Color(0xFF4B5563);
  } else if (questState == 'completed') {
    badgeIcon = Icons.check;
    badgeColor = const Color(0xFF16A34A);
  }

  if (badgeIcon != null) {
    final badgeCenter = Offset(size - 20, size - 20);
    canvas.drawCircle(badgeCenter, 18, Paint()..color = Colors.white);
    canvas.drawCircle(badgeCenter, 15, Paint()..color = badgeColor);

    AppIcon.paintCentered(canvas, badgeIcon, badgeCenter, 18, Colors.white);
  }

  final picture = recorder.endRecording();
  final image = await picture.toImage(size.toInt(), size.toInt());
  final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
  return byteData!.buffer.asUint8List();
}
