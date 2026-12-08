import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/user_stats.dart';
import '../theme/app_colors.dart';
import '../theme/game_haptics.dart';
import '../theme/game_motion.dart';
import 'campus_artwork.dart';
import 'game_button.dart';
import 'game_card.dart';
import 'game_sparkle.dart';
import 'app_icon.dart';
import '../models/localized_text.dart';

// The game's reward moments (DESIGN.md, "Reward Moments"). The celebration
// is scaled to the reward:
//
// - A normal completed quest gets the compact card
//   ([showQuestCompleteMoment]): it slides up, shows what was earned and
//   closes by itself.
// - A level-up, a new badge or an unlocked reward gets the full-screen
//   moment ([showRewardMoment], [showLevelUpMoment]): the medallion pops,
//   one burst of confetti, and a button to carry on.
// - Reaching a place on the map keeps its own DiscoveryOverlay.
//
// With reduce motion on, nothing moves: the card and the screen fade in,
// there's no confetti, and everything they say is still shown.

/// "+120 XP" and "+50 pts" chips, in the game's XP and points colours.
class RewardGainChips extends StatelessWidget {
  const RewardGainChips({super.key, required this.xp, required this.points, this.alignment = WrapAlignment.start});

  final int xp;
  final int points;
  final WrapAlignment alignment;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Wrap(
      alignment: alignment,
      spacing: 8,
      runSpacing: 6,
      children: [
        if (xp > 0) _GainChip(icon: Icons.bolt, text: '+$xp XP', background: colors.xpBackground, foreground: colors.xpText),
        if (points > 0)
          _GainChip(icon: Icons.star, text: tr('+$points pts', '+$points mata'), background: colors.pointsBackground, foreground: colors.pointsText),
      ],
    );
  }
}

class _GainChip extends StatelessWidget {
  const _GainChip({required this.icon, required this.text, required this.background, required this.foreground});

  final IconData icon;
  final String text;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(icon, size: 15, color: foreground),
          const SizedBox(width: 4),
          Text(text, style: TextStyle(color: foreground, fontWeight: FontWeight.w800, fontSize: 13)),
        ],
      ),
    );
  }
}

// --- Compact card: a normal completed quest ---------------------------------

/// How long the compact card stays before closing by itself. Screen-reader
/// users keep it until they dismiss it.
const _compactHold = Duration(milliseconds: 2800);

/// The compact "Quest complete!" card for a normal completed quest. It
/// slides up from the bottom, shows the XP and points earned, and closes by
/// itself after a moment (or on a tap). Completes when it has closed, so
/// bigger moments (level-up, badges) can follow it.
Future<void> showQuestCompleteMoment(
  BuildContext context, {
  required String questName,
  required int xp,
  required int points,
  String? message,
}) {
  GameHaptics.reward();
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: tr('Dismiss', 'Tutup'),
    barrierColor: Colors.transparent,
    transitionDuration: GameMotion.fadeOr(context, GameMotion.state),
    transitionBuilder: (context, animation, _, child) {
      final reduced = GameMotion.reduced(context);
      final curved = CurvedAnimation(parent: animation, curve: GameMotion.arrive, reverseCurve: GameMotion.leave);
      if (reduced) return FadeTransition(opacity: animation, child: child);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.35), end: Offset.zero).animate(curved),
          child: child,
        ),
      );
    },
    pageBuilder: (dialogContext, _, _) => _QuestCompleteCard(questName: questName, xp: xp, points: points, message: message),
  );
}

class _QuestCompleteCard extends StatefulWidget {
  const _QuestCompleteCard({required this.questName, required this.xp, required this.points, this.message});

  final String questName;
  final int xp;
  final int points;
  final String? message;

  @override
  State<_QuestCompleteCard> createState() => _QuestCompleteCardState();
}

