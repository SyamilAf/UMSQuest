import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

// Overlays shared by the campus map on Android/iOS (Mapbox) and on the web.

/// A notice at the top of the map (location off, content failed to load).
class MapInfoBanner extends StatelessWidget {
  const MapInfoBanner({super.key, required this.colors, required this.message});

  final AppColors colors;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 3,
      borderRadius: BorderRadius.circular(14),
      color: colors.cardBackground,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Text(
          message,
          style: TextStyle(fontSize: 13, color: colors.textPrimary),
        ),
      ),
    );
  }
}

/// Small "UMS Exploration" stats card, matching the dashboard's own visual
/// language (white card, brand green accents, icon + bold number pairs)
/// rather than introducing a separate visual system, per the brief.
class ExplorationProgressCard extends StatelessWidget {
  const ExplorationProgressCard({
    super.key,
    required this.colors,
    required this.completed,
    required this.total,
    required this.xp,
  });

  final AppColors colors;
  final int completed;
  final int total;
  final int xp;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: colors.cardBackground,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: colors.shadow, blurRadius: 10, offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'UMS Exploration',
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: colors.textSecondary),
          ),
          const SizedBox(height: 5),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.flag, size: 14, color: Color(0xFF127C58)),
              const SizedBox(width: 4),
              Text('$completed/$total Quests', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: colors.textPrimary)),
            ],
          ),
          const SizedBox(height: 3),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.star, size: 14, color: Color(0xFFF2C94C)),
              const SizedBox(width: 4),
              Text('$xp XP', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFFD97706))),
            ],
          ),
        ],
      ),
    );
  }
}
