import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'game_pressable.dart';
import 'app_icon.dart';
import 'game_stat_tile.dart' show GameCoin;
import '../models/localized_text.dart';

/// The bottom nav on every tab screen (DESIGN.md, "Bottom nav"). A raised
/// tray: the card colour lit from the top, rounded at its top corners, with
/// a rim in the theme colour and a soft shadow above it. The current tab is
/// a 3D coin in the theme colour (the stat tiles' coin) with its label in
/// the theme's ink; the others are their icon and label in Field Ink's
/// secondary grey (4.5:1 or better). Every tab squashes when pressed, with
/// a selection haptic.
///
/// What a tap does is the screen's [onTap], which goes through `openTab`
/// (screens/app_tabs.dart) so the tabs behave the same everywhere.
class AppBottomNav extends StatelessWidget {
  const AppBottomNav({super.key, required this.activeLabel, required this.onTap});

  final String activeLabel;
  final ValueChanged<String> onTap;

  static const _items = [
    _NavItemData('Home', 'Utama', Icons.home_rounded),
    _NavItemData('Map', 'Peta', Icons.map_rounded),
    _NavItemData('Quests', 'Misi', Icons.track_changes_rounded),
    _NavItemData('Ranks', 'Kedudukan', Icons.emoji_events_rounded),
    _NavItemData('Profile', 'Profil', Icons.person_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final rim = Color.lerp(colors.cardBorder, AppColors.brandGreen, colors.isDark ? 0.35 : 0.3)!;
    return Container(
      padding: EdgeInsets.only(top: 8, bottom: 6 + MediaQuery.of(context).padding.bottom, left: 4, right: 4),
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors.cardGloss),
        border: Border(top: BorderSide(color: rim, width: 1.2)),
        boxShadow: [BoxShadow(color: colors.shadow, offset: const Offset(0, -4), blurRadius: 14)],
      ),
      // Five equal slots; a label shrinks a little rather than overflowing
      // on 320 px phones with large text.
      child: Row(
        children: [
          for (final item in _items)
            Expanded(
              child: _NavTab(item: item, active: item.label == activeLabel, onTap: () => onTap(item.label)),
            ),
        ],
      ),
    );
  }
}

class _NavTab extends StatelessWidget {
  const _NavTab({required this.item, required this.active, required this.onTap});

  final _NavItemData item;
  final bool active;
  final VoidCallback onTap;

  static const _coin = 36.0;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final ink = active ? colors.accentText : colors.textSecondary;
    return GamePressable(
      onTap: onTap,
      semanticLabel: active ? tr('${item.shown}, current tab', '${item.shown}, tab semasa') : item.shown,
      builder: (context, pressed) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Every tab keeps the coin's room, so the labels line up.
            SizedBox(
              height: _coin + 3,
              child: Center(
                child: active
                    ? GameCoin(icon: item.icon, gem: AppColors.brandGreen, size: _coin)
                    : AppIcon(item.icon, size: 23, color: ink),
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                item.shown,
                maxLines: 1,
                style: TextStyle(fontSize: 11, fontWeight: active ? FontWeight.w900 : FontWeight.w700, color: ink),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItemData {
  /// The English name, also the tab's key (see openTab).
  final String label;
  final String labelMs;
  final IconData icon;
  const _NavItemData(this.label, this.labelMs, this.icon);

  /// The name shown, in the app's language.
  String get shown => tr(label, labelMs);
}
