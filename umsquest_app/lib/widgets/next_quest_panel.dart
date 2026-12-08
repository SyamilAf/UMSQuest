import 'package:flutter/material.dart';

import '../models/campus_quest.dart';
import '../theme/app_colors.dart';
import '../theme/game_motion.dart';
import 'app_layout.dart';
import 'campus_artwork.dart';
import 'game_button.dart';
import 'game_pressable.dart';
import '../models/localized_text.dart';

/// The next quest to play, on a hero (DESIGN.md, "Dashboard hero" and
/// "Quests tab"): its cover photo or theme artwork, a treasure-gold eyebrow,
/// the name and reward, and the gold Play button, which shines once.
///
/// [framed]: a lighter translucent panel that is its own tap target and
/// squashes (the dashboard hero, where the panel sits under the player's
/// progress). Unframed, the content sits straight on the hero, and the hero
/// card is the tap target (the Quests tab).
class NextQuestPanel extends StatelessWidget {
  const NextQuestPanel({
    super.key,
    required this.quest,
    required this.onTap,
    this.eyebrow,
    this.framed = true,
    this.thumbSize = 58,
  });

  final CampusQuest quest;
  final VoidCallback onTap;
  /// The small heading; null = "NEXT QUEST".
  final String? eyebrow;
  String get _eyebrow => eyebrow ?? tr('NEXT QUEST', 'MISI SETERUSNYA');
  final bool framed;
  final double thumbSize;

  /// "+50 XP  ·  +100 pts", or empty when the quest gives neither.
  static String rewardText(CampusQuest quest) => [
        if (quest.xpReward > 0) '+${quest.xpReward} XP',
        if (quest.points > 0) tr('+${quest.points} pts', '+${quest.points} mata'),
      ].join('  ·  ');

  /// What a screen reader says for the whole panel or hero.
  static String semanticsFor(CampusQuest quest, {String? eyebrow}) {
    final reward = rewardText(quest);
    return '${eyebrow ?? tr('Next quest', 'Misi seterusnya')}: ${quest.name}${reward.isEmpty ? '' : ', $reward'}. ${tr('Play', 'Main')}';
  }

  @override
  Widget build(BuildContext context) {
    // On a narrow phone the Play button is just its icon, so the name has room.
    final compact = AppLayout.isCompact(context);
    final reward = rewardText(quest);
    final play = ExcludeSemantics(
      child: GameButton.gold(label: tr('Play', 'Main'), onPressed: onTap, shine: true, iconOnly: framed && compact),
    );
    final details = Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            width: thumbSize,
            height: thumbSize,
            child: CampusArtwork(
              theme: quest.theme,
              seed: CampusArtwork.seedOf(quest.id),
              photo: quest.coverThumbBytes,
              iconSize: thumbSize * 0.52,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _eyebrow,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.treasureGold, fontWeight: FontWeight.w900, fontSize: 11, letterSpacing: 0.6),
              ),
              const SizedBox(height: 2),
              Text(
                quest.name,
                maxLines: framed ? 2 : 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16, height: 1.2),
              ),
              if (reward.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  reward,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.88), fontWeight: FontWeight.w700, fontSize: 12.5),
                ),
              ],
            ],
          ),
        ),
        if (framed) ...[const SizedBox(width: 6), play],
      ],
    );
    // On the hero itself the Play button gets its own row, so the name and
    // reward have the whole width even on a narrow phone with large text.
    if (!framed) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [details, const SizedBox(height: 12), play],
      );
    }
    final content = details;
    return GamePressable(
      onTap: onTap,
      semanticLabel: semanticsFor(quest, eyebrow: _eyebrow[0] + _eyebrow.substring(1).toLowerCase()),
      builder: (context, pressed) => AnimatedContainer(
        duration: GameMotion.of(context, GameMotion.press),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: pressed ? 0.18 : 0.13),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
        ),
        child: content,
      ),
    );
  }
}
