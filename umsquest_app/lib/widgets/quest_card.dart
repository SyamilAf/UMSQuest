import 'package:flutter/material.dart';

import '../models/campus_quest.dart';
import '../theme/app_colors.dart';
import 'campus_artwork.dart';
import 'campus_theme.dart';
import 'game_button.dart';
import 'game_card.dart';
import 'app_icon.dart';
import '../models/localized_text.dart';

/// The quest card used both on the dashboard's "Today's Quests" and the
/// full Quests tab list -- one shared widget so the two never drift apart
/// (DESIGN.md, "Quest card"; owner's layout, 2026-12-07).
///
/// A horizontal glossy [GameCard]: the quest's picture on the left (the
/// cover photo the organiser uploaded, or the theme gradient with its
/// contour pattern, [CampusArtwork]) fading into a panel in the quest
/// theme's deep colour, which carries the name, the XP and points, the
/// time, and the gold action button ([actionLabel]: "Play" on the Quests
/// tab, "Go" on the dashboard; the same size and style everywhere). The
/// card glows in the theme colour and squashes when pressed. Picture and
/// panel look the same in light and dark mode (content, not chrome).
///
/// [featured]: the Quests tab's next quest (its hero): a treasure-gold edge
/// and glow, and its Play button shines once and keeps its sparkle.
class QuestCard extends StatelessWidget {
  const QuestCard({
    super.key,
    required this.quest,
    this.onTap,
    this.featured = false,
    this.actionLabel,
  });

  final CampusQuest quest;
  final VoidCallback? onTap;
  final bool featured;
  /// The button's text; null = "Play".
  final String? actionLabel;
  String get _actionText => actionLabel ?? tr('Play', 'Main');

  @override
  Widget build(BuildContext context) {
    final style = campusThemeStyle(quest.theme);
    final isCompleted = quest.state == 'completed';
    final isLocked = quest.state == 'locked';
    final opensAt = isLocked && quest.isScheduled() ? quest.startAt : null;
    final rewardLocked = isLocked && opensAt == null && quest.requiresRewardId != null;
    // The panel: the theme's deep colour, a little lighter at the top left.
    // White text reads at 4.6:1 or more on every theme (mosque is the
    // lightest).
    final panelStart = Color.lerp(style.gradient.last, style.gradient.first, 0.14)!;
    final panelEnd = Color.lerp(style.gradient.last, Colors.black, 0.2)!;

    final state = isCompleted
        ? tr('Done', 'Selesai')
        : isLocked
            ? (opensAt != null ? tr('Locked, opens ${formatQuestDate(opensAt)}', 'Dikunci, dibuka ${formatQuestDate(opensAt)}') : tr('Locked', 'Dikunci'))
            : _actionText;

    return GameCard(
      onTap: onTap,
      accent: featured ? AppColors.treasureGold : style.gradient.first,
      borderColor: featured ? AppColors.treasureGold : null,
      padding: EdgeInsets.zero,
      semanticLabel: tr(
        '${quest.name}. ${difficultyLabel(quest.difficulty)}, ${quest.estimatedMinutes} min. '
            '${quest.xpReward} XP, ${quest.points} points. $state',
        '${quest.name}. ${difficultyLabel(quest.difficulty)}, ${quest.estimatedMinutes} min. '
            '${quest.xpReward} XP, ${quest.points} mata. $state',
      ),
      child: LayoutBuilder(builder: (context, constraints) {
        final width = constraints.maxWidth;
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final picture = (width * 0.32).clamp(100.0, 150.0);
        final panel = width - picture - 16;
        // Roomy: the time sits beside the name. Wide: the button sits
        // beside the text. Otherwise each gets its own line.
        final timeBeside = panel >= 200 * scale;
        final buttonBeside = panel >= 224 * scale;

        final time = _Pill(
          icon: Icons.access_time_rounded,
          label: '${quest.estimatedMinutes} min',
          background: Colors.black.withValues(alpha: 0.32),
        );
        final title = Text(
          quest.name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
            fontSize: 16.5,
            height: 1.2,
            shadows: [Shadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 4, offset: const Offset(0, 1))],
          ),
        );
        final rewards = Wrap(
          spacing: 12,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _Reward(icon: Icons.bolt_rounded, iconColor: AppColors.treasureGold, label: '+${quest.xpReward} XP'),
            _Reward(icon: Icons.star_rounded, iconColor: AppColors.pointsOnDark, label: tr('+${quest.points} pts', '+${quest.points} mata')),
            if (_inProgress) _Pill(label: tr('${quest.completedCheckpointCount} of ${quest.requiredCheckpointCount}', '${quest.completedCheckpointCount} daripada ${quest.requiredCheckpointCount}'), background: AppColors.brandGreenBright.withValues(alpha: 0.85)),
          ],
        );
        final note = opensAt != null
            ? tr('Opens ${formatQuestDate(opensAt)}', 'Dibuka ${formatQuestDate(opensAt)}')
            : rewardLocked
                ? tr('Unlock with a reward', 'Buka dengan ganjaran')
                : null;
        final text = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (timeBeside)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: title),
                  if (!buttonBeside) ...[const SizedBox(width: 8), time],
                ],
              )
            else
              title,
            const SizedBox(height: 8),
            rewards,
            if (note != null) ...[
              const SizedBox(height: 6),
              Text(
                note,
                style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontWeight: FontWeight.w700, fontSize: 12),
              ),
            ],
          ],
        );
        final action = _action(isCompleted, isLocked);

        return Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [panelStart, panelEnd]),
                ),
              ),
            ),
            Positioned.fill(
              child: CampusContours(seed: CampusArtwork.seedOf(quest.id) + 3, color: Colors.white.withValues(alpha: 0.06)),
            ),
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: picture + 36,
              child: _Picture(quest: quest, locked: isLocked, completed: isCompleted, visibleWidth: picture),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 118),
              child: Padding(
                padding: EdgeInsets.fromLTRB(picture + 4, 12, 12, 12),
                child: buttonBeside
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(child: text),
                          const SizedBox(width: 8),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [time, const SizedBox(height: 12), action],
                          ),
                        ],
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          text,
                          const SizedBox(height: 10),
                          // The time (when it isn't beside the name) shares
                          // the button's row when they fit, so the card
                          // stays short; otherwise it sits above the button.
                          if (timeBeside)
                            Align(alignment: Alignment.centerRight, child: action)
                          else
                            OverflowBar(
                              alignment: MainAxisAlignment.spaceBetween,
                              overflowAlignment: OverflowBarAlignment.end,
                              overflowSpacing: 8,
                              spacing: 8,
                              children: [time, action],
                            ),
                        ],
                      ),
              ),
            ),
          ],
        );
      }),
    );
  }

  bool get _inProgress {
    final done = quest.completedCheckpointCount;
    return quest.state != 'completed' &&
        quest.state != 'locked' &&
        quest.checkpoints.isNotEmpty &&
        done > 0 &&
        done < quest.requiredCheckpointCount;
  }

  /// The gold button (the same size and style on every card), or "Done" /
  /// "Locked" in its place.
  Widget _action(bool isCompleted, bool isLocked) {
    if (isCompleted) {
      return _StatePill(icon: Icons.check_circle_rounded, label: tr('Done', 'Selesai'), done: true);
    }
    if (isLocked) {
      return _StatePill(icon: Icons.lock_rounded, label: tr('Locked', 'Dikunci'), done: false);
    }
    final play = actionLabel == null;
    return GameButton.gold(
      label: _actionText,
      onPressed: onTap,
      icon: play ? Icons.play_arrow_rounded : Icons.chevron_right_rounded,
      iconAfter: !play,
      shine: featured,
      sparkle: featured,
    );
  }
}

