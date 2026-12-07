import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'game_button.dart';
import 'game_nav_tile.dart' show GameIconTile;

/// What a list shows before it has anything (DESIGN.md, "Empty states"):
/// a raised icon tile in [tone], a short heading, one line on how to fill
/// it, and the action that does ([actionLabel], a compact button).
class GameEmptyState extends StatelessWidget {
  const GameEmptyState({
    super.key,
    required this.icon,
    required this.tone,
    required this.title,
    required this.message,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
  });

  final IconData icon;
  final Color tone;
  final String title;
  final String message;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final actionLabel = this.actionLabel;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GameIconTile(icon: icon, tone: tone, size: 60),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w900, fontSize: 17),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.textSecondary, fontSize: 13.5, height: 1.4),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 14),
              GameButton.compact(label: actionLabel, icon: actionIcon, onPressed: onAction),
            ],
          ],
        ),
      ),
    );
  }
}