class _QuestCompleteCardState extends State<_QuestCompleteCard> {
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _timer?.cancel();
    if (!MediaQuery.accessibleNavigationOf(context)) {
      _timer = Timer(_compactHold, _close);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _close() {
    final route = ModalRoute.of(context);
    if (!mounted || route == null || !route.isActive) return;
    if (route.isCurrent) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).removeRoute(route);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final message = widget.message;
    return SafeArea(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Semantics(
              liveRegion: true,
              button: true,
              onTap: _close,
              label: tr(
                'Quest complete. ${widget.questName}. '
                    '${widget.xp > 0 ? 'Plus ${widget.xp} XP. ' : ''}'
                    '${widget.points > 0 ? 'Plus ${widget.points} points. ' : ''}'
                    'Tap to close.',
                'Misi selesai. ${widget.questName}. '
                    '${widget.xp > 0 ? 'Tambah ${widget.xp} XP. ' : ''}'
                    '${widget.points > 0 ? 'Tambah ${widget.points} mata. ' : ''}'
                    'Ketik untuk tutup.',
              ),
              excludeSemantics: true,
              // A gold-glowing game card; tapping it closes it.
              child: Material(
                type: MaterialType.transparency,
                child: GameCard(
                  onTap: _close,
                  accent: AppColors.treasureGoldDeep,
                  padding: const EdgeInsets.all(14),
                  child: Row(
                      children: [
                        // A celebration: the tick and its sparkles pop in
                        // once, then stay still (DESIGN.md, "Celebration").
                        _PopIn(
                          child: SizedBox(
                            width: 60,
                            height: 60,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                const Center(child: _CheckMedallion(size: 52)),
                                const Positioned(top: -4, right: -2, child: GameSparkle(size: 13)),
                                Positioned(bottom: 0, left: -5, child: GameSparkle(size: 9, color: Colors.white.withValues(alpha: 0.9))),
                                const Positioned(bottom: -5, right: 4, child: GameSparkle(size: 8)),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      tr('QUEST COMPLETE!', 'MISI SELESAI!'),
                                      style: TextStyle(color: colors.accentText, fontWeight: FontWeight.w900, fontSize: 12, letterSpacing: 1.1),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  const GameSparkle(size: 10),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                widget.questName,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w800, fontSize: 16, height: 1.25),
                              ),
                              if (message != null && message.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(message, style: TextStyle(color: colors.textSecondary, fontSize: 12.5, height: 1.3)),
                              ],
                              const SizedBox(height: 8),
                              RewardGainChips(xp: widget.xp, points: widget.points),
                            ],
                          ),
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
}

class _CheckMedallion extends StatelessWidget {
  const _CheckMedallion({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.treasureGoldLight, AppColors.treasureGoldDeep],
        ),
      ),
      child: AppIcon(Icons.check_rounded, color: AppColors.treasureInk, size: size * 0.58),
    );
  }
}

/// Pops its child in once (a gentle overshoot), or shows it at once with
/// reduce motion on.
class _PopIn extends StatelessWidget {
  const _PopIn({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (GameMotion.reduced(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.4, end: 1),
      duration: GameMotion.reward,
      curve: GameMotion.pop,
      builder: (context, value, child) => Transform.scale(scale: value, child: child),
      child: child,
    );
  }
}

// --- Full screen: level-up, new badge, unlocked reward -----------------------

/// The full-screen moment for a level-up, a new badge or an unlocked
/// reward. [art] is the thing won (badge artwork, the reward's picture, the
/// level medallion); [glow] tints the light behind it. Shows [actionLabel]
/// as the main button when given (for example "Apply theme"), with
/// [doneLabel] as the quieter choice beside it. Returns true when the
/// player chose the action.
Future<bool> showRewardMoment(
  BuildContext context, {
  required String eyebrow,
  required String title,
  required Widget art,
  String? subtitle,
  String? body,
  Color glow = AppColors.treasureGold,
  String? doneLabel,
  String? actionLabel,
  IconData? actionIcon,
}) async {
  GameHaptics.reward();
  final result = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierLabel: eyebrow,
    barrierColor: Colors.transparent,
    transitionDuration: GameMotion.fadeOr(context, GameMotion.state),
    transitionBuilder: (context, animation, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: GameMotion.arrive, reverseCurve: GameMotion.leave),
      child: child,
    ),
    // A dialog route has no Material of its own: without one its text
    // falls back to Flutter's debug style (yellow underlines).
    pageBuilder: (dialogContext, _, _) => Material(
      type: MaterialType.transparency,
      child: _RewardMomentPage(
      eyebrow: eyebrow,
      title: title,
      subtitle: subtitle,
      body: body,
      art: art,
      glow: glow,
      doneLabel: doneLabel ?? tr('Awesome!', 'Hebat!'),
      actionLabel: actionLabel,
      actionIcon: actionIcon,
      ),
    ),
  );
  return result ?? false;
}

/// "Level up!", with the new level on a treasure-gold medallion.
Future<void> showLevelUpMoment(BuildContext context, {required int level}) {
  return showRewardMoment(
    context,
    eyebrow: tr('LEVEL UP!', 'NAIK TAHAP!'),
    title: tr('Level $level', 'Tahap $level'),
    subtitle: tr('You\'re now a Level $level explorer.', 'Anda kini penjelajah Tahap $level.'),
    body: tr('Earn ${UserStats.xpPerLevel} more XP to reach Level ${level + 1}.', 'Kumpul ${UserStats.xpPerLevel} XP lagi untuk mencapai Tahap ${level + 1}.'),
    art: LevelMedallion(level: level, size: 132),
  );
}

/// The player's level on a treasure-gold medallion.
class LevelMedallion extends StatelessWidget {
  const LevelMedallion({super.key, required this.level, required this.size});

