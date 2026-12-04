import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/leaderboard_entry.dart';
import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../widgets/guest_save_sheet.dart';
import '../services/leaderboard_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/app_layout.dart';
import '../widgets/event_bits.dart';
import '../widgets/player_profile_dialog.dart';
import '../widgets/framed_avatar.dart';
import '../map/open_campus_map.dart';
import 'leaderboard_events_tab.dart';
import 'profile_screen.dart';
import 'quests_screen.dart';

// How many entries show in the main scrolling list before the current
// user's own row is pinned separately below (if they're not already in
// that range). A future admin setting ("number of users displayed") could
// make this configurable -- see the class doc comment.
const int _visibleCount = 10;

const List<Color> _avatarPalette = [
  Color(0xFF6B7280),
  Color(0xFFEA580C),
  Color(0xFF92400E),
  Color(0xFF16A34A),
  Color(0xFF2563EB),
  Color(0xFF7C3AED),
  Color(0xFFDB2777),
  Color(0xFF0891B2),
];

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
/// external users ever see -- the mode toggle itself is hidden entirely
/// for them, per the current scope. Student mode (visible only to
/// students) filters to student accounts and ranks by studentPoints, a
/// genuine sub-total of the exact same points earned from student-only
/// quests specifically (see UserStats.studentPoints) -- not a separate
/// leaderboard "screen", just a different mode/data source on this same
/// one. Student mode has no Weekly/Monthly/All Time breakdown, since
/// fetchStudentLeaderboard() only tracks the lifetime sub-total.
///
/// Weekly and Monthly are fixed periods (Monday to Sunday, and the
/// calendar month), so they reset properly even for players who haven't
/// opened the app since. The Events tab lists seasonal / time-limited
/// leaderboards created in the admin portal (see LeaderboardEventsTab).
///
/// Genuinely live: every entry is synced by its own owner's client
/// whenever their stats change (see LeaderboardService), so this reflects
/// real, current standings without any admin action. Admin's role here is
/// limited to settings this app doesn't implement yet (enable/disable,
/// display count, seasons) -- not curating individual entries, which
/// wouldn't make sense for something that's supposed to reflect everyone's
/// real, live progress.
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

  @override
  void initState() {
    super.initState();
    if (_mode != _LeaderboardMode.events) _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final entries = _mode == _LeaderboardMode.student
          ? await _leaderboardService.fetchStudentLeaderboard()
          : await _leaderboardService.fetchLeaderboard(_period);
      if (mounted) setState(() => _entries = entries);
    } catch (error) {
      setState(() => _error = 'Could not load the leaderboard: $error');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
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
    final userId = auth.currentUser?.uid;
    final isStudent = auth.userProfile?.userType == UserType.student;
    final myIndex = userId == null ? -1 : _entries.indexWhere((e) => e.userId == userId);
    final visibleEntries = _entries.take(_visibleCount).toList();
    final meIsVisible = myIndex >= 0 && myIndex < _visibleCount;

    return Scaffold(
      backgroundColor: colors.scaffoldBackground,
      body: Column(
        children: [
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [AppColors.headerGradientStart, AppColors.headerGradientEnd]),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(AppLayout.pagePadding(context, regular: 20), 16, AppLayout.pagePadding(context, regular: 20), 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Leaderboard', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 14),
                    // The Student tab is only shown to student accounts --
                    // external users have no student leaderboard.
                    Row(
                      children: [
                        _PeriodTab(label: 'General', selected: _mode == _LeaderboardMode.general, onTap: () => _selectMode(_LeaderboardMode.general)),
                        if (isStudent) ...[
                          const SizedBox(width: 8),
                          _PeriodTab(label: 'Student', selected: _mode == _LeaderboardMode.student, onTap: () => _selectMode(_LeaderboardMode.student)),
                        ],
                        const SizedBox(width: 8),
                        _PeriodTab(label: 'Events', selected: _mode == _LeaderboardMode.events, onTap: () => _selectMode(_LeaderboardMode.events)),
                      ],
                    ),
                    if (_mode == _LeaderboardMode.general) const SizedBox(height: 10),
                    // Weekly/Monthly/All Time only makes sense for General
                    // mode -- Student mode ranks by a single lifetime
                    // sub-total, no period breakdown for it.
                    if (_mode == _LeaderboardMode.general)
                      Row(
                        children: [
                          _PeriodTab(label: 'Weekly', selected: _period == LeaderboardPeriod.weekly, onTap: () => _selectPeriod(LeaderboardPeriod.weekly)),
                          const SizedBox(width: 8),
                          _PeriodTab(label: 'Monthly', selected: _period == LeaderboardPeriod.monthly, onTap: () => _selectPeriod(LeaderboardPeriod.monthly)),
                          const SizedBox(width: 8),
                          _PeriodTab(label: 'All Time', selected: _period == LeaderboardPeriod.allTime, onTap: () => _selectPeriod(LeaderboardPeriod.allTime)),
                        ],
                      ),
                    if (_mode == _LeaderboardMode.general && _period != LeaderboardPeriod.allTime) ...[
                      const SizedBox(height: 8),
                      Text(
                        _period == LeaderboardPeriod.weekly ? weekCaption(DateTime.now()) : monthCaption(DateTime.now()),
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: _mode == _LeaderboardMode.events
                ? const LeaderboardEventsTab()
                : _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.red)),
                        ),
                      )
                    : _entries.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                _mode == _LeaderboardMode.student
                                    ? 'No student points earned yet -- be the first!'
                                    : _period == LeaderboardPeriod.weekly
                                        ? 'No points earned this week yet -- be the first!'
                                        : _period == LeaderboardPeriod.monthly
                                            ? 'No points earned this month yet -- be the first!'
                                            : 'No one has scored any points yet -- be the first!',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w600),
                              ),
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView(
                              padding: EdgeInsets.fromLTRB(AppLayout.pagePadding(context), 20, AppLayout.pagePadding(context), 24),
                              children: [
                                if (auth.isGuest) ...[
                                  _GuestLeaderboardCard(colors: colors),
                                  const SizedBox(height: 16),
                                ],
                                if (_entries.length >= 2) _Podium(colors: colors, entries: _entries.take(3).toList(), scoreFor: _scoreFor),
                                const SizedBox(height: 20),
                                ...visibleEntries.asMap().entries.map((e) {
                                  final index = e.key;
                                  final entry = e.value;
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: _LeaderboardRow(
                                      colors: colors,
                                      rank: index + 1,
                                      entry: entry,
                                      score: _scoreFor(entry),
                                      topScore: _scoreFor(_entries.first),
                                      color: _avatarPalette[index % _avatarPalette.length],
                                      isMe: entry.userId == userId,
                                    ),
                                  );
                                }),
                                if (!meIsVisible && myIndex >= 0) ...[
                                  const SizedBox(height: 8),
                                  const Divider(),
                                  const SizedBox(height: 8),
                                  _LeaderboardRow(
                                    colors: colors,
                                    rank: myIndex + 1,
                                    entry: _entries[myIndex],
                                    score: _scoreFor(_entries[myIndex]),
                                    topScore: _scoreFor(_entries.first),
                                    color: _avatarPalette[myIndex % _avatarPalette.length],
                                    isMe: true,
                                  ),
                                ],
                              ],
                            ),
                          ),
          ),
          AppBottomNav(activeLabel: 'Ranks', onTap: _handleNavTap),
        ],
      ),
    );
  }
}

