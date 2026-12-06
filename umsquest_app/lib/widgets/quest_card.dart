import 'package:flutter/material.dart';

import '../models/campus_quest.dart';
import '../theme/app_colors.dart';
import 'campus_artwork.dart';
import 'campus_theme.dart';
import 'game_card.dart';
import 'game_button.dart';
import 'game_sparkle.dart';
import 'quest_marker.dart';

/// The quest card used both on the dashboard's "Today's Quests" and the
/// full Quests tab list -- one shared widget so the two never drift apart.
/// A glossy [GameCard] that glows in the quest's theme colour and squashes
/// when pressed; the quest name sits on the picture over a dark scrim.
///
/// The picture is the cover photo the organiser uploaded, or the quest's
/// theme gradient with a code-drawn contour pattern ([CampusArtwork]). It
/// stays the same in light and dark mode (content, not chrome); only the
/// info section below (type, place, XP, points, button) follows the mode.
///
/// [featured]: the Quests tab's next quest (its hero). The same card, so it
/// reads as one of the list, marked out by a gold eyebrow on the picture
/// ("NEXT DAILY QUEST") with two small sparkles, a taller picture, a gold
/// glow and the gold Play button in place of "Go".
class QuestCard extends StatelessWidget {
  const QuestCard({super.key, required this.quest, this.onTap, this.featured});

  final CampusQuest quest;
  final VoidCallback? onTap;

  /// The eyebrow of the featured quest; null for an ordinary card.
  final String? featured;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final style = campusThemeStyle(quest.theme);
    final isCompleted = quest.state == 'completed';
    final isLocked = quest.state == 'locked';
    final cover = quest.coverThumbBytes;
    final opensAt = isLocked && quest.isScheduled() ? quest.startAt : null;
    final rewardLocked = isLocked && opensAt == null && quest.requiresRewardId != null;

    final featured = this.featured;

    return GameCard(
      onTap: onTap,
      accent: featured != null ? AppColors.treasureGold : style.gradient.first,
      padding: EdgeInsets.zero,
      semanticLabel: featured == null ? null : '$featured: ${quest.name}, ${quest.xpReward} XP, ${quest.points} points. Play',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: featured != null ? 150 : 130,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // The photo (or theme artwork), a dark scrim so the white
                // title reads, and a light wash behind the pills.
                CampusArtwork(
                  theme: quest.theme,
                  seed: CampusArtwork.seedOf(quest.id),
                  photo: cover,
                  iconSize: 64,
                  scrim: true,
                  topWash: true,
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
                        const _Pill('Student', AppColors.studentFill, Colors.white),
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
                    child: CircleAvatar(radius: 19, backgroundColor: Colors.white, child: Icon(Icons.check_circle, color: AppColors.brandGreenBright, size: 32)),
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (featured != null) ...[
                        _FeaturedEyebrow(featured),
                        const SizedBox(height: 4),
                      ],
                      Text(
                        quest.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: featured != null ? 18 : 16, height: 1.2),
                      ),
                    ],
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
              final type = _QuestType(quest: quest, colors: colors, showProgress: !isCompleted && !isLocked);
              if (!stacked) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    type,
                    const SizedBox(height: 6),
                    Row(children: [Expanded(child: place), ..._rewardsAndAction(colors, isCompleted, isLocked)]),
                  ],
                );
              }
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  type,
                  const SizedBox(height: 6),
                  place,
                  const SizedBox(height: 8),
                  Row(children: _rewardsAndAction(colors, isCompleted, isLocked, pushRight: true)),
                ],
              );
            }),
          ),
        ],
      ),
    );
  }

  /// XP, points and the Go/Locked button (or "Done").
  List<Widget> _rewardsAndAction(AppColors colors, bool isCompleted, bool isLocked, {bool pushRight = false}) {
    return [
      if (!pushRight) const SizedBox(width: 8),
      Icon(Icons.bolt, size: 13, color: colors.xpText),
      const SizedBox(width: 3),
      Text('${quest.xpReward} XP', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: colors.xpText)),
      const SizedBox(width: 8),
      Icon(Icons.star, size: 13, color: colors.pointsText),
      const SizedBox(width: 3),
      Text('${quest.points}pts', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: colors.pointsText)),
      if (pushRight) const Spacer() else const SizedBox(width: 8),
      if (featured != null && !isCompleted && !isLocked)
        GameButton.gold(label: 'Play', onPressed: onTap, shine: true)
      else if (isCompleted)
        Row(mainAxisSize: MainAxisSize.min, children: [
          Text('Done', style: TextStyle(color: colors.successText, fontWeight: FontWeight.w800, fontSize: 12)),
          const SizedBox(width: 3),
          Icon(Icons.check_circle, size: 14, color: colors.successText),
        ])
      else
        GameButton.compact(
          label: isLocked ? 'Locked' : 'Go',
          icon: isLocked ? Icons.lock_outline : null,
          onPressed: isLocked ? null : onTap,
        ),
    ];
  }
}

/// How the quest is played ("Photo Challenge", "Quiz Challenge"), and for a
/// checkpoint quest already under way, how far along it is ("2 of 4").
class _QuestType extends StatelessWidget {
  const _QuestType({required this.quest, required this.colors, required this.showProgress});

  final CampusQuest quest;
  final AppColors colors;
  final bool showProgress;

  @override
  Widget build(BuildContext context) {
    final done = quest.completedCheckpointCount;
    final needed = quest.requiredCheckpointCount;
    final inProgress = showProgress && quest.checkpoints.isNotEmpty && done > 0 && done < needed;
    return Row(
      children: [
        Icon(questCategoryIcon(quest.mode), size: 14, color: colors.accentText),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            questCategoryLabel(quest.mode),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: colors.accentText),
          ),
        ),
        if (inProgress) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(color: colors.successBackground, borderRadius: BorderRadius.circular(999)),
            child: Text(
              '$done of $needed',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: colors.successText),
            ),
          ),
        ],
      ],
    );
  }
}

/// "NEXT DAILY QUEST" in treasure gold on the picture, between two small
/// sparkles (the hero's only ones).
class _FeaturedEyebrow extends StatelessWidget {
  const _FeaturedEyebrow(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const GameSparkle(size: 9),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColors.treasureGoldLight,
              fontWeight: FontWeight.w900,
              fontSize: 11.5,
              letterSpacing: 0.8,
              shadows: [Shadow(color: Colors.black.withValues(alpha: 0.6), blurRadius: 4)],
            ),
          ),
        ),
        const SizedBox(width: 6),
        GameSparkle(size: 7, color: Colors.white.withValues(alpha: 0.85)),
      ],
    );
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
