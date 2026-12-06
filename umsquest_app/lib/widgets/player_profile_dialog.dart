import 'package:flutter/material.dart';

import '../models/badge_summary.dart';
import '../models/campus_badge.dart';
import '../models/campus_title.dart';
import '../models/leaderboard_entry.dart';
import '../services/badges_service.dart';
import '../theme/app_colors.dart';
import '../theme/game_haptics.dart';
import '../theme/game_motion.dart';
import 'badge_artwork.dart';
import 'campus_artwork.dart';
import 'framed_avatar.dart';
import 'game_button.dart';
import 'game_sparkle.dart';
import 'rank_art.dart';
import 'stat_chip.dart';

/// Opens the player popup for a leaderboard entry (DESIGN.md, "Player
/// popup"): it pops in (easeOutBack, 300 ms; a fade with reduce motion)
/// with a light haptic.
///
/// [rank] and [rankLabel] are the place on the tab being viewed ("#4 ·
/// This week"). [avatarColor] matches the avatar in the row the player was
/// tapped from. [isMe]: the player's own popup, with a note that this is
/// how others see them and, when [onOpenMyProfile] is given, a way to
/// their Profile tab.
Future<void> showPlayerProfileDialog(
  BuildContext context,
  LeaderboardEntry entry, {
  int? rank,
  String? rankLabel,
  Color? avatarColor,
  bool isMe = false,
  VoidCallback? onOpenMyProfile,
}) {
  GameHaptics.press();
  final reduced = GameMotion.reduced(context);
  return showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: Colors.black.withValues(alpha: 0.6),
    transitionDuration: reduced ? GameMotion.reducedFade : const Duration(milliseconds: 300),
    pageBuilder: (_, _, _) => PlayerProfileDialog(
      entry: entry,
      rank: rank,
      rankLabel: rankLabel,
      avatarColor: avatarColor,
      isMe: isMe,
      onOpenMyProfile: onOpenMyProfile,
    ),
    transitionBuilder: (context, animation, _, child) {
      final fade = CurvedAnimation(parent: animation, curve: GameMotion.arrive, reverseCurve: GameMotion.leave);
      if (reduced) return FadeTransition(opacity: fade, child: child);
      final pop = CurvedAnimation(parent: animation, curve: GameMotion.pop, reverseCurve: GameMotion.leave);
      return FadeTransition(
        opacity: fade,
        child: ScaleTransition(scale: Tween<double>(begin: 0.86, end: 1).animate(pop), child: child),
      );
    },
  );
}

/// The player popup: a hero header on the header gradient (the avatar with
/// its level shield, laurels and crown for the top three, name, title and
/// chips), then their points and badges, their four newest badges, and a
/// big Close button for one hand.
///
/// Everything comes from the player's public leaderboard entry, including
/// the badge summary (BadgeSummary); nobody else's `userBadges` are read.
/// A private profile shows only the avatar, name, rank and points. The
/// visibility choice is honoured here, in the app, like the photo and bio
/// the entry already carries.
class PlayerProfileDialog extends StatefulWidget {
  const PlayerProfileDialog({
    super.key,
    required this.entry,
    this.rank,
    this.rankLabel,
    this.avatarColor,
    this.isMe = false,
    this.onOpenMyProfile,
    @visibleForTesting this.badgeDefinitions,
  });

  /// Badge definitions to use instead of reading them (previews and tests).
  final List<CampusBadge>? badgeDefinitions;

  final LeaderboardEntry entry;
  final int? rank;
  final String? rankLabel;
  final Color? avatarColor;
  final bool isMe;
  final VoidCallback? onOpenMyProfile;

  @override
  State<PlayerProfileDialog> createState() => _PlayerProfileDialogState();
}

class _PlayerProfileDialogState extends State<PlayerProfileDialog> {
  late final BadgesService _badgesService = BadgesService();

  /// Badge definitions by id, once loaded (null while loading).
  Map<String, CampusBadge>? _badgeDefs;
  List<CampusTitle> _titles = const [];

  bool get _isPublic => widget.entry.profileVisibility != 'private';

  @override
  void initState() {
    super.initState();
    if (_isPublic) _load();
  }

