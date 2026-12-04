import 'package:flutter/material.dart';

import '../models/campus_quest.dart';
import '../screens/quest_detail_screen.dart';
import '../theme/app_colors.dart';
import 'quest_marker.dart';

/// The info panel shown when a quest marker is tapped -- matches the
/// brief's example format:
///   📷 PHOTO CHALLENGE
///   UMS Museum
///   Take a photo at the designated location.
///   Reward: ⭐ 100 XP
///   [ View Challenge ]
///
/// "View Challenge" opens the quest; "Navigate" (when the map passes
/// [onNavigate]) starts walking directions to the quest's place.
class QuestInfoCard extends StatelessWidget {
  const QuestInfoCard({super.key, required this.quest, this.onNavigate});

  final CampusQuest quest;
  final VoidCallback? onNavigate;

  @override
  Widget build(BuildContext context) {
    final stateColor = questStateColor(quest.state);
    final isLocked = quest.state == 'locked';
    final isCompleted = quest.state == 'completed';

    // Scrolls, and stays below 85% of the screen, so a long description
    // still fits on short phones and at large text sizes.
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 18),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),

                // Category pill, e.g. "📷 PHOTO CHALLENGE" (icon instead of emoji).
                Row(
                  children: [
                    // Takes the room left by the state chip; the label
                    // shortens with … only on the narrowest phones.
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: stateColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(questCategoryIcon(quest.mode), size: 15, color: stateColor),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  questCategoryLabel(quest.mode).toUpperCase(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.4,
                                    color: stateColor,
                                  ),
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
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        questStateLabel(quest.state),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: Colors.grey.shade700,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),
                Text(
                  quest.name,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                Text(
                  quest.description,
                  style: const TextStyle(fontSize: 14, height: 1.4, color: Color(0xFF30423C)),
                ),
                const SizedBox(height: 14),

                Row(
                  children: [
                    const Icon(Icons.bolt, size: 18, color: Color(0xFFD97706)),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        'Reward: ${quest.xpReward} XP',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),
                if (onNavigate != null) ...[
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: onNavigate,
                      icon: Icon(Icons.navigation_rounded, size: 20, color: AppColors.brandGreen),
                      label: Text('Navigate', style: TextStyle(color: AppColors.brandGreen, fontWeight: FontWeight.w800)),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: AppColors.brandGreen, width: 1.5),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: isLocked
                        ? null
                        : () {
                            Navigator.of(context).pop();
                            Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => QuestDetailScreen(quest: quest)),
                            );
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isLocked ? Colors.grey.shade300 : AppColors.brandGreen,
                      disabledBackgroundColor: Colors.grey.shade300,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: Text(
                      isLocked
                          ? 'Locked'
                          : isCompleted
                              ? 'Completed'
                              : 'View Challenge',
                      style: TextStyle(
                        color: isLocked ? Colors.grey.shade600 : Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