  final int level;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.07),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.treasureGoldLight, AppColors.treasureGoldDeep],
        ),
      ),
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.treasureInk.withValues(alpha: 0.35), width: 2),
        ),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'LEVEL',
              style: TextStyle(color: AppColors.treasureInk, fontWeight: FontWeight.w900, fontSize: size * 0.1, letterSpacing: 1.2),
            ),
            FittedBox(
              child: Text(
                '$level',
                style: TextStyle(color: AppColors.treasureInk, fontWeight: FontWeight.w900, fontSize: size * 0.36, height: 1.05),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RewardMomentPage extends StatefulWidget {
  const _RewardMomentPage({
    required this.eyebrow,
    required this.title,
    required this.art,
    required this.glow,
    required this.doneLabel,
    this.subtitle,
    this.body,
    this.actionLabel,
    this.actionIcon,
  });

  final String eyebrow;
  final String title;
  final String? subtitle;
  final String? body;
  final Widget art;
  final Color glow;
  final String doneLabel;
  final String? actionLabel;
  final IconData? actionIcon;

  @override
  State<_RewardMomentPage> createState() => _RewardMomentPageState();
}

class _RewardMomentPageState extends State<_RewardMomentPage> with SingleTickerProviderStateMixin {
  // Three beats over [GameMotion.celebration]: the medallion pops (0-30%),
  // the words rise in (12-42%), and the confetti burst falls and fades
  // (0-100%).
  late final AnimationController _controller = AnimationController(vsync: this, duration: GameMotion.celebration);
  late final Animation<double> _pop = CurvedAnimation(parent: _controller, curve: const Interval(0, 0.3, curve: GameMotion.pop));
  late final Animation<double> _words = CurvedAnimation(parent: _controller, curve: const Interval(0.12, 0.42, curve: GameMotion.arrive));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (GameMotion.reduced(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = GameMotion.reduced(context);
    final onDark = Colors.white;
    final onDarkSoft = Colors.white.withValues(alpha: 0.86);
    final subtitle = widget.subtitle;
    final body = widget.body;
    final actionLabel = widget.actionLabel;

    final art = SizedBox(
      width: 200,
      height: 200,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [widget.glow.withValues(alpha: 0.45), widget.glow.withValues(alpha: 0)]),
            ),
          ),
          ScaleTransition(scale: Tween(begin: 0.4, end: 1.0).animate(_pop), child: widget.art),
          // Sparkles around the art: they twinkle during the celebration,
          // then rest (still with reduce motion).
          for (final spot in _sparkleSpots)
            Positioned(
              left: 100 + spot.dx - spot.size / 2,
              top: 100 + spot.dy - spot.size / 2,
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, child) {
                  final t = _controller.value;
                  final twinkle = t >= 1 ? 1.0 : 0.55 + 0.45 * math.sin((t * 5 + spot.phase) * math.pi);
                  return Opacity(opacity: twinkle.clamp(0.0, 1.0), child: Transform.scale(scale: 0.7 + 0.3 * twinkle, child: child));
                },
                child: GameSparkle(size: spot.size, color: spot.gold ? AppColors.treasureGold : Colors.white),
              ),
            ),
          if (!reduced)
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _ConfettiBurstPainter(progress: _controller)),
              ),
            ),
        ],
      ),
    );

    final words = AnimatedBuilder(
      animation: _words,
      builder: (context, child) => Opacity(
        opacity: _words.value.clamp(0.0, 1.0),
        child: Transform.translate(offset: Offset(0, 12 * (1 - _words.value)), child: child),
      ),
      child: Column(
        children: [
          Text(
            widget.eyebrow,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.treasureGold, fontWeight: FontWeight.w900, fontSize: 14, letterSpacing: 1.6),
          ),
          const SizedBox(height: 8),
          Text(
            widget.title,
            textAlign: TextAlign.center,
            style: TextStyle(color: onDark, fontWeight: FontWeight.w900, fontSize: 28, height: 1.15),
          ),
          if (subtitle != null && subtitle.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(color: onDarkSoft, fontWeight: FontWeight.w700, fontSize: 14.5, height: 1.35),
            ),
          ],
          if (body != null && body.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(body, textAlign: TextAlign.center, style: TextStyle(color: onDarkSoft, fontSize: 14, height: 1.45)),
          ],
        ],
      ),
    );

    final buttons = Column(
      children: [
        if (actionLabel != null) ...[
          GameButton(label: actionLabel, icon: widget.actionIcon, onPressed: () => Navigator.of(context).pop(true)),
          const SizedBox(height: 8),
          GameButton.secondary(label: widget.doneLabel, onPressed: () => Navigator.of(context).pop(false)),
        ] else
          GameButton(label: widget.doneLabel, onPressed: () => Navigator.of(context).pop(false)),
      ],
    );

    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: '${widget.eyebrow} ${widget.title}',
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.headerGradientStart, AppColors.headerGradientEnd],
          ),
        ),
        child: Stack(
          children: [
            Positioned.fill(child: CampusContours(seed: CampusArtwork.seedOf(widget.title), color: Colors.white.withValues(alpha: 0.08))),
            SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: math.max(0, constraints.maxHeight - 32)),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        art,
                        const SizedBox(height: 12),
                        words,
                        const SizedBox(height: 28),
                        buttons,
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
          ],
        ),
      ),
    );
  }
}

