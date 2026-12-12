import 'package:flutter/material.dart';

import '../models/campus_location.dart';
import '../models/campus_quest.dart';
import '../screens/quest_detail_screen.dart';
import '../theme/app_colors.dart';
import 'closed_place_note.dart';
import 'game_button.dart';
import 'map_card.dart';
import 'quest_marker.dart';
import 'reward_moment.dart';
import 'app_icon.dart';
import '../models/localized_text.dart';

/// The info panel shown when a quest marker is tapped -- matches the
/// brief's example format:
///   📷 PHOTO CHALLENGE
///   UMS Museum
///   Take a photo at the designated location.
///   +100 XP  +50 pts
///   [ View Challenge ]
///
/// "View Challenge" opens the quest; "Navigate" (when the map passes
/// [onNavigate]) starts walking directions to the quest's place.
class QuestInfoCard extends StatelessWidget {
  const QuestInfoCard({super.key, required this.quest, this.onNavigate, this.closedPlace});

  final CampusQuest quest;
  final VoidCallback? onNavigate;

  /// The place this quest happens at, when it's closed for now (see
  /// closedPlaceFor): said on the card, and Navigate becomes "Navigate anyway".
  final CampusLocation? closedPlace;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final isLocked = quest.state == 'locked';
    final isCompleted = quest.state == 'completed';
    // The state colours are made for map pins; on the card they're nudged
    // until they read at 4.5:1 in light and dark mode.
    final stateInk = AppColors.readableOn(questStateColor(quest.state), colors.cardBackground);

    return MapSheet(
      children: [
        // Category pill, e.g. "PHOTO CHALLENGE", and the quest's state.
        Row(
          children: [
            // Takes the room left by the state chip; the label shortens
            // with … only on the narrowest phones.
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: questStateColor(quest.state).withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppIcon(questCategoryIcon(quest.mode), size: 15, color: stateInk),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          questCategoryLabel(quest.mode).toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.4, color: stateInk),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: colors.progressTrack, borderRadius: BorderRadius.circular(999)),
              child: Text(
                questStateLabel(quest.state),
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: colors.textSecondary),
              ),
            ),
          ],
        ),

        const SizedBox(height: 12),
        Text(quest.name, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: colors.textPrimary)),
        const SizedBox(height: 10),
        Text(quest.description, style: TextStyle(fontSize: 14, height: 1.4, color: colors.textSecondary)),
        const SizedBox(height: 14),
        RewardGainChips(xp: quest.xpReward, points: quest.points),
        if (closedPlace case final place?) ...[
          const SizedBox(height: 14),
          ClosedPlaceNote(location: place, named: true),
        ],

        const SizedBox(height: 20),
        if (onNavigate != null) ...[
          GameButton.secondary(
            label: closedPlace != null ? tr('Navigate anyway', 'Navigasi juga') : tr('Navigate', 'Navigasi'),
            icon: Icons.navigation_rounded,
            onPressed: onNavigate,
          ),
          const SizedBox(height: 10),
        ],
        GameButton(
          label: isLocked
              ? tr('Locked', 'Dikunci')
              : isCompleted
                  ? tr('Completed', 'Selesai')
                  : tr('View Challenge', 'Lihat Cabaran'),
          icon: isLocked ? Icons.lock_outline : null,
          onPressed: isLocked
              ? null
              : () {
                  Navigator.of(context).pop();
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => QuestDetailScreen(quest: quest)),
                  );
                },
        ),
      ],
    );
  }
}