class _PeriodTab extends StatelessWidget {
  const _PeriodTab({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.white.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(999),
          ),
          // One line; shrinks slightly rather than wrapping on 320 px
          // phones with large text.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: selected ? AppColors.brandGreen : Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}

class _Podium extends StatelessWidget {
  const _Podium({required this.colors, required this.entries, required this.scoreFor});
  final AppColors colors;
  final List<LeaderboardEntry> entries;
  final int Function(LeaderboardEntry) scoreFor;

  @override
  Widget build(BuildContext context) {
    // entries[0] is #1 (center, tallest), entries[1] is #2 (left),
    // entries[2] is #3 (right) -- matches the reference layout. Handles
    // fewer than 3 total users gracefully by just omitting empty slots.
    final first = entries.isNotEmpty ? entries[0] : null;
    final second = entries.length > 1 ? entries[1] : null;
    final third = entries.length > 2 ? entries[2] : null;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(child: second != null ? _PodiumSlot(colors: colors, entry: second, rank: 2, height: 84, color: const Color(0xFF9CA3AF)) : const SizedBox()),
        const SizedBox(width: 10),
        Expanded(child: first != null ? _PodiumSlot(colors: colors, entry: first, rank: 1, height: 108, color: const Color(0xFFF2A93B)) : const SizedBox()),
        const SizedBox(width: 10),
        Expanded(child: third != null ? _PodiumSlot(colors: colors, entry: third, rank: 3, height: 68, color: const Color(0xFFC2793D)) : const SizedBox()),
      ],
    );
  }
}

class _PodiumSlot extends StatelessWidget {
  const _PodiumSlot({required this.colors, required this.entry, required this.rank, required this.height, required this.color});
  final AppColors colors;
  final LeaderboardEntry entry;
  final int rank;
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => showPlayerProfileDialog(context, entry, rank: rank),
      borderRadius: BorderRadius.circular(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FramedAvatar(
            frameId: entry.frameId,
            photoBase64: entry.photoBase64,
            initial: _initialsFor(entry.displayName),
            backgroundColor: color,
            radius: rank == 1 ? 26 : 22,
          ),
          const SizedBox(height: 6),
          Text(entry.displayName.split(' ').first, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: colors.textPrimary)),
          const SizedBox(height: 8),
          Container(
            height: height,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.18),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
            ),
            alignment: Alignment.topCenter,
            padding: const EdgeInsets.only(top: 10),
            child: Column(
              children: [
                Icon(rank == 1 ? Icons.emoji_events : Icons.military_tech, color: color, size: 20),
                const SizedBox(height: 4),
                Text('#$rank', style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 13)),
              ],
            ),
          ),
        ],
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
          border: Border.all(color: isMe ? const Color(0xFF22C55E) : colors.cardBorder, width: isMe ? 1.5 : 1),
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
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 5,
                      backgroundColor: colors.progressTrack,
                      valueColor: AlwaysStoppedAnimation(rank <= 3 ? const Color(0xFFEA580C) : const Color(0xFF22C55E)),
                    ),
                  ),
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

/// Guests aren't on the leaderboard until they save their account.
class _GuestLeaderboardCard extends StatelessWidget {
  const _GuestLeaderboardCard({required this.colors});

  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.cardBackgroundSubtle,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.cardBorder),
      ),
      child: Row(
        children: [
          Icon(Icons.leaderboard_outlined, color: AppColors.brandGreen),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Save your progress to appear on the leaderboard.',
              style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
          ),
          TextButton(
            onPressed: () => showGuestSaveSheet(context),
            child: Text('Save', style: TextStyle(color: AppColors.brandGreen, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }
}
