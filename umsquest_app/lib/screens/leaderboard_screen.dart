import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/leaderboard_entry.dart';
import '../models/leaderboard_event.dart';
import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../widgets/guest_save_sheet.dart';
import '../services/leaderboard_events_service.dart';
import '../services/leaderboard_service.dart';
import '../services/quest_progress_service.dart' show weekKeyFor, monthKeyFor;
import '../services/rank_memory.dart';
import '../theme/game_motion.dart';
import '../theme/app_colors.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/app_layout.dart';
import '../widgets/event_bits.dart';
import '../widgets/player_profile_dialog.dart';
import '../widgets/framed_avatar.dart';
import '../widgets/game_header.dart';
import '../widgets/game_tabs.dart';
import '../widgets/game_progress_bar.dart';
import '../widgets/game_error_state.dart';
import '../widgets/leaderboard_podium.dart';
import '../widgets/rank_art.dart';
import '../widgets/your_rank_card.dart';
import '../map/open_campus_map.dart';
import 'event_leaderboard_screen.dart';
import 'leaderboard_events_tab.dart';
import 'profile_screen.dart';
import 'quests_screen.dart';
import '../utils/friendly_error.dart';

// How many entries show in the main scrolling list before the current
// user's own row is pinned separately below (if they're not already in
// that range). A future admin setting ("number of users displayed") could
// make this configurable -- see the class doc comment.
const int _visibleCount = 10;

const List<Color> _avatarPalette = AppColors.avatarPalette;

String _initialsFor(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
  return (parts[0][0] + parts[1][0]).toUpperCase();
}

enum _LeaderboardMode { general, student, events }

