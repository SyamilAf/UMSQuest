import 'package:flutter/material.dart';

import '../models/campus_quest.dart';
import '../theme/app_colors.dart';
import 'campus_theme.dart';

/// The quest card used both on the dashboard's "Today's Quests" and the
/// full Quests tab list -- one shared widget so the two never drift apart
/// visually. Matches the reference design: quest name sits directly on the
/// photo (over a dark scrim) rather than in a separate white section below.
///
/// The photo/gradient half stays the same in both light and dark mode --
/// it's the quest's theme color, content rather than page chrome, same
/// principle as everywhere else. Only the card's bottom info section
/// (location, XP, points, button) adapts to theme.
class QuestCard extends StatelessWidget {
  const QuestCard({super.key, required this.quest, this.onTap});

  final CampusQuest quest;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final style = campusThemeStyle(quest.theme);
    final isCompleted = quest.state == 'completed';
    final isLocked = quest.state == 'locked';
    final cover = quest.coverThumbBytes;
    final opensAt = isLocked && quest.isScheduled() ? quest.startAt : null;
    final rewardLocked = isLocked && opensAt == null && quest.requiresRewardId != null;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        decoration: BoxDecoration(
          color: colors.cardBackground,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: colors.cardBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 130,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: style.gradient,
                      ),
                    ),
                  ),
                  if (cover != null)
                    Image.memory(cover, fit: BoxFit.cover, gaplessPlayback: true)
                  else
                    Positioned(
                      right: -6,
                      bottom: -6,
                      child: Icon(style.icon, size: 64, color: Colors.white.withValues(alpha: 0.18)),
                    ),
                  // Dark scrim at the bottom so the white title stays readable
                  // over any photo/gradient.
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Container(
                      height: 56,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.black.withValues(alpha: 0), Colors.black.withValues(alpha: 0.55)],
                        ),
                      ),
                    ),
                  ),
                  if (isLocked) Container(color: Colors.black.withValues(alpha: 0.4)),
                  Positioned(
                    top: 10,
                    left: 10,
                    right: 10,
                    child: Row(
                      children: [
                        _Pill(difficultyLabel(quest.difficulty), difficultyBackground(quest.difficulty), difficultyForeground(quest.difficulty)),
                        const SizedBox(width: 6),
                        _Pill(frequencyLabel(quest.frequency), Colors.black.withValues(alpha: 0.45), Colors.white),
                        if (quest.isStudentOnly) ...[
                          const SizedBox(width: 6),
                          const _Pill('Student', Color(0xFF6D28D9), Colors.white),
                        ],
                      ],
                    ),
                  ),
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(999)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.access_time, size: 12, color: Colors.white),
                          const SizedBox(width: 4),
                          Text('${quest.estimatedMinutes} min', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                        ],
                      ),
                    ),
                  ),
                  if (isCompleted)
                    const Center(
                      child: CircleAvatar(radius: 19, backgroundColor: Colors.white, child: Icon(Icons.check_circle, color: Color(0xFF22C55E), size: 32)),
                    ),
                  if (isLocked)
                    Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.lock, color: Colors.white, size: 28),
                          if (opensAt != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Opens ${formatQuestDate(opensAt)}',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
                            ),
                          ],
                          if (rewardLocked) ...[
                            const SizedBox(height: 4),
                            const Text(
                              'Unlock with a reward',
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
                            ),
                          ],
                        ],
                      ),
                    ),
                  Positioned(
                    left: 12,
                    bottom: 10,
                    right: 12,
                    child: Text(
                      quest.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15.5),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              // On a narrow card (small phone or large text) the place name
              // gets its own line, so the rewards and button don't squeeze
              // it down to "...".
              child: LayoutBuilder(builder: (context, constraints) {
                final place = Row(
                  children: [
                    Icon(Icons.location_on, size: 13, color: colors.textSecondary),
                    const SizedBox(width: 3),
                    Expanded(
                      child: Text(
                        quest.locationName.isNotEmpty ? quest.locationName : (quest.isQuiz ? 'Answer anywhere' : ''),
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: colors.textSecondary),
                      ),
                    ),
                  ],
                );
                final stacked = constraints.maxWidth < MediaQuery.textScalerOf(context).scale(300);
                if (!stacked) return Row(children: [Expanded(child: place), ..._rewardsAndAction(colors, isCompleted, isLocked)]);
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    place,
                    const SizedBox(height: 8),
                    Row(children: _rewardsAndAction(colors, isCompleted, isLocked, pushRight: true)),
                  ],
                );
              }),
            ),
          ],
        ),
      ),
    );
  }

  /// XP, points and the Go/Locked button (or "Done").
  List<Widget> _rewardsAndAction(AppColors colors, bool isCompleted, bool isLocked, {bool pushRight = false}) {
    return [
      if (!pushRight) const SizedBox(width: 8),
      const Icon(Icons.bolt, size: 13, color: Color(0xFFD97706)),
      const SizedBox(width: 3),
      Text('${quest.xpReward} XP', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFFD97706))),
      const SizedBox(width: 8),
      const Icon(Icons.star, size: 13, color: Color(0xFF2563EB)),
      const SizedBox(width: 3),
      Text('${quest.points}pts', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF2563EB))),
      if (pushRight) const Spacer() else const SizedBox(width: 8),
      if (isCompleted)
        const Row(mainAxisSize: MainAxisSize.min, children: [
          Text('Done', style: TextStyle(color: Color(0xFF15803D), fontWeight: FontWeight.w800, fontSize: 12)),
          SizedBox(width: 3),
          Icon(Icons.check_circle, size: 14, color: Color(0xFF15803D)),
        ])
      else
        ElevatedButton(
          onPressed: isLocked ? null : onTap,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.brandGreen,
            disabledBackgroundColor: colors.progressTrack,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
            minimumSize: const Size(0, 0),
          ),
          child: Text(
            isLocked ? 'Locked' : 'Go',
            style: TextStyle(color: isLocked ? colors.textSecondary : Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
          ),
        ),
    ];
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.label, this.background, this.textColor);
  final String label;
  final Color background;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
      child: Text(label, style: TextStyle(color: textColor, fontSize: 11, fontWeight: FontWeight.w800)),
    );
  }
}
