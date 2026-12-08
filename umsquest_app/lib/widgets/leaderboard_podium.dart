import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/game_motion.dart';
import 'count_up_text.dart';
import 'event_bits.dart' show formatCount, unitLabel, unitWord;
import 'framed_avatar.dart';
import 'game_card.dart';
import 'game_pressable.dart';
import 'game_sparkle.dart';
import 'rank_art.dart';
import 'app_icon.dart';
import '../models/localized_text.dart';

/// One player standing on the podium.
class PodiumPlace {
  const PodiumPlace({
    required this.name,
    required this.initial,
    required this.score,
    required this.avatarColor,
    this.photoBase64,
    this.frameId,
    this.onTap,
  });

  final String name;
  final String initial;
  final int score;
  final Color avatarColor;
  final String? photoBase64;
  final String? frameId;
  final VoidCallback? onTap;
}

/// The leaderboard's hero (DESIGN.md, "Leaderboard"): the top three on
/// code-drawn pedestals in their medal colours, gold in the centre and
/// tallest, silver left, bronze right. Each player's own avatar stands on
/// top in a ring of their medal colour; #1 wears a crown over a soft gold
/// glow. A place nobody holds yet is an open pedestal, so one or two
/// players still read as a podium.
///
/// [rise]: the pedestals grow once, 100 ms apart (about half a second in
/// all), then the crown shines once. [countUp]: the scores count up (the
/// first load of a tab). Neither with reduce motion.
class LeaderboardPodium extends StatefulWidget {
  const LeaderboardPodium({
    super.key,
    required this.places,
    this.unit = 'pts',
    this.rise = false,
    this.countUp = false,
    this.emptyMessage,
  });

  /// Ranks 1, 2 and 3 in that order; fewer when fewer players are ranked.
  final List<PodiumPlace> places;
  final String unit;
  final bool rise;
  final bool countUp;

  /// Shown over the pedestals when nobody is ranked yet.
  final String? emptyMessage;

  @override
  State<LeaderboardPodium> createState() => _LeaderboardPodiumState();
}

class _LeaderboardPodiumState extends State<LeaderboardPodium> with SingleTickerProviderStateMixin {
  static const _total = Duration(milliseconds: 560);
  late final AnimationController _controller = AnimationController(vsync: this, duration: _total);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.rise && !GameMotion.reduced(context)) {
      _controller.forward();
    } else {
      _controller.value = 1;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Bronze rises first, then silver, then gold: 100 ms apart, 360 ms each.
  Animation<double> _riseFor(int rank) {
    final start = (3 - rank) * 100 / 560;
    return CurvedAnimation(parent: _controller, curve: Interval(start, start + 360 / 560, curve: GameMotion.arrive));
  }

  @override
  Widget build(BuildContext context) {
    final places = widget.places;
    PodiumPlace? at(int rank) => places.length >= rank ? places[rank - 1] : null;
    final empty = widget.emptyMessage;

    return GameCard.hero(
      entrance: false,
      padding: const EdgeInsets.fromLTRB(10, 14, 10, 0),
      child: Column(
        children: [
          if (places.isEmpty && empty != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 14),
              child: Text(
                empty,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14, height: 1.35),
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(flex: 10, child: _slot(2, at(2), 70)),
              const SizedBox(width: 6),
              Expanded(flex: 11, child: _slot(1, at(1), 92)),
              const SizedBox(width: 6),
              Expanded(flex: 10, child: _slot(3, at(3), 56)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _slot(int rank, PodiumPlace? place, double pedestalHeight) {
    final rise = _riseFor(rank);
    return AnimatedBuilder(
      animation: rise,
      builder: (context, child) {
        final t = rise.value;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Opacity(
              opacity: t.clamp(0.0, 1.0),
              child: Transform.translate(offset: Offset(0, 16 * (1 - t)), child: child),
            ),
            const SizedBox(height: 8),
            Pedestal(rank: rank, height: pedestalHeight * t, open: place == null),
          ],
        );
      },
      child: place == null ? _OpenSpot(rank: rank) : _Standing(rank: rank, place: place, unit: widget.unit, countUp: widget.countUp, shineCrown: widget.rise),
    );
  }
}

/// A player on their pedestal: crown (for #1), avatar in a medal ring,
/// then their first name and score on a dark plate.
class _Standing extends StatelessWidget {
  const _Standing({required this.rank, required this.place, required this.unit, required this.countUp, required this.shineCrown});

  final int rank;
  final PodiumPlace place;
  final String unit;
  final bool countUp;
  final bool shineCrown;

  @override
  Widget build(BuildContext context) {
    final medal = AppColors.rankMedal(rank)!;
    final first = rank == 1;
    final radius = first ? 28.0 : 22.0;
    final shortName = place.name.trim().split(RegExp(r'\s+')).first;
    const scoreStyle = TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12, height: 1.2);

    final avatar = Container(
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: medal, width: 3),
        boxShadow: [BoxShadow(color: medal.withValues(alpha: 0.45), blurRadius: 12, offset: const Offset(0, 3))],
      ),
      child: FramedAvatar(
        frameId: place.frameId,
        photoBase64: place.photoBase64,
        initial: place.initial,
        backgroundColor: place.avatarColor,
        radius: radius,
      ),
    );

    return GamePressable(
      onTap: place.onTap,
      semanticLabel: tr(
        'Rank $rank, ${place.name}, ${place.score} ${unitWord(unit)}. Open profile',
        'Kedudukan $rank, ${place.name}, ${place.score} ${unitWord(unit)}. Buka profil',
      ),
      builder: (context, pressed) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (first) ...[
            Stack(
              clipBehavior: Clip.none,
              children: [
                CrownMark(size: 22, shine: shineCrown, shineDelay: const Duration(milliseconds: 620)),
                const Positioned(left: -14, top: 2, child: GameSparkle(size: 9)),
                Positioned(right: -12, top: -4, child: GameSparkle(size: 7, color: Colors.white.withValues(alpha: 0.85))),
              ],
            ),
            const SizedBox(height: 2),
          ] else
            const SizedBox(height: 10),
          SizedBox(
            width: radius * 2 + 22,
            height: radius * 2 + 22,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (first)
                  // A soft gold glow behind the champion.
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [AppColors.treasureGold.withValues(alpha: 0.4), AppColors.treasureGold.withValues(alpha: 0)],
                        ),
                      ),
                    ),
                  ),
                avatar,
              ],
            ),
          ),
          const SizedBox(height: 4),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(10)),
            child: Column(
              children: [
                Text(
                  shortName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13, height: 1.2),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      countUp ? CountUpText(place.score, style: scoreStyle, format: formatCount) : Text(formatCount(place.score), style: scoreStyle),
                      Text(' ${unitLabel(unit)}', style: scoreStyle.copyWith(color: Colors.white.withValues(alpha: 0.8), fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A podium place nobody holds yet.
class _OpenSpot extends StatelessWidget {
  const _OpenSpot({required this.rank});

  final int rank;

  @override
  Widget build(BuildContext context) {
    final size = rank == 1 ? 56.0 : 44.0;
    return Semantics(
      label: tr('Rank $rank is still open', 'Kedudukan $rank masih kosong'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(height: rank == 1 ? 24 : 10),
          SizedBox(
            width: size + 22,
            height: size + 22,
            child: Center(
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.1),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 1.5),
                ),
                child: AppIcon(Icons.person_add_alt_1_rounded, color: Colors.white.withValues(alpha: 0.7), size: size * 0.42),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                tr('Open spot', 'Tempat kosong'),
                maxLines: 1,
                style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontWeight: FontWeight.w800, fontSize: 12, height: 1.2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
