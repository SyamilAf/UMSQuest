import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/game_haptics.dart';

/// Shared bottom nav, used by DashboardScreen, QuestsScreen, and future
/// tab screens (Ranks, Profile) so they all look and behave identically.
/// Each screen supplies its own [onTap] handling for what happens when a
/// (non-active) tab is pressed -- e.g. Dashboard pushes QuestsScreen when
/// "Quests" is tapped, while QuestsScreen pops back when "Home" is tapped.
class AppBottomNav extends StatelessWidget {
  const AppBottomNav({super.key, required this.activeLabel, required this.onTap});

  final String activeLabel;
  final ValueChanged<String> onTap;

  static const _items = [
    _NavItemData('Home', Icons.home),
    _NavItemData('Map', Icons.map_outlined),
    _NavItemData('Quests', Icons.track_changes),
    _NavItemData('Ranks', Icons.emoji_events),
    _NavItemData('Profile', Icons.person_outline),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      padding: EdgeInsets.only(top: 10, bottom: 10 + MediaQuery.of(context).padding.bottom, left: 4, right: 4),
      decoration: BoxDecoration(
        color: colors.cardBackground,
        border: Border(top: BorderSide(color: colors.cardBorder)),
      ),
      // Five equal slots; a label shrinks a little rather than overflowing
      // on 320 px phones with large text.
      child: Row(
        children: _items.map((item) {
          final isActive = item.label == activeLabel;
          return Expanded(
            child: InkWell(
              onTap: () {
                if (!isActive) GameHaptics.select();
                onTap(item.label);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(item.icon, size: 20, color: isActive ? AppColors.brandGreen : colors.textMuted),
                    const SizedBox(height: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        item.label,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: isActive ? AppColors.brandGreen : colors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _NavItemData {
  final String label;
  final IconData icon;
  const _NavItemData(this.label, this.icon);
}
