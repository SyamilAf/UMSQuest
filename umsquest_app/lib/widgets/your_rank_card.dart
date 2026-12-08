import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'count_up_text.dart';
import 'event_bits.dart' show formatCount, unitLabel, unitWord;
import 'framed_avatar.dart';
import 'game_button.dart';
import 'game_card.dart';
import 'game_stat_tile.dart' show GameCoin;
import 'rank_art.dart';
import 'app_icon.dart';
import '../models/localized_text.dart';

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
        ? tr('Top $percent% of ${formatCount(total)} explorers', '$percent% teratas daripada ${formatCount(total)} penjelajah')
        : tr('Out of $total ${total == 1 ? 'explorer' : 'explorers'}', 'Daripada $total penjelajah');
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
      semanticLabel: tr(
        'Your rank: $rank. $score ${unitWord(unit)}. $standing.'
            '${movement == null || movement == 0 ? '' : ' ${movement > 0 ? 'Up' : 'Down'} ${movement.abs()} since your last visit.'}',
        'Kedudukan anda: $rank. $score ${unitWord(unit)}. $standing.'
            '${movement == null || movement == 0 ? '' : ' ${movement > 0 ? 'Naik' : 'Turun'} ${movement.abs()} sejak lawatan terakhir anda.'}',
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('Your rank', 'Kedudukan anda'), style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w800, fontSize: 13)),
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
                      tr('You · $name', 'Anda · $name'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w800, fontSize: 14.5),
                    ),
                    Row(
                      children: [
                        countUp ? CountUpText(score!, style: scoreStyle, format: formatCount) : Text(formatCount(score!), style: scoreStyle),
                        Text(' ${unitLabel(unit)}', style: scoreStyle.copyWith(fontWeight: FontWeight.w700, fontSize: 12.5)),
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
              GameCoin(icon: Icons.leaderboard_rounded, gem: colors.streakGem, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr('Save your account to join the leaderboard', 'Simpan akaun anda untuk menyertai carta kedudukan'), style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w800, fontSize: 14.5)),
                    const SizedBox(height: 2),
                    Text(
                      tr('Guests play without a rank. Link Google or an email and your points count here.', 'Tetamu bermain tanpa kedudukan. Pautkan Google atau e-mel dan mata anda akan dikira di sini.'),
                      style: TextStyle(color: colors.textSecondary, fontSize: 12, height: 1.35),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GameButton(label: tr('Save my progress', 'Simpan kemajuan saya'), icon: Icons.cloud_upload_outlined, onPressed: onSave),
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
              GameCoin(icon: Icons.flag_rounded, gem: AppColors.brandGreen, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr('Your rank', 'Kedudukan anda'), style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w800, fontSize: 13)),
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
              child: GameButton.compact(label: tr('Find a quest', 'Cari misi'), icon: Icons.flag_rounded, onPressed: onFindQuest),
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
          AppIcon(up ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded, size: 14, color: fg),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              tr('${up ? 'Up' : 'Down'} ${movement.abs()} since your last visit', '${up ? 'Naik' : 'Turun'} ${movement.abs()} sejak lawatan terakhir anda'),
              style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
