import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../models/localized_text.dart';

/// Runs [task], which resizes and saves a photo.
///
/// On Android/iOS the resizing already happens in a background isolate, so
/// [task] simply runs as it always did. On the web there's no background
/// isolate -- `compute` runs on the page's only thread and the screen
/// pauses for a moment -- so a "Preparing photo…" card is shown first and
/// given time to appear before the work starts.
Future<T> runPreparingPhoto<T>(BuildContext context, Future<T> Function() task) async {
  if (!kIsWeb) return task();

  final navigator = Navigator.of(context, rootNavigator: true);
  showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black54,
    transitionDuration: Duration.zero,
    pageBuilder: (dialogContext, _, _) => const PopScope(canPop: false, child: _PreparingPhotoCard()),
  );

  // Let Flutter draw the card, then give the browser a moment to show it
  // before the resize keeps the thread busy.
  await WidgetsBinding.instance.endOfFrame;
  await Future<void>.delayed(const Duration(milliseconds: 50));

  try {
    return await task();
  } finally {
    navigator.pop();
  }
}

class _PreparingPhotoCard extends StatelessWidget {
  const _PreparingPhotoCard();

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Center(
      child: Material(
        color: colors.cardBackground,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.brandGreen),
              ),
              const SizedBox(width: 16),
              Text(
                tr('Preparing photo…', 'Menyediakan foto…'),
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: colors.textPrimary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
