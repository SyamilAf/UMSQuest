import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/campus_title.dart';
import '../models/leaderboard_entry.dart';
import '../models/leaderboard_event.dart';
import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../services/badges_service.dart';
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
import '../widgets/game_header.dart';
import '../widgets/game_tabs.dart';
import '../widgets/game_error_state.dart';
import '../widgets/leaderboard_podium.dart';
import '../widgets/leaderboard_row.dart';
import '../widgets/leaderboard_standings.dart';
import '../widgets/rank_art.dart';
import '../widgets/your_rank_card.dart';
import 'event_leaderboard_screen.dart';
import 'leaderboard_events_tab.dart';
import 'profile_screen.dart';
import 'quests_screen.dart';
import '../utils/friendly_error.dart';
import 'app_tabs.dart';
import '../widgets/app_icon.dart';
import '../models/localized_text.dart';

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

  /// The live event with prizes, for the "Rewards for Top 3" banner: the
  /// seasonal one when it has prizes, otherwise the one ending soonest.
  LeaderboardEvent? _prizeEvent;

  /// The admin's titles, lowest threshold first, for each row's
  /// "Lv.N · title" and its bar towards the next title.
  List<CampusTitle> _titles = const [];

  @override
  void initState() {
    super.initState();
    // The standings read last this session show at once (scores counting
    // up and the podium rising as on a first load) while _load reads the
    // current ones.
    if (_mode != _LeaderboardMode.events) {
      final last = _mode == _LeaderboardMode.student
          ? LeaderboardService.lastStudentLeaderboard()
          : LeaderboardService.lastLeaderboard(_period);
      if (last != null) {
        final key = _keyFor(_mode, _period);
        _entries = last;
        _countUp = _countedKeys.add(key);
        _rise = true;
        _podiumRisen = true;
        _dataKey = key;
      }
      _load();
    }
    _loadSeason();
    _loadTitles();
  }

  Future<void> _loadTitles() async {
    try {
      final titles = [...await BadgesService().fetchTitlesCached()]..sort((a, b) => a.pointsThreshold.compareTo(b.pointsThreshold));
      if (mounted) setState(() => _titles = titles);
    } catch (_) {
      // Rows fall back to "Explorer" without a bar.
    }
  }

  /// A player's title from their lifetime points, and how far they are
  /// towards the next one (1 once they hold the highest; null when the
  /// admin has made no titles).
  ({String name, double? progress, String? next}) _titleFor(int points) {
    final name = CampusTitle.nameFor(_titles, points);
    if (_titles.isEmpty) return (name: name, progress: null, next: null);
    final from = CampusTitle.reachedBy(_titles, points)?.pointsThreshold ?? 0;
    final next = _titles.where((t) => t.pointsThreshold > points).firstOrNull;
    if (next == null) return (name: name, progress: 1, next: null);
    final span = next.pointsThreshold - from;
    return (name: name, progress: span <= 0 ? 1 : ((points - from) / span).clamp(0.0, 1.0), next: next.name);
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

  /// [force]: read the server now (pull to refresh).
  Future<void> _load({bool force = false}) async {
    final request = ++_request;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final entries = _mode == _LeaderboardMode.student
          ? await _leaderboardService.fetchStudentLeaderboard(force: force)
          : await _leaderboardService.fetchLeaderboard(_period, force: force);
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
      if (mounted && request == _request) setState(() => _error = tr('Could not load the leaderboard. ${friendlyError(error)}', 'Carta kedudukan tidak dapat dimuatkan. ${friendlyError(error)}'));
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
          .where((e) => e.phaseAt(now) == EventPhase.live && e.isOpenTo(isStudent: isStudent))
          .toList()
        ..sort((a, b) => a.endAt.compareTo(b.endAt));
      final season = live.where((e) => e.type == 'seasonal').firstOrNull;
      final prize = season != null && season.prizeEnabled ? season : live.where((e) => e.prizeEnabled).firstOrNull;
      if (mounted && (season != null || prize != null)) {
        setState(() {
          _season = season;
          _prizeEvent = prize;
        });
      }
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

  void _handleNavTap(String label) => openTab(context, label, current: 'Ranks');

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
    } else if (_dataKey == null || (_error != null && !_isLoading && _dataKey != _keyFor(_mode, _period))) {
      // A failed refresh keeps the standings already on screen for this tab.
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
            title: tr('Leaderboard', 'Carta Kedudukan'),
            subtitle: roomy ? tr('Complete quests. Climb the ranks.', 'Selesaikan misi. Naiki carta.') : null,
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
                    GameTab(value: _LeaderboardMode.general, label: tr('General', 'Umum'), icon: Icons.public_rounded),
                    if (isStudent) GameTab(value: _LeaderboardMode.student, label: tr('Student', 'Pelajar'), icon: Icons.school_rounded),
                    GameTab(value: _LeaderboardMode.events, label: tr('Events', 'Acara'), icon: Icons.event_rounded),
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
                    chips: [
                      GameTab(value: LeaderboardPeriod.weekly, label: tr('Weekly', 'Mingguan')),
                      GameTab(value: LeaderboardPeriod.monthly, label: tr('Monthly', 'Bulanan')),
                      GameTab(value: LeaderboardPeriod.allTime, label: tr('All Time', 'Sepanjang Masa')),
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
      ? tr('No student points yet. Be the first on the podium!', 'Belum ada mata pelajar. Jadilah yang pertama di podium!')
      : switch (_period) {
          LeaderboardPeriod.weekly => tr('No points earned this week yet. Be the first on the podium!', 'Belum ada mata diperoleh minggu ini. Jadilah yang pertama di podium!'),
          LeaderboardPeriod.monthly => tr('No points earned this month yet. Be the first on the podium!', 'Belum ada mata diperoleh bulan ini. Jadilah yang pertama di podium!'),
          LeaderboardPeriod.allTime => tr('No one has scored yet. Be the first on the podium!', 'Belum ada sesiapa yang mendapat mata. Jadilah yang pertama di podium!'),
        };

  String get _unrankedMessage => _mode == _LeaderboardMode.student
      ? tr('Complete a student quest to get ranked.', 'Selesaikan misi pelajar untuk mendapat kedudukan.')
      : switch (_period) {
          LeaderboardPeriod.weekly => tr('Complete a quest this week to get ranked.', 'Selesaikan misi minggu ini untuk mendapat kedudukan.'),
          LeaderboardPeriod.monthly => tr('Complete a quest this month to get ranked.', 'Selesaikan misi bulan ini untuk mendapat kedudukan.'),
          LeaderboardPeriod.allTime => tr('Complete a quest to get ranked.', 'Selesaikan misi untuk mendapat kedudukan.'),
        };

  /// The tab and period a rank belongs to, for the popup's rank chip.
  String get _rankLabel => _mode == _LeaderboardMode.student
      ? tr('Student', 'Pelajar')
      : switch (_period) {
          LeaderboardPeriod.weekly => tr('This week', 'Minggu ini'),
          LeaderboardPeriod.monthly => tr('This month', 'Bulan ini'),
          LeaderboardPeriod.allTime => tr('All time', 'Sepanjang masa'),
        };

  /// The player popup. Tapping your own row opens your own popup (how
  /// others see you), with a way to your Profile tab.
  void _openPlayer(LeaderboardEntry entry, int index, int myIndex) {
    final isMe = index == myIndex;
    showPlayerProfileDialog(
      context,
      entry,
      rank: index + 1,
      rankLabel: _rankLabel,
      avatarColor: _avatarPalette[index % _avatarPalette.length],
      isMe: isMe,
      onOpenMyProfile: isMe ? () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProfileScreen())) : null,
    );
  }

  Widget _standings(AppColors colors, AuthService auth) {
    final userId = auth.currentUser?.uid;
    final myIndex = userId == null ? -1 : _entries.indexWhere((e) => e.userId == userId);
    final entries = _entries;

    Color avatarColor(int index) => _avatarPalette[index % _avatarPalette.length];
    final podium = [
      for (var i = 0; i < entries.length && i < 3; i++)
        PodiumPlace(
          name: entries[i].displayName,
          initial: _initialsFor(entries[i].displayName),
          score: _scoreFor(entries[i]),
          avatarColor: avatarColor(i),
          photoBase64: entries[i].photoBase64,
          frameId: entries[i].frameId,
          onTap: () => _openPlayer(entries[i], i, myIndex),
        ),
    ];

    final Widget yourRank;
    if (auth.isGuest) {
      yourRank = YourRankCard.guest(onSave: () => showGuestSaveSheet(context));
    } else if (myIndex >= 0) {
      final me = entries[myIndex];
      yourRank = YourRankCard.ranked(
        rank: myIndex + 1,
        total: entries.length,
        score: _scoreFor(me),
        name: me.displayName.trim().split(RegExp(r'\s+')).first,
        initial: _initialsFor(me.displayName),
        avatarColor: avatarColor(myIndex),
        photoBase64: me.photoBase64,
        frameId: me.frameId,
        movement: _movement,
        countUp: _countUp,
        onTap: () => _openPlayer(me, myIndex, myIndex),
      );
    } else {
      yourRank = YourRankCard.unranked(
        message: _unrankedMessage,
        onFindQuest: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const QuestsScreen())),
      );
    }

    Widget rowAt(int index) {
      final entry = entries[index];
      final title = _titleFor(entry.totalPoints);
      return LeaderboardRow(
        rank: index + 1,
        name: entry.displayName,
        initial: _initialsFor(entry.displayName),
        avatarColor: avatarColor(index),
        score: _scoreFor(entry),
        level: entry.isPrivate ? null : entry.level,
        title: title.name,
        titleProgress: title.progress,
        nextTitle: title.next,
        photoBase64: entry.photoBase64,
        frameId: entry.frameId,
        isMe: index == myIndex,
        onTap: () => _openPlayer(entry, index, myIndex),
      );
    }

    final prize = _prizeEvent;
    return LeaderboardStandings(
      podium: LeaderboardPodium(
        places: podium,
        rise: _rise,
        countUp: _countUp,
        emptyMessage: entries.isEmpty ? _emptyMessage : null,
      ),
      yourRank: yourRank,
      rowCount: entries.length > 3 ? entries.length - 3 : 0,
      rowAt: rowAt,
      myIndex: myIndex,
      banner: prize == null
          ? null
          : PrizeBanner(
              eventTitle: prize.title,
              topN: prize.prizeTopN,
              prizeIsBadge: prize.prizeKind == 'badge',
              onView: () => _openEvent(prize),
            ),
      onRefresh: () => _load(force: true),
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
      child: const AppIcon(Icons.emoji_events_rounded, color: AppColors.treasureInk, size: 24),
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
      return tr('Ends in $hours ${hours == 1 ? 'hour' : 'hours'}', 'Berakhir dalam $hours jam');
    }
    final days = (left.inHours / 24).round();
    return tr('Ends in $days ${days == 1 ? 'day' : 'days'}', 'Berakhir dalam $days hari');
  }

  @override
  Widget build(BuildContext context) {
    final ends = endsIn(event.endAt, DateTime.now());
    return Semantics(
      button: true,
      label: tr('${event.title}, ${ends.toLowerCase()}. Open the event', '${event.title}, ${ends.toLowerCase()}. Buka acara'),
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
                  AppIcon(Icons.chevron_right_rounded, size: 18, color: Colors.white.withValues(alpha: 0.88)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