/// The leaderboard, reached from the bottom nav's "Ranks" tab.
///
/// General mode (everyone, combined) is the default and the only mode
/// external users ever see -- the Student tab is hidden for them. Student
/// mode (visible only to students) ranks by studentPoints, a sub-total of
/// the points earned from student-only quests (see UserStats.studentPoints),
/// with no Weekly/Monthly/All Time breakdown, since
/// fetchStudentLeaderboard() only tracks the lifetime sub-total.
///
/// Weekly and Monthly are fixed periods (Monday to Sunday, and the
/// calendar month), so they reset properly even for players who haven't
/// opened the app since. The Events tab lists seasonal / time-limited
/// leaderboards created in the admin portal (see LeaderboardEventsTab).
///
/// Look (DESIGN.md, "Leaderboard"): the podium is the screen's hero, the
/// Your Rank card and the rows are game cards. Everything shown is real:
/// "Top x%" comes from the players loaded for the tab, movement only from
/// the rank this device saw last time, and the season pill only from a
/// live seasonal event.
///
/// Genuinely live: every entry is synced by its own owner's client
/// whenever their stats change (see LeaderboardService).
class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key, this.openEvents = false});

  /// Opens on the Events tab.
  final bool openEvents;

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  final LeaderboardService _leaderboardService = LeaderboardService();

  late _LeaderboardMode _mode = widget.openEvents ? _LeaderboardMode.events : _LeaderboardMode.general;
  LeaderboardPeriod _period = LeaderboardPeriod.weekly;
  bool _isLoading = true;
  String? _error;
  List<LeaderboardEntry> _entries = [];

  /// Which tab and period [_entries] belong to (null before the first
  /// load). The body crossfades when it changes.
  String? _dataKey;
  int _request = 0;

  /// Tabs whose scores already counted up during this visit.
  final Set<String> _countedKeys = {};
  bool _countUp = false;

  /// The podium rises once, on the first load of the visit.
  bool _podiumRisen = false;
  bool _rise = false;

  /// The rank this device saw last time, per tab and period, read once per
  /// visit (null: first visit). See RankMemory.
  final Map<String, int?> _lastVisitRank = {};
  int? _movement;

  /// The live seasonal event for the header pill, if there is one.
  LeaderboardEvent? _season;

  @override
  void initState() {
    super.initState();
    if (_mode != _LeaderboardMode.events) _load();
    _loadSeason();
  }

  String _keyFor(_LeaderboardMode mode, LeaderboardPeriod period) =>
      mode == _LeaderboardMode.student ? 'student' : '${mode.name}/${period.name}';

  /// Where this tab's rank is remembered on the device. Weekly and monthly
  /// ranks are kept per week and month, so a new week starts fresh.
  String _memoryKey(String userId) {
    final now = DateTime.now();
    final period = _mode == _LeaderboardMode.student
        ? 'lifetime'
        : switch (_period) {
            LeaderboardPeriod.weekly => 'week-${weekKeyFor(now)}',
            LeaderboardPeriod.monthly => 'month-${monthKeyFor(now)}',
            LeaderboardPeriod.allTime => 'all',
          };
    return '$userId.${_mode.name}.$period';
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final entries = _mode == _LeaderboardMode.student
          ? await _leaderboardService.fetchStudentLeaderboard()
          : await _leaderboardService.fetchLeaderboard(_period);
      if (!mounted || request != _request) return;

      // Movement since the last visit, from this device's own memory.
      int? movement;
      final userId = context.read<AuthService>().currentUser?.uid;
      final myIndex = userId == null ? -1 : entries.indexWhere((e) => e.userId == userId);
      if (userId != null && myIndex >= 0) {
        final key = _memoryKey(userId);
        try {
          if (!_lastVisitRank.containsKey(key)) {
            _lastVisitRank[key] = await RankMemory.swap(key, myIndex + 1);
          } else {
            await RankMemory.save(key, myIndex + 1);
          }
        } catch (_) {
          // Without device storage there is simply no movement to show.
        }
        final last = _lastVisitRank[key];
        movement = last == null ? null : last - (myIndex + 1);
      }
      if (!mounted || request != _request) return;

      final key = _keyFor(_mode, _period);
      setState(() {
        _entries = entries;
        _movement = movement;
        _countUp = _countedKeys.add(key);
        _rise = !_podiumRisen;
        _podiumRisen = true;
        _dataKey = key;
      });
    } catch (error) {
      if (mounted && request == _request) setState(() => _error = 'Could not load the leaderboard. ${friendlyError(error)}');
    } finally {
      if (mounted && request == _request) setState(() => _isLoading = false);
    }
  }

  /// The header's season pill: the live seasonal event this player can
  /// enter that ends soonest. Nothing when there's none.
  Future<void> _loadSeason() async {
    try {
      final isStudent = context.read<AuthService>().userProfile?.userType == UserType.student;
      final now = DateTime.now();
      final live = (await LeaderboardEventsService().fetchEvents())
          .where((e) => e.type == 'seasonal' && e.phaseAt(now) == EventPhase.live && e.isOpenTo(isStudent: isStudent))
          .toList()
        ..sort((a, b) => a.endAt.compareTo(b.endAt));
      if (mounted && live.isNotEmpty) setState(() => _season = live.first);
    } catch (_) {
      // The pill is extra; the leaderboard works without it.
    }
  }

  void _openEvent(LeaderboardEvent event) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => EventLeaderboardScreen(event: event)));
  }

  void _selectMode(_LeaderboardMode mode) {
    if (mode == _mode) return;
    setState(() => _mode = mode);
    if (mode != _LeaderboardMode.events) _load();
  }

  void _selectPeriod(LeaderboardPeriod period) {
    if (period == _period) return;
    setState(() => _period = period);
    _load();
  }

  int _scoreFor(LeaderboardEntry entry) {
    if (_mode == _LeaderboardMode.student) return entry.studentPoints;
    return LeaderboardService.scoreFor(entry, _period);
  }

  void _handleNavTap(String label) {
    switch (label) {
      case 'Home':
        Navigator.of(context).pop();
        break;
      case 'Map':
        openCampusMap(context);
        break;
      case 'Quests':
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const QuestsScreen()));
        break;
      case 'Profile':
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProfileScreen()));
        break;
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final auth = context.watch<AuthService>();
    final isStudent = auth.userProfile?.userType == UserType.student;
    final season = _season;
    // On a short phone the header keeps only what's needed to switch, so
    // the podium still has room: no subtitle and no period caption.
    final roomy = !AppLayout.isShort(context) && !(AppLayout.isCompact(context) && MediaQuery.textScalerOf(context).scale(10) > 11.5);

    final Widget body;
    final Object bodyKey;
    if (_mode == _LeaderboardMode.events) {
      body = const LeaderboardEventsTab();
      bodyKey = 'events';
    } else if (_dataKey == null || (_error != null && !_isLoading)) {
      body = _error != null && !_isLoading
          ? GameErrorState(message: _error!, onRetry: _load)
          : const Center(child: CircularProgressIndicator());
      bodyKey = _error != null && !_isLoading ? 'error' : 'loading';
    } else {
      body = _standings(colors, auth);
      bodyKey = _dataKey!;
    }

    return Scaffold(
      backgroundColor: colors.scaffoldBackground,
      body: Column(
        children: [
          GameHeader(
            title: 'Leaderboard',
            subtitle: roomy ? 'Complete quests. Climb the ranks.' : null,
            leading: const _TrophyBadge(),
            bottom: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (season != null) ...[
                  _SeasonPill(event: season, onTap: () => _openEvent(season)),
                  const SizedBox(height: 6),
                ],
                // The Student tab is only shown to student accounts --
                // external users have no student leaderboard.
                GameTabs<_LeaderboardMode>(
                  tabs: [
                    const GameTab(value: _LeaderboardMode.general, label: 'General', icon: Icons.public_rounded),
                    if (isStudent) const GameTab(value: _LeaderboardMode.student, label: 'Student', icon: Icons.school_rounded),
                    const GameTab(value: _LeaderboardMode.events, label: 'Events', icon: Icons.event_rounded),
                  ],
                  selected: _mode,
                  onChanged: _selectMode,
                ),
                // Weekly/Monthly/All Time only makes sense for General
                // mode -- Student mode ranks by a single lifetime
                // sub-total, no period breakdown for it.
                if (_mode == _LeaderboardMode.general) ...[
                  const SizedBox(height: 4),
                  GameChips<LeaderboardPeriod>(
                    chips: const [
                      GameTab(value: LeaderboardPeriod.weekly, label: 'Weekly'),
                      GameTab(value: LeaderboardPeriod.monthly, label: 'Monthly'),
                      GameTab(value: LeaderboardPeriod.allTime, label: 'All Time'),
                    ],
                    selected: _period,
                    onChanged: _selectPeriod,
                  ),
                  if (roomy && _period != LeaderboardPeriod.allTime)
                    Text(
                      _period == LeaderboardPeriod.weekly ? weekCaption(DateTime.now()) : monthCaption(DateTime.now()),
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                ],
              ],
            ),
          ),
          Expanded(
            // A quick crossfade between tabs and periods; the old standings
            // stay until the new ones have loaded.
            child: AnimatedSwitcher(
              duration: GameMotion.fadeOr(context, const Duration(milliseconds: 200)),
              child: KeyedSubtree(key: ValueKey(bodyKey), child: body),
            ),
          ),
          AppBottomNav(activeLabel: 'Ranks', onTap: _handleNavTap),
        ],
      ),
    );
  }

  String get _emptyMessage => _mode == _LeaderboardMode.student
      ? 'No student points yet. Be the first on the podium!'
      : switch (_period) {
          LeaderboardPeriod.weekly => 'No points earned this week yet. Be the first on the podium!',
          LeaderboardPeriod.monthly => 'No points earned this month yet. Be the first on the podium!',
          LeaderboardPeriod.allTime => 'No one has scored yet. Be the first on the podium!',
        };

  String get _unrankedMessage => _mode == _LeaderboardMode.student
      ? 'Complete a student quest to get ranked.'
      : switch (_period) {
          LeaderboardPeriod.weekly => 'Complete a quest this week to get ranked.',
          LeaderboardPeriod.monthly => 'Complete a quest this month to get ranked.',
          LeaderboardPeriod.allTime => 'Complete a quest to get ranked.',
        };

  Widget _standings(AppColors colors, AuthService auth) {
    final userId = auth.currentUser?.uid;
    final myIndex = userId == null ? -1 : _entries.indexWhere((e) => e.userId == userId);
    final listed = _entries.skip(3).take(_visibleCount - 3).toList();
    final meIsListed = myIndex >= 0 && myIndex < _visibleCount;

    Color avatarColor(int index) => _avatarPalette[index % _avatarPalette.length];
    final podium = [
      for (var i = 0; i < _entries.length && i < 3; i++)
        PodiumPlace(
          name: _entries[i].displayName,
          initial: _initialsFor(_entries[i].displayName),
          score: _scoreFor(_entries[i]),
          avatarColor: avatarColor(i),
          photoBase64: _entries[i].photoBase64,
          frameId: _entries[i].frameId,
          onTap: () => showPlayerProfileDialog(context, _entries[i], rank: i + 1),
        ),
    ];

    final Widget yourRank;
    if (auth.isGuest) {
      yourRank = YourRankCard.guest(onSave: () => showGuestSaveSheet(context));
    } else if (myIndex >= 0) {
      final me = _entries[myIndex];
      yourRank = YourRankCard.ranked(
        rank: myIndex + 1,
        total: _entries.length,
        score: _scoreFor(me),
        name: me.displayName.trim().split(RegExp(r'\s+')).first,
        initial: _initialsFor(me.displayName),
        avatarColor: avatarColor(myIndex),
        photoBase64: me.photoBase64,
        frameId: me.frameId,
        movement: _movement,
        countUp: _countUp,
        onTap: () => showPlayerProfileDialog(context, me, rank: myIndex + 1),
      );
    } else {
      yourRank = YourRankCard.unranked(
        message: _unrankedMessage,
        onFindQuest: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const QuestsScreen())),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(AppLayout.pagePadding(context), 16, AppLayout.pagePadding(context), 24),
        children: [
          LeaderboardPodium(
            places: podium,
            rise: _rise,
            countUp: _countUp,
            emptyMessage: _entries.isEmpty ? _emptyMessage : null,
          ),
          const SizedBox(height: 14),
          yourRank,
          if (listed.isNotEmpty) const SizedBox(height: 20),
          ...listed.asMap().entries.map((e) {
            final index = e.key + 3;
            final entry = e.value;
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _LeaderboardRow(
                colors: colors,
                rank: index + 1,
                entry: entry,
                score: _scoreFor(entry),
                topScore: _scoreFor(_entries.first),
                color: avatarColor(index),
                isMe: entry.userId == userId,
              ),
            );
          }),
          if (!meIsListed && myIndex >= 3) ...[
            const SizedBox(height: 8),
            const Divider(),
            const SizedBox(height: 8),
            _LeaderboardRow(
              colors: colors,
              rank: myIndex + 1,
              entry: _entries[myIndex],
              score: _scoreFor(_entries[myIndex]),
              topScore: _scoreFor(_entries.first),
              color: avatarColor(myIndex),
              isMe: true,
            ),
          ],
        ],
      ),
    );
  }
}