  Future<void> _load() async {
    try {
      final titles = await _badgesService.fetchTitlesCached();
      if (mounted) setState(() => _titles = titles);
    } catch (_) {
      // The title falls back to "Explorer".
    }
    if (widget.entry.badges.ids.isEmpty && widget.entry.badges.recent.isEmpty) {
      if (mounted) setState(() => _badgeDefs = const {});
      return;
    }
    try {
      final all = widget.badgeDefinitions ?? await _badgesService.fetchAllBadgesCached();
      if (mounted) setState(() => _badgeDefs = {for (final badge in all) badge.id: badge});
    } catch (_) {
      if (mounted) setState(() => _badgeDefs = const {});
    }
  }

  void _close() => Navigator.of(context).pop();

  void _viewAll() {
    final defs = _badgeDefs ?? const {};
    final badges = [for (final id in widget.entry.badges.ids) ?defs[id]];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.of(context).cardBackground,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _AllBadgesSheet(name: _firstName(widget.entry.displayName), badges: badges),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final entry = widget.entry;
    final width = MediaQuery.sizeOf(context).width;

    return SafeArea(
      child: Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: width < 360 ? 12 : 20, vertical: 20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 30, offset: const Offset(0, 14))],
              ),
              child: Material(
                color: colors.cardBackground,
                borderRadius: BorderRadius.circular(28),
                clipBehavior: Clip.antiAlias,
                // Scrolls when the popup is taller than the screen
                // (landscape, large text, a long bio).
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Header(
                        entry: entry,
                        rank: widget.rank,
                        rankLabel: widget.rankLabel,
                        avatarColor: widget.avatarColor ?? AppColors.avatarFill(isStudent: entry.userType == 'student'),
                        title: _isPublic ? CampusTitle.nameFor(_titles, entry.totalPoints) : null,
                        isPublic: _isPublic,
                        onClose: _close,
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                        child: _body(colors),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(AppColors colors) {
    final entry = widget.entry;
    final summary = entry.badges;
    final bio = entry.bio?.trim() ?? '';
    final defs = _badgeDefs;
    final canViewAll = _isPublic && defs != null && summary.ids.any(defs.containsKey);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: StatChip(icon: Icons.star_rounded, value: '${entry.totalPoints}', label: 'Total points', tone: StatTone.points, boxed: true),
            ),
            if (_isPublic) ...[
              const SizedBox(width: 10),
              Expanded(
                child: StatChip(icon: Icons.military_tech_rounded, value: '${summary.count}', label: 'Badges', tone: StatTone.achievement, boxed: true),
              ),
            ],
          ],
        ),
        if (!_isPublic) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(color: colors.cardBackgroundSubtle, borderRadius: BorderRadius.circular(14)),
            child: Row(
              children: [
                Icon(Icons.lock_outline_rounded, size: 20, color: colors.textSecondary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'This explorer keeps their profile private',
                    style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w700, fontSize: 13.5),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (_isPublic && bio.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: colors.cardBackgroundSubtle, borderRadius: BorderRadius.circular(14)),
            child: Text(bio, style: TextStyle(fontSize: 13, height: 1.4, color: colors.textPrimary)),
          ),
        ],
        if (_isPublic) ...[
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Achievement Collection',
                  style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w900, fontSize: 15),
                ),
              ),
              if (canViewAll)
                TextButton(
                  onPressed: _viewAll,
                  style: TextButton.styleFrom(
                    foregroundColor: colors.accentText,
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: const Text('View All', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
            ],
          ),
          SizedBox(height: canViewAll ? 4 : 10),
          _Collection(summary: summary, defs: defs),
        ],
        if (widget.isMe) ...[
          const SizedBox(height: 16),
          Text(
            'This is how other explorers see you.',
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.textSecondary, fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
          if (widget.onOpenMyProfile != null) ...[
            const SizedBox(height: 10),
            GameButton.secondary(
              label: 'Edit my profile',
              icon: Icons.person_rounded,
              onPressed: () {
                _close();
                widget.onOpenMyProfile!();
              },
            ),
          ],
        ],
        const SizedBox(height: 16),
        GameButton(label: 'Close', onPressed: _close),
      ],
    );
  }
}

String _firstName(String name) {
  final parts = name.trim().split(RegExp(r'\s+'));
  return parts.isEmpty || parts.first.isEmpty ? 'Explorer' : parts.first;
}

String _initialsFor(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
  return (parts[0][0] + parts[1][0]).toUpperCase();
}

