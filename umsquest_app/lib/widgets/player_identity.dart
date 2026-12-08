import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'framed_avatar.dart';
import 'game_progress_bar.dart';
import 'app_icon.dart';
import '../models/localized_text.dart';

/// Who a player is, shown the same way everywhere (DESIGN.md, "Player
/// identity"): their avatar with a gold level badge, their earned title,
/// whether they're a UMS student or a campus visitor, and their rank. Drawn
/// on the header gradient.
///
/// - [PlayerIdentity.row]: the dashboard's level card. Avatar on the left,
///   title and chips beside it, the XP bar underneath.
/// - [PlayerIdentity.centered]: Profile's header and the leaderboard's
///   player card. Avatar on top, then name, title and chips.
///
/// The title is the player's highest earned title ("Explorer" before the
/// first one); the level is the badge on the avatar and, with XP, the
/// line above the bar. It's never spelled out twice.
class PlayerIdentity extends StatelessWidget {
  const PlayerIdentity.row({
    super.key,
    required this.isStudent,
    required this.level,
    required this.title,
    required this.initial,
    this.photoBase64,
    this.frameId,
    this.rank,
    this.onRankTap,
    this.xpIntoLevel,
    this.xpForLevel,
  })  : centered = false,
        name = null,
        bio = null,
        ringColor = null;

  const PlayerIdentity.centered({
    super.key,
    required this.isStudent,
    required this.level,
    required this.title,
    required this.initial,
    required this.name,
    this.photoBase64,
    this.frameId,
    this.rank,
    this.onRankTap,
    this.bio,
    this.ringColor,
  })  : centered = true,
        xpIntoLevel = null,
        xpForLevel = null;

  final bool centered;
  final bool isStudent;
  final int level;
  final String title;
  final String initial;
  final String? name;
  final String? photoBase64;
  final String? frameId;

  /// Leaderboard place; no rank chip while null (guests, loading, no
  /// entry yet).
  final int? rank;

  /// Makes the rank chip a button (the dashboard opens Ranks).
  final VoidCallback? onRankTap;
  final int? xpIntoLevel;
  final int? xpForLevel;
  final String? bio;

  /// A coloured ring around the avatar (the leaderboard card uses the
  /// player's medal colour).
  final Color? ringColor;

