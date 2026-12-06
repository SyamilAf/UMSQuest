import 'package:flutter/material.dart';

import '../theme/game_motion.dart';
import 'app_layout.dart';

/// The standings, built as they scroll (50+ players stay smooth): the
/// podium, the Your Rank card, every player from #4 down, then the prize
/// banner when there is one. While the player's own row (from #4) and
/// their Your Rank card are both off-screen, a copy of their row is pinned
/// at the bottom; it fades away once the real row scrolls into view.
class LeaderboardStandings extends StatefulWidget {
  const LeaderboardStandings({
    super.key,
    required this.podium,
    required this.yourRank,
    required this.rowCount,
    required this.rowAt,
    required this.myIndex,
    required this.onRefresh,
    this.banner,
  });

  final Widget podium;
  final Widget yourRank;

  /// Rows from #4 down.
  final int rowCount;

  /// The row for the entry at this index (3 and up).
  final Widget Function(int index) rowAt;
  final int myIndex;
  final Widget? banner;
  final Future<void> Function() onRefresh;

  @override
  State<LeaderboardStandings> createState() => LeaderboardStandingsState();
}

class LeaderboardStandingsState extends State<LeaderboardStandings> {
  /// The strip at the bottom the pinned row covers.
  static const _pinZone = 84.0;

  final _viewportKey = GlobalKey();
  final _yourRankKey = GlobalKey();
  final _myRowKey = GlobalKey();
  bool _pinned = false;

  bool get _canPin => widget.myIndex >= 3;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkPin());
  }

  @override
  void didUpdateWidget(LeaderboardStandings oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkPin());
  }

  /// Where a keyed child sits in the list's viewport, or null when it isn't
  /// built (scrolled far away).
  (double top, double bottom, double height)? _place(GlobalKey key) {
    final box = key.currentContext?.findRenderObject() as RenderBox?;
    final viewport = _viewportKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || viewport == null || !box.attached || !box.hasSize || !viewport.hasSize) return null;
    final top = box.localToGlobal(Offset.zero, ancestor: viewport).dy;
    return (top, top + box.size.height, viewport.size.height);
  }

  bool _checkQueued = false;

  void _scheduleCheck() {
    if (_checkQueued) return;
    _checkQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkQueued = false;
      _checkPin();
    });
  }

  void _checkPin() {
    if (!mounted) return;
    var pin = false;
    if (_canPin) {
      final card = _place(_yourRankKey);
      final row = _place(_myRowKey);
      final cardShows = card != null && card.$2 > 24 && card.$1 < card.$3;
      final rowShows = row != null && row.$2 > 0 && row.$1 < row.$3 - _pinZone;
      pin = !cardShows && !rowShows;
    }
    if (pin != _pinned) setState(() => _pinned = pin);
  }

  @override
  Widget build(BuildContext context) {
    final pad = AppLayout.pagePadding(context);
    final banner = widget.banner;
    final count = 2 + widget.rowCount + (banner == null ? 0 : 1);

    final list = NotificationListener<ScrollNotification>(
      // Checked after the frame, once the list has moved.
      onNotification: (_) {
        _scheduleCheck();
        return false;
      },
      child: RefreshIndicator(
        onRefresh: widget.onRefresh,
        child: ListView.builder(
          key: _viewportKey,
          padding: EdgeInsets.fromLTRB(pad, 16, pad, 24 + (_canPin ? _pinZone : 0)),
          itemCount: count,
          itemBuilder: (context, i) {
            if (i == 0) return widget.podium;
            if (i == 1) {
              return Padding(
                padding: const EdgeInsets.only(top: 14),
                child: KeyedSubtree(key: _yourRankKey, child: widget.yourRank),
              );
            }
            final index = i - 2 + 3;
            if (index - 3 >= widget.rowCount) {
              return Padding(padding: const EdgeInsets.only(top: 20), child: banner);
            }
            final row = widget.rowAt(index);
            return Padding(
              padding: EdgeInsets.only(top: index == 3 ? 20 : 10),
              child: index == widget.myIndex ? KeyedSubtree(key: _myRowKey, child: row) : row,
            );
          },
        ),
      ),
    );

    if (!_canPin) return list;
    return Stack(
      children: [
        Positioned.fill(child: list),
        Positioned(
          left: pad,
          right: pad,
          bottom: 12,
          child: AnimatedSwitcher(
            duration: GameMotion.fadeOr(context, const Duration(milliseconds: 200)),
            child: _pinned
                ? KeyedSubtree(key: const ValueKey('pinned'), child: widget.rowAt(widget.myIndex))
                : const SizedBox.shrink(),
          ),
        ),
      ],
    );
  }
}
