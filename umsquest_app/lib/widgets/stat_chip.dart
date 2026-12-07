import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'count_up_text.dart';
import 'event_bits.dart' show formatCount;

/// What a [StatChip] counts, which sets its colour: XP is amber, points are
/// blue, time is violet, and everything else (quests, badges, streak,
/// title) is medal gold.
enum StatTone { neutral, xp, points, time, achievement }

/// The game's one way to show a number with its name (DESIGN.md, "Stats"):
/// an icon, the value in heavy type, and a small label, centred. Used in
/// rows of three or four (Points / Quests / Badges).
///
/// - Plain (default): sits straight on a card (Profile).
/// - [boxed]: in its own tile, tinted with its tone (quest detail's XP,
///   points and time) or a bordered card tile (Rewards, player cards).
/// - [onDark]: on the header gradient, white with a treasure-gold icon.
///   (Profile's and the dashboard hero's headline stats are GameStatTiles.)
///
/// Value and label stay on one line and shrink a little rather than wrap,
/// so a row still fits a 320 px phone at text scale 1.3. A plain whole
/// number counts up to its value (CountUpText); "+50 XP" or "10 min" are
/// shown as they are.
class StatChip extends StatelessWidget {
  const StatChip({
    super.key,
    required this.icon,
    required this.value,
    required this.label,
    this.tone = StatTone.neutral,
    this.boxed = false,
    this.onDark = false,
  });

  final IconData icon;
  final String value;
  final String label;
  final StatTone tone;
  final bool boxed;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final (Color toneText, Color toneBackground) = switch (tone) {
      StatTone.xp => (colors.xpText, colors.xpBackground),
      StatTone.points => (colors.pointsText, colors.pointsBackground),
      StatTone.time => (colors.timeText, colors.timeBackground),
      StatTone.achievement => (colors.achievementText, colors.achievementBackground),
      StatTone.neutral => (AppColors.brandGold, colors.cardBackground),
    };
    final tinted = boxed && tone != StatTone.neutral;

    final Color iconColor;
    final Color valueColor;
    final Color labelColor;
    if (onDark) {
      iconColor = AppColors.treasureGold;
      valueColor = Colors.white;
      labelColor = Colors.white.withValues(alpha: 0.78);
    } else if (tinted) {
      iconColor = toneText;
      valueColor = toneText;
      labelColor = toneText;
    } else {
      iconColor = toneText;
      valueColor = colors.textPrimary;
      labelColor = colors.textSecondary;
    }

    final valueStyle = TextStyle(fontWeight: FontWeight.w900, fontSize: 17, height: 1.2, color: valueColor);
    final number = int.tryParse(value);
    final content = Semantics(
      label: '$label: $value',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 19, color: iconColor),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: number != null ? CountUpText(number, style: valueStyle, format: formatCount) : Text(value, maxLines: 1, style: valueStyle),
          ),
          const SizedBox(height: 1),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, maxLines: 1, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 11, color: labelColor)),
          ),
        ],
      ),
    );

    if (!boxed) return content;
    // A tinted tile in its tone, or a glossy card tile (the card colour lit
    // from above, a hairline border and a soft lift).
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      decoration: BoxDecoration(
        color: tinted ? toneBackground : null,
        gradient: tinted ? null : LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors.cardGloss),
        borderRadius: BorderRadius.circular(16),
        border: tinted ? null : Border.all(color: colors.cardBorder),
        boxShadow: tinted ? null : [BoxShadow(color: colors.shadow, blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: content,
    );
  }
}