/// The hero: the header gradient (it follows the App Theme reward) with
/// its contour pattern, a gloss and three sparkles; the "Player Profile"
/// ribbon and the close button; the avatar crest; name, title and chips.
class _Header extends StatelessWidget {
  const _Header({
    required this.entry,
    required this.rank,
    required this.rankLabel,
    required this.avatarColor,
    required this.title,
    required this.isPublic,
    required this.onClose,
  });

  final LeaderboardEntry entry;
  final int? rank;
  final String? rankLabel;
  final Color avatarColor;
  final String? title;
  final bool isPublic;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final rank = this.rank;
    final student = entry.userType == 'student';
    final rankText = rank == null ? null : '#$rank${rankLabel == null ? '' : ' · $rankLabel'}';
    final title = this.title;

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.headerGradientStart, AppColors.headerGradientEnd],
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(child: CampusContours(seed: 23, color: Colors.white.withValues(alpha: 0.07))),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 110,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.white.withValues(alpha: 0.12), Colors.white.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
          ),
          const Positioned(left: 26, top: 92, child: GameSparkle(size: 11)),
          Positioned(right: 34, top: 128, child: GameSparkle(size: 8, color: Colors.white.withValues(alpha: 0.75))),
          Positioned(left: 52, top: 150, child: GameSparkle(size: 6, color: Colors.white.withValues(alpha: 0.6))),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 18),
            child: Column(
              children: [
                Row(
                  children: [
                    const SizedBox(width: 48),
                    const Expanded(child: Center(child: _Ribbon(label: 'Player Profile'))),
                    IconButton(
                      onPressed: onClose,
                      tooltip: 'Close',
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.black.withValues(alpha: 0.18),
                        minimumSize: const Size(40, 40),
                      ),
                      icon: const Icon(Icons.close_rounded, color: Colors.white, size: 22),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                _AvatarCrest(
                  rank: rank,
                  level: isPublic ? entry.level : null,
                  frameId: entry.frameId,
                  photoBase64: entry.photoBase64,
                  initial: _initialsFor(entry.displayName),
                  avatarColor: avatarColor,
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Semantics(
                    header: true,
                    child: Text(
                      entry.displayName,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 21, height: 1.2),
                    ),
                  ),
                ),
                if (title != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.88), fontWeight: FontWeight.w700, fontSize: 13.5),
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (isPublic)
                      _HeaderChip(
                        icon: student ? Icons.school_rounded : Icons.travel_explore_rounded,
                        label: student ? 'Student' : 'Campus Visitor',
                        background: student ? AppColors.studentFill : Colors.black.withValues(alpha: 0.2),
                        foreground: Colors.white,
                      ),
                    if (rankText != null)
                      _HeaderChip(
                        icon: Icons.emoji_events_rounded,
                        label: rankText,
                        // The medal lightened 30% so Treasure Ink reads at
                        // 5.3:1 or more (bronze is the hardest).
                        background: AppColors.rankMedal(rank) == null
                            ? Colors.black.withValues(alpha: 0.2)
                            : Color.lerp(AppColors.rankMedal(rank), Colors.white, 0.3)!,
                        foreground: AppColors.rankMedal(rank) != null ? AppColors.treasureInk : Colors.white,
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

/// "Player Profile" on a ribbon with folded, notched ends.
class _Ribbon extends StatelessWidget {
  const _Ribbon({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _RibbonPainter(
        band: Colors.black.withValues(alpha: 0.22),
        tails: Colors.black.withValues(alpha: 0.32),
        edge: Colors.white.withValues(alpha: 0.22),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 7),
        child: Text(
          label,
          maxLines: 1,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13, letterSpacing: 0.4),
        ),
      ),
    );
  }
}

class _RibbonPainter extends CustomPainter {
  const _RibbonPainter({required this.band, required this.tails, required this.edge});

  final Color band;
  final Color tails;
  final Color edge;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    const notch = 8.0;
    const fold = 10.0;
    // The tails, a little lower, behind the band's ends.
    final tailPaint = Paint()..color = tails;
    for (final left in [true, false]) {
      final x0 = left ? 0.0 : w;
      final dir = left ? 1.0 : -1.0;
      final tail = Path()
        ..moveTo(x0 + dir * (fold + 4), 4)
        ..lineTo(x0 - dir * 2, 4)
        ..lineTo(x0 + dir * (notch - 2), h / 2 + 4)
        ..lineTo(x0 - dir * 2, h + 4)
        ..lineTo(x0 + dir * (fold + 4), h + 4)
        ..close();
      canvas.drawPath(tail, tailPaint);
    }
    final bandRect = RRect.fromLTRBR(fold, 0, w - fold, h, const Radius.circular(4));
    canvas.drawRRect(bandRect, Paint()..color = band);
    canvas.drawRRect(
      bandRect,
      Paint()
        ..color = edge
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_RibbonPainter oldDelegate) => oldDelegate.band != band || oldDelegate.tails != tails || oldDelegate.edge != edge;
}

/// The avatar (The Real Avatar Rule) with its level shield. For the top
/// three: a laurel ring in their medal colour, or, when they wear a frame,
/// the frame with a small medal badge for the place. #1 also wears the
/// crown, which shines once.
class _AvatarCrest extends StatelessWidget {
  const _AvatarCrest({
    required this.rank,
    required this.level,
    required this.frameId,
    required this.photoBase64,
    required this.initial,
    required this.avatarColor,
  });

  final int? rank;

  /// Null on a private profile: no level shown.
  final int? level;
  final String? frameId;
  final String? photoBase64;
  final String initial;
  final Color avatarColor;

  static const _size = 152.0;
  static const _radius = 44.0;

  @override
  Widget build(BuildContext context) {
    final medal = AppColors.rankMedal(rank);
    final framed = frameId != null;
    final champion = rank == 1;
    final level = this.level;
    // Where the avatar's circle sits in the crest.
    const centre = _size / 2;
    const ring = _radius + 6;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (champion) const CrownMark(size: 26, shine: true, shineDelay: Duration(milliseconds: 380)),
        SizedBox(
          width: _size,
          height: _size - 8,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              if (champion)
                Positioned(
                  top: centre - ring - 18,
                  left: centre - ring - 18,
                  width: (ring + 18) * 2,
                  height: (ring + 18) * 2,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [AppColors.treasureGold.withValues(alpha: 0.42), AppColors.treasureGold.withValues(alpha: 0)]),
                    ),
                  ),
                ),
              if (medal != null && !framed)
                Positioned(
                  top: -6,
                  left: 0,
                  width: _size,
                  height: _size,
                  child: CustomPaint(painter: LaurelPainter(color: medal)),
                ),
              Positioned(
                top: centre - ring - 4,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: framed ? null : Border.all(color: medal ?? Colors.white.withValues(alpha: 0.9), width: 3),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 12, offset: const Offset(0, 5))],
                  ),
                  child: FramedAvatar(
                    frameId: frameId,
                    photoBase64: photoBase64,
                    initial: initial,
                    backgroundColor: avatarColor,
                    radius: _radius,
                  ),
                ),
              ),
              if (medal != null && framed)
                Positioned(
                  top: centre - ring - 6,
                  left: centre + ring - 22,
                  child: _MedalBadge(rank: rank!, color: medal),
                ),
              if (level != null)
                Positioned(
                  top: centre + ring - 22,
                  child: _LevelShield(level: level),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The place as a small medal coin, beside a framed avatar.
class _MedalBadge extends StatelessWidget {
  const _MedalBadge({required this.rank, required this.color});

  final int rank;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 30,
      height: 30,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.lerp(color, Colors.white, 0.35)!, color],
        ),
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 6, offset: const Offset(0, 2))],
      ),
      child: Text(
        '$rank',
        textScaler: TextScaler.noScaling,
        style: const TextStyle(color: AppColors.treasureInk, fontWeight: FontWeight.w900, fontSize: 14),
      ),
    );
  }
}

