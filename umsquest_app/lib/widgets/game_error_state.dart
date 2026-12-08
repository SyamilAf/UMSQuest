import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'game_button.dart';
import 'app_icon.dart';
import '../models/localized_text.dart';

/// What a screen shows when its content couldn't load (DESIGN.md, "Errors"):
/// a plain-words message (see friendlyError) and a "Try again" button, in
/// the app's colours, never raw red exception text.
class GameErrorState extends StatelessWidget {
  const GameErrorState({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final retry = onRetry;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcon(Icons.cloud_off_rounded, size: 40, color: colors.errorText),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.textPrimary, fontSize: 14, height: 1.4, fontWeight: FontWeight.w600),
            ),
            if (retry != null) ...[
              const SizedBox(height: 12),
              GameButton.compact(label: tr('Try again', 'Cuba lagi'), icon: Icons.refresh_rounded, onPressed: retry),
            ],
          ],
        ),
      ),
    );
  }
}
