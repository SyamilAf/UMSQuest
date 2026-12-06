import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'event_bits.dart' show formatCount;
import 'framed_avatar.dart';
import 'game_button.dart';
import 'game_card.dart';
import 'game_progress_bar.dart';

/// One player from #4 down (DESIGN.md, "Leaderboard rows"; Level 2): the
/// rank badge, their avatar, their name and score, "Lv.N · title", and a
/// thin bar towards their next title. Squashes when pressed (with a
/// selection haptic) and opens the player popup.
///
/// The player's own row ([isMe]) is picked out in treasure gold: a gold
/// edge and glow and a gold rank badge, and "You · name". No crown: that is
/// for #1 only, who stands on the podium.
class LeaderboardRow extends StatelessWidget {
  const LeaderboardRow({
    super.key,
    required this.rank,
    required this.name,
    required this.initial,
    required this.avatarColor,
    required this.score,
    required this.level,
    required this.title,
    this.unit = 'pts',
    this.titleProgress,
    this.nextTitle,
    this.photoBase64,
    this.frameId,
    this.isMe = false,
    this.onTap,
  });

  final int rank;
  final String name;
  final String initial;
  final Color avatarColor;
  final int score;
  final String unit;
  final int level;
  final String title;

  /// How far the player is from their current title to the next one (0 to
  /// 1; 1 once they hold the highest). Null: no titles exist, so no bar.
  final double? titleProgress;

  /// The title the bar leads to, for screen readers.
  final String? nextTitle;
  final String? photoBase64;
  final String? frameId;
  final bool isMe;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final shownName = isMe ? 'You · ${name.trim().split(RegExp(r'\s+')).first}' : name;
    final progress = titleProgress;
    final unitWord = unit == 'pts' ? 'points' : unit;

    return GameCard(
      onTap: onTap,
      accent: isMe ? AppColors.treasureGold : null,
      borderColor: isMe ? AppColors.treasureGoldDeep : null,
      radius: 18,
      padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
      semanticLabel: 'Rank $rank, ${isMe ? 'you' : name}, level $level $title, ${formatCount(score)} $unitWord.'
          '${progress != null && nextTitle != null ? ' ${(progress * 100).round()}% of the way to $nextTitle.' : ''} Open profile',
      child: Row(
        children: [
          _RankBadge(rank: rank, mine: isMe),
          const SizedBox(width: 10),
          FramedAvatar(
            frameId: frameId,
            photoBase64: photoBase64,
            initial: initial,
            backgroundColor: avatarColor,
            radius: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  shownName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w800, fontSize: 14),
                ),
                Text(
                  'Lv.$level · $title',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w700, fontSize: 12),
                ),
                const SizedBox(height: 4),
                // The bar towards the next title, with the score beside it,
                // so the name and title get the card's full width.
                Row(
                  children: [
                    Expanded(
                      child: progress == null
                          ? const SizedBox.shrink()
                          : GameProgressBar(
                              value: progress,
                              slim: true,
                              animate: false,
                              color: isMe ? AppColors.treasureGoldDeep : null,
                            ),
                    ),
                    const SizedBox(width: 10),
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(text: formatCount(score), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5)),
                        TextSpan(text: ' $unit', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 11)),
                      ]),
                      maxLines: 1,
                      style: TextStyle(color: colors.pointsText),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The place number in a small medallion: the subtle card colour, or
/// treasure gold on the player's own row.
class _RankBadge extends StatelessWidget {
  const _RankBadge({required this.rank, required this.mine});

  final int rank;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      width: 32,
      height: 32,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: mine ? null : colors.cardBackgroundSubtle,
        gradient: mine
            ? const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [AppColors.treasureGoldLight, AppColors.treasureGold],
              )
            : null,
        border: Border.all(color: mine ? AppColors.treasureGoldDeep : colors.cardBorder),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '$rank',
          maxLines: 1,
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            color: mine ? AppColors.treasureInk : colors.textSecondary,
            fontWeight: FontWeight.w900,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}

/// "Rewards for Top 3" (DESIGN.md, "Leaderboard"): shown under the
/// standings only while an event the player can enter is live and the
/// admin gave it prizes. A Level 2 card in treasure gold (gold means
/// achievement) with the gold "View Rewards" button, opening the event.
class PrizeBanner extends StatelessWidget {
  const PrizeBanner({
    super.key,
    required this.eventTitle,
    required this.topN,
    required this.prizeIsBadge,
    required this.onView,
  });

  final String eventTitle;
  final int topN;
  final bool prizeIsBadge;
  final VoidCallback onView;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final prize = prizeIsBadge ? 'badge' : 'reward';
    final who = topN == 1 ? 'The winner gets' : 'The top $topN get';
    return GameCard(
      accent: AppColors.treasureGold,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [AppColors.treasureGoldLight, AppColors.treasureGold],
                  ),
                  border: Border.all(color: AppColors.treasureGoldDeep, width: 1.5),
                ),
                child: const Icon(Icons.card_giftcard_rounded, color: AppColors.treasureInk, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      topN == 1 ? 'A reward for the winner' : 'Rewards for Top $topN',
                      style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w900, fontSize: 15),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$eventTitle: $who a special $prize when it ends.',
                      style: TextStyle(color: colors.textSecondary, fontSize: 12.5, height: 1.35),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: GameButton.gold(label: 'View Rewards', icon: Icons.emoji_events_rounded, onPressed: onView),
          ),
        ],
      ),
    );
  }
}