/// The level on a treasure-gold shield (the level coin's gold: The Gold
/// Means Achievement Rule).
class _LevelShield extends StatelessWidget {
  const _LevelShield({required this.level});

  final int level;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Level $level',
      excludeSemantics: true,
      child: CustomPaint(
        painter: const _ShieldPainter(),
        child: SizedBox(
          width: 40,
          height: 44,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text(
                  'LV',
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(color: AppColors.treasureInk, fontWeight: FontWeight.w900, fontSize: 8, height: 1, letterSpacing: 0.5),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '$level',
                    textScaler: TextScaler.noScaling,
                    style: const TextStyle(color: AppColors.treasureInk, fontWeight: FontWeight.w900, fontSize: 15, height: 1.1),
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

class _ShieldPainter extends CustomPainter {
  const _ShieldPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final shield = Path()
      ..moveTo(w * 0.5, 0)
      ..quadraticBezierTo(w * 0.78, h * 0.1, w, h * 0.1)
      ..lineTo(w, h * 0.45)
      ..quadraticBezierTo(w * 0.94, h * 0.8, w * 0.5, h)
      ..quadraticBezierTo(w * 0.06, h * 0.8, 0, h * 0.45)
      ..lineTo(0, h * 0.1)
      ..quadraticBezierTo(w * 0.22, h * 0.1, w * 0.5, 0)
      ..close();
    canvas.drawShadow(shield, Colors.black.withValues(alpha: 0.5), 3, false);
    canvas.drawPath(
      shield,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.treasureGoldLight, AppColors.treasureGold, AppColors.treasureGoldDeep],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      shield,
      Paint()
        ..color = AppColors.treasureInk.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
  }

  @override
  bool shouldRepaint(_ShieldPainter oldDelegate) => false;
}

class _HeaderChip extends StatelessWidget {
  const _HeaderChip({required this.icon, required this.label, required this.background, required this.foreground});

  final IconData icon;
  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(9, 5, 11, 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: foreground),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: foreground, fontWeight: FontWeight.w800, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

/// Four slots: the player's newest badges, each glowing in its rarity's
/// colour, then locked placeholders for the slots still empty.
class _Collection extends StatelessWidget {
  const _Collection({required this.summary, required this.defs});

  final BadgeSummary summary;

  /// Null while the badge definitions load.
  final Map<String, CampusBadge>? defs;

  @override
  Widget build(BuildContext context) {
    final defs = this.defs;
    final slots = <Widget>[];
    for (var i = 0; i < BadgeSummary.recentLimit; i++) {
      final item = i < summary.recent.length ? summary.recent[i] : null;
      final badge = item == null ? null : defs?[item.id];
      if (badge != null) {
        slots.add(_BadgeSlot(badge: badge, rarity: item!.rarity));
      } else {
        slots.add(_EmptySlot(loading: item != null && defs == null));
      }
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: slots,
    );
  }
}

class _BadgeSlot extends StatelessWidget {
  const _BadgeSlot({required this.badge, required this.rarity});

  final CampusBadge badge;
  final String rarity;

  @override
  Widget build(BuildContext context) {
    final glow = rarityColor(rarity);
    return Semantics(
      label: '${badge.name}, ${rarityLabel(rarity)}',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: glow.withValues(alpha: 0.45), blurRadius: 12, offset: const Offset(0, 4))],
        ),
        child: BadgeArtwork(badge: badge, earned: true, size: 56, animate: false),
      ),
    );
  }
}

