import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'count_up_text.dart';
import 'event_bits.dart' show formatCount;
import 'framed_avatar.dart';
import 'game_button.dart';
import 'game_card.dart';
import 'rank_art.dart';

/// "Your rank" on the leaderboard (DESIGN.md, "Leaderboard"; Level 2): the
/// player's place, avatar, name and score, how they compare with everyone
/// ranked ("Top 4% of 120 explorers"), and how they moved since their last
/// visit on this device. A guest is asked to save their account; a player
/// with no rank yet is pointed at a quest.
class YourRankCard extends StatelessWidget {
  const YourRankCard.ranked({
    super.key,
    required int this.rank,
    required int this.total,
    required int this.score,
    required String this.name,
    required String this.initial,
    required Color this.avatarColor,
    this.unit = 'pts',
    this.photoBase64,
    this.frameId,
    this.movement,
    this.countUp = false,
    this.onTap,
  })  : onSave = null,
        onFindQuest = null,
        message = null;

  const YourRankCard.guest({super.key, required VoidCallback this.onSave})
      : rank = null,
        total = null,
        score = null,
        name = null,
        initial = null,
        avatarColor = null,
        unit = 'pts',
        photoBase64 = null,
        frameId = null,
        movement = null,
        countUp = false,
        onTap = null,
        onFindQuest = null,
        message = null;

  const YourRankCard.unranked({super.key, required String this.message, this.onFindQuest})
      : rank = null,
        total = null,
        score = null,
        name = null,
        initial = null,
        avatarColor = null,
        unit = 'pts',
        photoBase64 = null,
        frameId = null,
        movement = null,
        countUp = false,
        onTap = null,
        onSave = null;

  final int? rank;

  /// How many players are ranked on this tab and period.
  final int? total;
  final int? score;
  final String unit;
  final String? name;
  final String? initial;
  final Color? avatarColor;
  final String? photoBase64;
  final String? frameId;

  /// Places gained (positive) or lost (negative) since the rank this device
  /// saw last time; null on the first visit.
  final int? movement;
  final bool countUp;
  final VoidCallback? onTap;
  final VoidCallback? onSave;
  final VoidCallback? onFindQuest;
  final String? message;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    if (onSave != null) return _guest(colors);
    if (rank == null) return _unranked(colors);
    return _ranked(context, colors);
  }

  Widget _ranked(BuildContext context, AppColors colors) {
    final rank = this.rank!;
    final total = this.total!;
    final medal = AppColors.rankMedal(rank);
    final champion = rank == 1;
    // "Top 4% of 120 explorers" once there are enough players for a
    // percentage to mean something; otherwise just the count.
    final percent = ((rank / total) * 100).ceil().clamp(1, 100);
    final standing = total >= 5
        ? 'Top $percent% of ${formatCount(total)} explorers'
        : 'Out of $total ${total == 1 ? 'explorer' : 'explorers'}';
    final movement = this.movement;
    final scoreStyle = TextStyle(color: colors.pointsText, fontWeight: FontWeight.w900, fontSize: 15);

    final rankText = Text(
      '#$rank',
      maxLines: 1,
      style: TextStyle(color: champion ? colors.textPrimary : colors.accentText, fontWeight: FontWeight.w900, fontSize: 28, height: 1),
    );

    return GameCard(
      onTap: onTap,
      accent: champion ? AppColors.treasureGoldDeep : (medal ?? AppColors.brandGreen),
      padding: const EdgeInsets.all(14),
      semanticLabel: 'Your rank: $rank. $score ${unit == 'pts' ? 'points' : unit}. $standing.'
          '${movement == null || movement == 0 ? '' : ' ${movement > 0 ? 'Up' : 'Down'} ${movement.abs()} since your last visit.'}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Your rank', style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w800, fontSize: 13)),
          const SizedBox(height: 8),
          Row(
            children: [
              // The place: a crown over it for #1.
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 52, maxWidth: 76),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (champion) ...[const CrownMark(size: 16), const SizedBox(height: 3)],
                    FittedBox(fit: BoxFit.scaleDown, child: rankText),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: medal ?? colors.cardBorder, width: medal == null ? 1 : 2.5),
                ),
                child: FramedAvatar(
                  frameId: frameId,
                  photoBase64: photoBase64,
                  initial: initial!,
                  backgroundColor: avatarColor!,
                  radius: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'You · $name',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w800, fontSize: 14.5),
                    ),
                    Row(
                      children: [
                        countUp ? CountUpText(score!, style: scoreStyle, format: formatCount) : Text(formatCount(score!), style: scoreStyle),
                        Text(' $unit', style: scoreStyle.copyWith(fontWeight: FontWeight.w700, fontSize: 12.5)),
                      ],
                    ),
                    Text(standing, style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w700, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
          if (movement != null && movement != 0) ...[
            const SizedBox(height: 10),
            _MovementChip(movement: movement),
          ],
        ],
      ),
    );
  }

  Widget _guest(AppColors colors) {
    return GameCard(
      accent: colors.warningText,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _IconTile(icon: Icons.leaderboard_rounded, background: colors.warningBackground, color: colors.warningText),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Save your account to join the leaderboard', style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w800, fontSize: 14.5)),
                    const SizedBox(height: 2),
                    Text(
                      'Guests play without a rank. Link Google or an email and your points count here.',
                      style: TextStyle(color: colors.textSecondary, fontSize: 12, height: 1.35),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GameButton(label: 'Save my progress', icon: Icons.cloud_upload_outlined, onPressed: onSave),
        ],
      ),
    );
  }

  Widget _unranked(AppColors colors) {
    final onFindQuest = this.onFindQuest;
    return GameCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _IconTile(icon: Icons.flag_rounded, background: colors.successBackground, color: colors.accentText),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Your rank', style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w800, fontSize: 13)),
                    Text(message!, style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w800, fontSize: 14)),
                  ],
                ),
              ),
            ],
          ),
          if (onFindQuest != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: GameButton.compact(label: 'Find a quest', icon: Icons.flag_rounded, onPressed: onFindQuest),
            ),
          ],
        ],
      ),
    );
  }
}

/// "▲ 2 since your last visit" in success green, or down in error red.
class _MovementChip extends StatelessWidget {
  const _MovementChip({required this.movement});

  final int movement;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final up = movement > 0;
    final fg = up ? colors.successText : colors.errorText;
    final bg = up ? colors.successBackground : colors.errorBackground;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(up ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded, size: 14, color: fg),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              '${up ? 'Up' : 'Down'} ${movement.abs()} since your last visit',
              style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

class _IconTile extends StatelessWidget {
  const _IconTile({required this.icon, required this.background, required this.color});

  final IconData icon;
  final Color background;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(14)),
      child: Icon(icon, color: color, size: 20),
    );
  }
}
