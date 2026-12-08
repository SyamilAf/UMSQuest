import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/game_haptics.dart';
import 'app_icon.dart';
import 'game_card.dart';

// The calm (Level 3) building blocks of Settings and About: a section
// label, a group card, rows with a tinted icon tile, and the divider
// between rows (DESIGN.md, Settings).

class SettingsSectionLabel extends StatelessWidget {
  const SettingsSectionLabel(this.text, {super.key, required this.colors});
  final String text;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(text, style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w800, fontSize: 11.5, letterSpacing: 0.4)),
    );
  }
}

/// A group of settings (Level 3, calm): the card colour on a hairline.
class SettingsCard extends StatelessWidget {
  const SettingsCard({super.key, required this.children, required this.colors});
  final List<Widget> children;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    return GameCard.calm(
      padding: EdgeInsets.zero,
      child: Column(children: children),
    );
  }
}

class SettingsRowDivider extends StatelessWidget {
  const SettingsRowDivider({super.key, required this.colors});
  final AppColors colors;
  @override
  Widget build(BuildContext context) => Divider(height: 1, color: colors.divider, indent: 62, endIndent: 14);
}

/// A setting's icon on a small tile tinted with the App Theme's colour.
class SettingsRowIcon extends StatelessWidget {
  const SettingsRowIcon({super.key, required this.icon, required this.colors});
  final IconData icon;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: AppColors.brandGreen.withValues(alpha: colors.isDark ? 0.22 : 0.12),
        borderRadius: BorderRadius.circular(11),
      ),
      child: AppIcon(icon, color: colors.accentText, size: 19),
    );
  }
}

/// A row: a tinted icon tile, the title (and a subtitle), and a chevron.
/// Without [onTap] it is an information row: no chevron, no highlight
/// ([trailing] can show something else at the end, such as a copy icon).
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.colors,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.trailing,
    this.semanticLabel,
  });
  final AppColors colors;
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  /// Replaces the chevron.
  final Widget? trailing;

  /// What a screen reader says for a tappable row (defaults to the title
  /// and subtitle).
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final onTap = this.onTap;
    final trailing = this.trailing ??
        (onTap == null
            ? null
            : Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(shape: BoxShape.circle, color: colors.cardBackgroundSubtle),
                child: AppIcon(Icons.chevron_right_rounded, size: 19, color: colors.textSecondary),
              ));
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            SettingsRowIcon(icon: icon, colors: colors),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: colors.textPrimary)),
                  if (subtitle != null) Text(subtitle!, style: TextStyle(color: colors.textSecondary, fontSize: 12)),
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing],
          ],
        ),
      ),
    );
    if (onTap == null) return row;
    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: semanticLabel != null,
      child: InkWell(
        onTap: () {
          GameHaptics.select();
          onTap();
        },
        child: row,
      ),
    );
  }
}