/// A slot with no badge yet: a recessed circle with a lock (or, while the
/// badges load, just the circle).
class _EmptySlot extends StatelessWidget {
  const _EmptySlot({this.loading = false});

  final bool loading;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Semantics(
      label: loading ? 'Loading badge' : 'Empty badge slot',
      excludeSemantics: true,
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: colors.cardBackgroundSubtle,
          border: Border.all(color: colors.cardBorder, width: 2),
        ),
        child: loading ? null : Icon(Icons.lock_rounded, size: 20, color: colors.iconMuted),
      ),
    );
  }
}

/// Every badge the player has earned, newest first (public profiles only).
class _AllBadgesSheet extends StatelessWidget {
  const _AllBadgesSheet({required this.name, required this.badges});

  final String name;
  final List<CampusBadge> badges;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 8, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      "$name's badges · ${badges.length}",
                      style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w900, fontSize: 16),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'Close',
                    icon: Icon(Icons.close_rounded, color: colors.textSecondary),
                  ),
                ],
              ),
            ),
            Flexible(
              child: GridView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 96,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 8,
                  childAspectRatio: 0.72,
                ),
                itemCount: badges.length,
                itemBuilder: (context, i) {
                  final badge = badges[i];
                  return Semantics(
                    label: '${badge.name}, ${rarityLabel(badge.rarity)}',
                    excludeSemantics: true,
                    child: Column(
                      children: [
                        BadgeArtwork(badge: badge, earned: true, size: 56, animate: false),
                        const SizedBox(height: 6),
                        Text(
                          badge.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w700, fontSize: 11.5, height: 1.2),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
