import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/game_motion.dart';
import 'event_bits.dart' show formatCount, unitLabel, unitWord;
import 'framed_avatar.dart';
import 'game_button.dart';
import 'game_card.dart';
import 'game_pressable.dart';
import 'game_progress_bar.dart';
import 'app_icon.dart';
import 'game_stat_tile.dart' show GameCoin;
import '../models/localized_text.dart';

/// One player from #4 down (DESIGN.md, "Leaderboard rows"; Level 2): a
/// raised card (the nav tiles' look) standing on an edge in the theme
/// colour that drops when pressed, with the squash and a selection haptic;
/// it opens the player popup. On it the place on a slate 3D coin, their
/// avatar, their name and score, "Lv.N · title", and a glossy bar towards
/// their next title.
///
/// The player's own row ([isMe]) is picked out in treasure gold: a gold
/// rim, edge and glow, a gold wash, a gold place coin, and "You · name".
/// No crown: that is for #1 only, who stands on the podium.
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
  /// Null for a private player, whose level isn't shared.
  final int? level;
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
    final shownName = isMe ? '${tr('You', 'Anda')} · ${name.trim().split(RegExp(r'\s+')).first}' : name;
    final progress = titleProgress;
    final word = unitWord(unit);

    final semantics = tr(
      'Rank $rank, ${isMe ? 'you' : name}, ${level == null ? '' : 'level $level '}$title, ${formatCount(score)} $word.'
          '${progress != null && nextTitle != null ? ' ${(progress * 100).round()}% of the way to $nextTitle.' : ''} Open profile',
      'Kedudukan $rank, ${isMe ? 'anda' : name}, ${level == null ? '' : 'tahap $level '}$title, ${formatCount(score)} $word.'
          '${progress != null && nextTitle != null ? ' ${(progress * 100).round()}% ke arah $nextTitle.' : ''} Buka profil',
    );
    final content = Row(
      children: [
        GameCoin(text: '$rank', gem: colors.rankGem, gold: isMe, size: 34),
        const SizedBox(width: 10),
        FramedAvatar(frameId: frameId, photoBase64: photoBase64, initial: initial, backgroundColor: avatarColor, radius: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                shownName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w900, fontSize: 14.5),
              ),
              Text(
                level == null ? title : tr('Lv.$level · $title', 'Tahap $level · $title'),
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
                        : GameProgressBar(value: progress, glossy: true, animate: false, color: isMe ? AppColors.treasureGoldDeep : null),
                  ),
                  const SizedBox(width: 10),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: formatCount(score),
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                        ),
                        TextSpan(
                          text: ' ${unitLabel(unit)}',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 11),
                        ),
                      ],
                    ),
                    maxLines: 1,
                    style: TextStyle(color: colors.pointsText),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );

    // The theme colour's edge (the nav tiles'), or treasure gold on the
    // player's own row.
    final rim = isMe ? AppColors.treasureGoldDeep : Color.lerp(colors.cardBorder, AppColors.brandGreen, colors.isDark ? 0.35 : 0.3)!;
    final edge = isMe ? Color.lerp(AppColors.treasureGoldDeep, Colors.black, colors.isDark ? 0.2 : 0.05)! : rim;
    final top = isMe ? Color.lerp(colors.cardBackground, AppColors.treasureGoldLight, colors.isDark ? 0.14 : 0.4)! : colors.cardGloss.first;
    Widget face(BuildContext context, bool pressed) => AnimatedContainer(
      duration: GameMotion.of(context, GameMotion.press),
      curve: GameMotion.arrive,
      // It sinks onto its edge while pressed; its height never changes.
      margin: EdgeInsets.only(top: pressed ? 3 : 0, bottom: pressed ? 0 : 3),
      padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: rim, width: isMe ? 1.5 : 1.2),
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [top, colors.cardBackground]),
        boxShadow: [
          BoxShadow(color: edge, offset: Offset(0, pressed ? 1 : 4)),
          if (isMe)
            BoxShadow(
              color: AppColors.treasureGold.withValues(alpha: colors.isDark ? 0.22 : 0.3),
              offset: const Offset(0, 6),
              blurRadius: 14,
            ),
          BoxShadow(color: colors.shadow, offset: const Offset(0, 6), blurRadius: 12),
        ],
      ),
      child: content,
    );

    final onTap = this.onTap;
    if (onTap == null) return Semantics(container: true, label: semantics, excludeSemantics: true, child: face(context, false));
    return GamePressable(onTap: onTap, semanticLabel: semantics, builder: face);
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
    final prize = prizeIsBadge ? tr('badge', 'lencana') : tr('reward', 'ganjaran');
    final who = topN == 1 ? tr('The winner gets', 'Pemenang akan menerima') : tr('The top $topN get', '$topN pemain teratas akan menerima');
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
                child: const AppIcon(Icons.card_giftcard_rounded, color: AppColors.treasureInk, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      topN == 1 ? tr('A reward for the winner', 'Ganjaran untuk pemenang') : tr('Rewards for Top $topN', 'Ganjaran untuk $topN Teratas'),
                      style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w900, fontSize: 15),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tr('$eventTitle: $who a special $prize when it ends.', '$eventTitle: $who $prize istimewa apabila acara tamat.'),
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
            child: GameButton.gold(label: tr('View Rewards', 'Lihat Ganjaran'), icon: Icons.emoji_events_rounded, onPressed: onView),
          ),
        ],
      ),
    );
  }
}