/// The picture: the uploaded cover photo or the theme artwork, fading out
/// on its right so the panel shows through (no seam). Difficulty (and Student) on its top left;
/// a tick when done, a lock when locked.
class _Picture extends StatelessWidget {
  const _Picture({
    required this.quest,
    required this.locked,
    required this.completed,
    required this.visibleWidth,
  });

  final CampusQuest quest;
  final bool locked;
  final bool completed;

  /// How much of the picture shows before the fade.
  final double visibleWidth;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        LayoutBuilder(builder: (context, constraints) {
          final solid = constraints.maxWidth <= 0 ? 0.6 : ((visibleWidth - 24) / constraints.maxWidth).clamp(0.3, 0.9);
          return ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) => LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: const [Colors.white, Colors.white, Colors.transparent],
              stops: [0, solid, 1],
            ).createShader(rect),
            child: Stack(
              fit: StackFit.expand,
              children: [
                CampusArtwork(
                  theme: quest.theme,
                  seed: CampusArtwork.seedOf(quest.id),
                  photo: quest.coverThumbBytes,
                  iconSize: 40,
                ),
                if (locked) ColoredBox(color: Colors.black.withValues(alpha: 0.45)),
              ],
            ),
          );
        }),
        Positioned(
          top: 8,
          left: 8,
          right: 8,
          child: Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              _Pill(
                label: difficultyLabel(quest.difficulty),
                background: difficultyBackground(quest.difficulty),
                foreground: difficultyForeground(quest.difficulty),
              ),
              if (quest.isStudentOnly) _Pill(label: tr('Student', 'Pelajar'), background: AppColors.studentFill),
            ],
          ),
        ),
        if (completed || locked)
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: visibleWidth,
            child: Center(
              child: completed
                  ? const CircleAvatar(
                      radius: 17,
                      backgroundColor: Colors.white,
                      child: AppIcon(Icons.check_circle, color: AppColors.brandGreenBright, size: 30),
                    )
                  : const AppIcon(Icons.lock_rounded, color: Colors.white, size: 26),
            ),
          ),
      ],
    );
  }
}

/// "+40 XP" with its icon, in white on the panel.
class _Reward extends StatelessWidget {
  const _Reward({required this.icon, required this.iconColor, required this.label});

  final IconData icon;
  final Color iconColor;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppIcon(icon, size: 16, color: iconColor),
        const SizedBox(width: 3),
        Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
      ],
    );
  }
}

/// "Done" (white, success green) or "Locked" (dark glass) where the
/// button would be, as tall as the button.
class _StatePill extends StatelessWidget {
  const _StatePill({required this.icon, required this.label, required this.done});

  final IconData icon;
  final String label;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final fg = done ? AppColors.successInk : Colors.white;
    return Container(
      constraints: const BoxConstraints(minHeight: 40),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: done ? Colors.white.withValues(alpha: 0.94) : Colors.black.withValues(alpha: 0.32),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: done ? 0 : 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(icon, size: 16, color: fg),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(color: fg, fontWeight: FontWeight.w900, fontSize: 13.5)),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.background, this.foreground = Colors.white, this.icon});

  final String label;
  final Color background;
  final Color foreground;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            AppIcon(icon, size: 12, color: foreground),
            const SizedBox(width: 4),
          ],
          Text(label, style: TextStyle(color: foreground, fontSize: 11, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}
