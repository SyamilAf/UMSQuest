import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'game_pressable.dart';
import 'game_stat_tile.dart';
import 'map_card.dart';
import 'app_icon.dart';
import '../models/localized_text.dart';

// Overlays shared by the campus map on Android/iOS (Mapbox) and on the web.

/// A notice at the top of the map (location off, content failed to load).
class MapInfoBanner extends StatelessWidget {
  const MapInfoBanner({super.key, required this.colors, required this.message});

  final AppColors colors;
  final String message;

  @override
  Widget build(BuildContext context) {
    return MapCard(
      radius: 14,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Text(
        message,
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: colors.textPrimary),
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
    return MapCard(
      radius: 16,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            tr('UMS Exploration', 'Penjelajahan UMS'),
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: colors.textSecondary),
          ),
          const SizedBox(height: 5),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(Icons.flag_rounded, size: 14, color: colors.accentText),
              const SizedBox(width: 4),
              Text(tr('$completed/$total Quests', '$completed/$total Misi'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: colors.textPrimary)),
            ],
          ),
          const SizedBox(height: 3),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(Icons.bolt, size: 14, color: colors.xpText),
              const SizedBox(width: 4),
              Text('$xp XP', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: colors.xpText)),
            ],
          ),
        ],
      ),
    );
  }
}

/// The map's Tours button (under the back button): a pill with the tour
/// coin and "Tours", 48 px tall, that opens Campus Tours.
class MapToursButton extends StatelessWidget {
  const MapToursButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return GamePressable(
        onTap: onPressed,
        semanticLabel: tr('Campus Tours', 'Lawatan Kampus'),
        builder: (context, pressed) => MapCard.pill(
          padding: const EdgeInsets.fromLTRB(5, 5, 14, 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              GameCoin(icon: Icons.route_rounded, gem: AppColors.brandGreen, size: 34),
              const SizedBox(width: 8),
              Text(
                tr('Tours', 'Lawatan'),
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: colors.textPrimary),
              ),
            ],
          ),
        ),
    );
  }
}