  @override
  Widget build(BuildContext context) {
    final avatarRadius = centered ? 44.0 : 30.0;
    Widget avatar = FramedAvatar(
      frameId: frameId,
      photoBase64: photoBase64,
      initial: initial,
      backgroundColor: AppColors.avatarFill(isStudent: isStudent),
      radius: avatarRadius,
    );
    final ring = ringColor;
    if (ring != null) {
      avatar = Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: ring, width: 3)),
        child: avatar,
      );
    } else {
      // The glow ring: a thin light rim and a soft treasure-gold glow.
      avatar = Container(
        padding: const EdgeInsets.all(2.5),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withValues(alpha: 0.45), width: 2),
          boxShadow: [BoxShadow(color: AppColors.treasureGold.withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 4))],
        ),
        child: avatar,
      );
    }
    avatar = Stack(
      clipBehavior: Clip.none,
      children: [
        avatar,
        Positioned(right: -4, bottom: -4, child: _LevelBadge(level: level, size: centered ? 30 : 24)),
      ],
    );

    final titleLine = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const AppIcon(Icons.workspace_premium, size: 16, color: AppColors.treasureGold),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: centered ? TextAlign.center : TextAlign.start,
            style: TextStyle(
              color: centered ? AppColors.treasureGold : Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: centered ? 14 : 17,
              height: 1.2,
            ),
          ),
        ),
      ],
    );

    final chips = Wrap(
      alignment: centered ? WrapAlignment.center : WrapAlignment.start,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        _IdentityChip(
          icon: isStudent ? Icons.school : Icons.public,
          label: isStudent ? tr('UMS Student', 'Pelajar UMS') : tr('Campus Visitor', 'Pelawat Kampus'),
        ),
        if (rank != null) _RankChip(rank: rank!, onTap: onRankTap),
      ],
    );

    final semantics = '${name != null ? '$name, ' : ''}$title, ${tr('level', 'tahap')} $level';

    if (centered) {
      final bio = this.bio;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(label: semantics, image: true, excludeSemantics: true, child: avatar),
          const SizedBox(height: 12),
          Text(
            name ?? '',
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900, height: 1.2),
          ),
          const SizedBox(height: 4),
          titleLine,
          const SizedBox(height: 8),
          chips,
          if (bio != null && bio.isNotEmpty) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                bio,
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white.withValues(alpha: 0.86), fontSize: 12.5, height: 1.4),
              ),
            ),
          ],
        ],
      );
    }

    final xpInto = xpIntoLevel;
    final xpFor = xpForLevel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Semantics(label: semantics, image: true, excludeSemantics: true, child: avatar),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [titleLine, const SizedBox(height: 4), chips],
              ),
            ),
          ],
        ),
        if (xpInto != null && xpFor != null && xpFor > 0) ...[
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Text(
                  tr('Level $level', 'Tahap $level'),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                tr('$xpInto / $xpFor XP to Level ${level + 1}', '$xpInto / $xpFor XP ke Tahap ${level + 1}'),
                style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontWeight: FontWeight.w600, fontSize: 12.5),
              ),
            ],
          ),
          const SizedBox(height: 8),
          GameProgressBar(value: xpInto / xpFor, onDark: true, chunky: true, semanticsLabel: tr('XP to level ${level + 1}', 'XP ke tahap ${level + 1}')),
        ],
      ],
    );
  }
}

/// The level number on a small treasure-gold coin, worn on the avatar.
class _LevelBadge extends StatelessWidget {
  const _LevelBadge({required this.level, required this.size});

  final int level;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.treasureGoldLight, AppColors.treasureGoldDeep],
        ),
        border: Border.all(color: Colors.white, width: 2),
      ),
      alignment: Alignment.center,
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: FittedBox(
          child: Text(
            '$level',
            style: TextStyle(color: AppColors.treasureInk, fontWeight: FontWeight.w900, fontSize: size * 0.5, height: 1),
          ),
        ),
      ),
    );
  }
}

class _IdentityChip extends StatelessWidget {
  const _IdentityChip({required this.icon, required this.label, this.iconColor, this.trailing});

  final IconData icon;
  final String label;
  final Color? iconColor;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final trailing = this.trailing;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(icon, size: 14, color: iconColor ?? Colors.white),
          const SizedBox(width: 5),
          Flexible(
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// "Rank #N", with the medal colour for the top three. When [onTap] is
/// set it opens the leaderboard, with a 48 px tall tap area.
class _RankChip extends StatelessWidget {
  const _RankChip({required this.rank, this.onTap});

  final int rank;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final chip = _IdentityChip(
      icon: Icons.leaderboard,
      label: tr('Rank #$rank', 'Kedudukan #$rank'),
      iconColor: AppColors.rankMedal(rank) ?? AppColors.treasureGold,
      trailing: onTap == null ? null : const AppIcon(Icons.chevron_right, size: 15, color: Colors.white),
    );
    final tap = onTap;
    if (tap == null) return Semantics(label: tr('Rank $rank on the leaderboard', 'Kedudukan ke-$rank dalam carta kedudukan'), excludeSemantics: true, child: chip);
    return Semantics(
      button: true,
      label: tr('Rank $rank on the leaderboard. Open Ranks.', 'Kedudukan ke-$rank dalam carta kedudukan. Buka Kedudukan.'),
      excludeSemantics: true,
      child: InkWell(
        onTap: tap,
        borderRadius: BorderRadius.circular(999),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Center(widthFactor: 1, child: chip),
        ),
      ),
    );
  }
}