/// The trophy before the header title: a treasure-gold medallion.
class _TrophyBadge extends StatelessWidget {
  const _TrophyBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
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
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 8, offset: const Offset(0, 3))],
      ),
      child: const Icon(Icons.emoji_events_rounded, color: AppColors.treasureInk, size: 24),
    );
  }
}

/// "Event name · Ends in 3 days": the live seasonal event, opening its
/// standings. Days only; hours on the last day. Worked out when the screen
/// is built, never a ticking countdown.
class _SeasonPill extends StatelessWidget {
  const _SeasonPill({required this.event, required this.onTap});

  final LeaderboardEvent event;
  final VoidCallback onTap;

  static String endsIn(DateTime end, DateTime now) {
    final left = end.difference(now);
    if (left.inHours < 24) {
      final hours = (left.inMinutes / 60).ceil().clamp(1, 24);
      return 'Ends in $hours ${hours == 1 ? 'hour' : 'hours'}';
    }
    final days = (left.inHours / 24).round();
    return 'Ends in $days ${days == 1 ? 'day' : 'days'}';
  }

  @override
  Widget build(BuildContext context) {
    final ends = endsIn(event.endAt, DateTime.now());
    return Semantics(
      button: true,
      label: '${event.title}, ${ends.toLowerCase()}. Open the event',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Align(
            alignment: Alignment.centerLeft,
            widthFactor: 1,
            child: Container(
              padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: AppColors.treasureGold.withValues(alpha: 0.7)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CrownMark(size: 14),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      event.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5),
                    ),
                  ),
                  Text(
                    ' · $ends',
                    maxLines: 1,
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.88), fontWeight: FontWeight.w700, fontSize: 12.5),
                  ),
                  const SizedBox(width: 2),
                  Icon(Icons.chevron_right_rounded, size: 18, color: Colors.white.withValues(alpha: 0.88)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LeaderboardRow extends StatelessWidget {
  const _LeaderboardRow({
    required this.colors,
    required this.rank,
    required this.entry,
    required this.score,
    required this.topScore,
    required this.color,
    required this.isMe,
  });

  final AppColors colors;
  final int rank;
  final LeaderboardEntry entry;
  final int score;
  final int topScore;
  final Color color;
  final bool isMe;

  @override
  Widget build(BuildContext context) {
    final progress = topScore <= 0 ? 0.0 : (score / topScore).clamp(0, 1).toDouble();

    return InkWell(
      onTap: () => showPlayerProfileDialog(context, entry, rank: rank),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colors.cardBackground,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: isMe ? AppColors.brandGreenBright : colors.cardBorder, width: isMe ? 1.5 : 1),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 24,
              child: Text('$rank', textAlign: TextAlign.center, style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w800, fontSize: 13)),
            ),
            const SizedBox(width: 8),
            FramedAvatar(
              frameId: entry.frameId,
              photoBase64: entry.photoBase64,
              initial: _initialsFor(entry.displayName),
              backgroundColor: color,
              radius: 18,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isMe ? 'You (${entry.displayName.split(' ').first})' : entry.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: colors.textPrimary),
                  ),
                  Text('Lvl ${entry.level}', style: TextStyle(color: colors.textSecondary, fontSize: 11.5)),
                  const SizedBox(height: 5),
                  GameProgressBar(value: progress, slim: true, color: rank <= 3 ? AppColors.rankGold : null),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: '$score', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: colors.textPrimary)),
                  TextSpan(text: 'pts', style: TextStyle(fontSize: 11, color: colors.textMuted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