/// Where the sparkles sit around the 200 px art, relative to its centre.
const _sparkleSpots = [
  _SparkleSpot(-78, -62, 16, 0.0, true),
  _SparkleSpot(84, -40, 12, 0.6, false),
  _SparkleSpot(-90, 30, 10, 1.1, false),
  _SparkleSpot(70, 66, 14, 1.6, true),
  _SparkleSpot(6, -96, 9, 0.3, true),
];

class _SparkleSpot {
  const _SparkleSpot(this.dx, this.dy, this.size, this.phase, this.gold);

  final double dx;
  final double dy;
  final double size;
  final double phase;
  final bool gold;
}

/// One burst of confetti from the centre of the art: pieces fly out, fall
/// and fade, once. Never loops.
class _ConfettiBurstPainter extends CustomPainter {
  _ConfettiBurstPainter({required this.progress}) : super(repaint: progress);

  final Animation<double> progress;

  static final List<_Piece> _pieces = _makePieces();

  static List<_Piece> _makePieces() {
    final random = math.Random(7);
    final palette = [
      AppColors.treasureGold,
      AppColors.treasureGoldLight,
      AppColors.brandGreenBright,
      Colors.white,
      AppColors.rankBronze,
    ];
    return List.generate(36, (i) {
      // Mostly upward and outward, so the pieces arc over the art.
      final angle = -math.pi / 2 + (random.nextDouble() - 0.5) * math.pi * 1.3;
      final speed = 260 + random.nextDouble() * 300;
      return _Piece(
        vx: math.cos(angle) * speed,
        vy: math.sin(angle) * speed,
        spin: (random.nextDouble() - 0.5) * 14,
        width: 5 + random.nextDouble() * 4,
        height: 8 + random.nextDouble() * 5,
        color: palette[i % palette.length],
      );
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    if (t <= 0 || t >= 1) return;
    final seconds = t * GameMotion.celebration.inMilliseconds / 1000;
    const gravity = 820.0;
    final center = size.center(Offset.zero);
    final fade = (1 - t * t).clamp(0.0, 1.0);
    final paint = Paint();
    for (final piece in _pieces) {
      final position = center + Offset(piece.vx * seconds, piece.vy * seconds + 0.5 * gravity * seconds * seconds);
      paint.color = piece.color.withValues(alpha: fade);
      canvas.save();
      canvas.translate(position.dx, position.dy);
      canvas.rotate(piece.spin * seconds);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: piece.width, height: piece.height), const Radius.circular(1.5)),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiBurstPainter oldDelegate) => false;
}

class _Piece {
  const _Piece({required this.vx, required this.vy, required this.spin, required this.width, required this.height, required this.color});

  final double vx;
  final double vy;
  final double spin;
  final double width;
  final double height;
  final Color color;
}
