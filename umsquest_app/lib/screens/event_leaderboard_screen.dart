import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/campus_quest.dart';
import '../models/leaderboard_entry.dart';
import '../models/leaderboard_event.dart';
import '../models/quest_progress.dart';
import '../services/auth_service.dart';
import '../services/leaderboard_events_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_layout.dart';
import '../widgets/event_bits.dart';
import '../widgets/framed_avatar.dart';
import '../widgets/player_profile_dialog.dart';

const int _pageSize = 50;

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

String _initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
  return (parts[0][0] + parts[1][0]).toUpperCase();
}

/// One seasonal leaderboard: the player's own score, the rules, and the
/// standings (final once it has ended).
class EventLeaderboardScreen extends StatefulWidget {
  const EventLeaderboardScreen({super.key, required this.event});

  final LeaderboardEvent event;

  @override
  State<EventLeaderboardScreen> createState() => _EventLeaderboardScreenState();
}

class _EventLeaderboardScreenState extends State<EventLeaderboardScreen> {
  final LeaderboardEventsService _service = LeaderboardEventsService();

  late LeaderboardEvent _event = widget.event;
  bool _loading = true;
  String? _error;
  EventResults? _results;
  MyEventScore _mine = const MyEventScore();
  Map<String, CampusQuest> _quests = {};
  Map<String, LeaderboardEntry> _entries = {};
  int _shown = _pageSize;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final userId = context.read<AuthService>().currentUser?.uid;
      final event = await _service.fetchEvent(_event.id) ?? _event;
      final results = await _service.fetchResults(event.id);

      var progress = <String, QuestProgress>{};
      var quests = <String, CampusQuest>{};
      if (userId != null) (progress, quests) = await _service.loadMyRecords(userId);
      final mine = LeaderboardEventsService.myScore(event, progress, quests);

      if (!mounted) return;
      setState(() {
        _event = event;
        _results = results;
        _mine = mine;
        _quests = quests;
        _shown = _pageSize;
      });
      await _loadEntries(userId);
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not load this leaderboard: $error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Photos and frames for the rows on screen (and the player's own row).
  Future<void> _loadEntries(String? userId) async {
    final rows = _results?.rows ?? const <EventStanding>[];
    final ids = [
      ...rows.take(_shown).map((r) => r.userId),
      if (userId != null) userId,
    ].where((id) => !_entries.containsKey(id));
    if (ids.isEmpty) return;
    try {
      final found = await _service.fetchEntries(ids);
      if (mounted) setState(() => _entries = {..._entries, ...found});
    } catch (_) {
      // Rows still show with initials.
    }
  }

  void _showMore() {
    setState(() => _shown += _pageSize);
    _loadEntries(context.read<AuthService>().currentUser?.uid);
  }

  void _openPlayer(EventStanding row) {
    final entry = _entries[row.userId];
    if (entry != null) showPlayerProfileDialog(context, entry, rank: row.rank);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final event = _event;
    final now = DateTime.now();
    final phase = event.phaseAt(now);

    return Scaffold(
      backgroundColor: colors.scaffoldBackground,
      body: Column(
        children: [
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.headerGradientStart, AppColors.headerGradientEnd],
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 12, 20, 18),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), shape: BoxShape.circle),
                        child: const Icon(Icons.arrow_back, color: Colors.white, size: 20),
                      ),
                    ),
                    EventIconTile(icon: event.icon, size: 46),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            event.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${eventDateRange(event.startAt, event.endAt)} · ${eventWhenText(event, now)}',
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: colors.errorText)),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView(
                          padding: EdgeInsets.fromLTRB(AppLayout.pagePadding(context), 16, AppLayout.pagePadding(context), 28),
                          children: [
                            _myScoreCard(colors, phase, now),
                            const SizedBox(height: 14),
                            _aboutCard(colors),
                            const SizedBox(height: 22),
                            ..._standings(colors, phase, now),
                          ],
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _card(AppColors colors, {required Widget child, Color? border}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.cardBackground,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: border ?? colors.cardBorder),
      ),
      child: child,
    );
  }

  Widget _myScoreCard(AppColors colors, EventPhase phase, DateTime now) {
    final event = _event;
    final results = _results;
    final userId = context.read<AuthService>().currentUser?.uid ?? '';
    final finalRow = results != null && results.isFinal ? results.rowFor(userId) : null;
    final prize = results?.prizes[userId];

    final String headline;
    final String big;
    final List<String> notes = [];

    switch (phase) {
      case EventPhase.upcoming:
        headline = 'Starting soon';
        big = '0';
        notes.add('Complete quests from ${eventDateRange(event.startAt, event.endAt).split(' – ').first} to start scoring.');
      case EventPhase.live:
        headline = 'Your score';
        big = formatCount(_mine.score);
        if (_mine.score > 0) {
          final total = results?.participants ?? 0;
          notes.add('About #${LeaderboardEventsService.estimateRank(results, userId, _mine.score)}${total > 0 ? ' of $total players' : ''}');
        } else {
          notes.add('Complete a quest${event.scoring == 'challenges' ? ' from the challenges below' : ''} to get on the board.');
        }
        notes.add(
          'Your score updates straight away. Rankings are recalculated about every 30 minutes'
          '${results?.calculatedAt != null ? ' (last ${agoText(results!.calculatedAt!, now)})' : ''}.',
        );
      case EventPhase.ended:
        if (finalRow != null) {
          headline = 'You finished';
          big = '#${finalRow.rank}';
          notes.add('${formatCount(finalRow.score)} ${event.unit} · out of ${results!.participants} players');
          if (prize == 'awarded') notes.add('🎁 You won the prize! Find it in Rewards.');
          if (prize == 'alreadyHad') notes.add('🎁 You were a prize winner (you already had this prize).');
        } else if (results == null || !results.isFinal) {
          headline = 'Event over';
          big = formatCount(_mine.score);
          notes.add('Final results are being saved. Check back soon.');
        } else {
          headline = 'Event over';
          big = '–';
          notes.add('You didn\'t score in this one. There\'s always the next!');
        }
    }

    return _card(
      colors,
      border: phase == EventPhase.live ? const Color(0xFFF2C063) : null,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(headline.toUpperCase(), style: TextStyle(color: colors.textSecondary, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.6)),
                const SizedBox(height: 4),
                // A Wrap, not a Row: on narrow phones with large text the unit
                // moves under a long score instead of overflowing.
                Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  children: [
                    Text(big, style: TextStyle(color: colors.textPrimary, fontSize: 30, fontWeight: FontWeight.w900)),
                    if (phase != EventPhase.ended || finalRow == null)
                      Padding(
                        // Lines the unit up with the number's baseline.
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(event.countsQuests ? 'quests' : 'points', style: TextStyle(color: colors.textSecondary, fontSize: 13, fontWeight: FontWeight.w700)),
                      ),
                  ],
                ),
                for (final n in notes) ...[
                  const SizedBox(height: 4),
                  Text(n, style: TextStyle(color: colors.textSecondary, fontSize: 12.5, height: 1.35)),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          EventPhaseChip(phase: phase),
        ],
      ),
    );
  }

  Widget _aboutCard(AppColors colors) {
    final event = _event;
    final challengeNames = event.questIds.map((id) => _quests[id]?.name).whereType<String>().toList();

    Widget row(IconData icon, String text) => Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 18, color: AppColors.brandGreen),
              const SizedBox(width: 10),
              Expanded(child: Text(text, style: TextStyle(color: colors.textPrimary, fontSize: 13, height: 1.35))),
            ],
          ),
        );

    return _card(
      colors,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('How it works', style: TextStyle(color: colors.textPrimary, fontSize: 15, fontWeight: FontWeight.w800)),
          if (event.description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(event.description, style: TextStyle(color: colors.textSecondary, fontSize: 13, height: 1.4)),
          ],
          row(Icons.flag_outlined, 'Everyone starts at zero. Your total points and the General leaderboard aren\'t affected.'),
          row(Icons.star_outline, event.scoringText),
          if (event.scoring == 'challenges')
            row(Icons.checklist, challengeNames.isEmpty ? 'Selected challenges only' : 'Challenges: ${challengeNames.join(', ')}'),
          row(Icons.groups_outlined, event.eligibilityText),
          if (event.prizeEnabled)
            row(
              Icons.card_giftcard,
              '${event.prizeTopN == 1 ? 'The winner gets' : 'The top ${event.prizeTopN} get'} a special '
              '${event.prizeKind == 'badge' ? 'badge' : 'reward'} when it ends.',
            ),
          row(Icons.timer_outlined, 'Ties go to whoever reached the score first.'),
          if (event.autoRepeat) row(Icons.autorenew, 'A new ${event.duration == 'weekly' ? 'week' : 'month'}\'s season starts when this one ends.'),
        ],
      ),
    );
  }

  List<Widget> _standings(AppColors colors, EventPhase phase, DateTime now) {
    final results = _results;
    final userId = context.read<AuthService>().currentUser?.uid ?? '';
    final title = Text(
      results?.isFinal == true ? 'Final standings' : 'Standings',
      style: TextStyle(color: colors.textPrimary, fontSize: 16, fontWeight: FontWeight.w800),
    );

    if (phase == EventPhase.upcoming) {
      return [title, const SizedBox(height: 8), _empty(colors, 'The standings appear once it starts.')];
    }
    if (results == null || results.rows.isEmpty) {
      return [
        title,
        const SizedBox(height: 8),
        _empty(colors, results == null ? 'The first rankings are on their way.' : 'Nobody has scored yet. Be the first!'),
      ];
    }

    final rows = results.rows;
    final shown = rows.take(_shown).toList();
    final me = results.rowFor(userId);
    final meShown = me != null && me.rank <= shown.length;

    return [
      Row(
        children: [
          Expanded(child: title),
          Text(
            '${formatCount(results.participants)} ${results.participants == 1 ? 'player' : 'players'}',
            style: TextStyle(color: colors.textSecondary, fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
        ],
      ),
      if (!results.isFinal && results.calculatedAt != null)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text('Updated ${agoText(results.calculatedAt!, now)}', style: TextStyle(color: colors.textMuted, fontSize: 12)),
        ),
      const SizedBox(height: 14),
      if (rows.length >= 2) _podium(colors, rows.take(3).toList()),
      const SizedBox(height: 16),
      for (final r in shown)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _row(colors, r, isMe: r.userId == userId, topScore: rows.first.score, winner: results.prizes.containsKey(r.userId)),
        ),
      if (rows.length > shown.length)
        Center(
          child: TextButton(
            onPressed: _showMore,
            child: Text('Show more (${formatCount(rows.length - shown.length)} more)'),
          ),
        ),
      if (me != null && !meShown) ...[
        const Divider(height: 24),
        _row(colors, me, isMe: true, topScore: rows.first.score, winner: results.prizes.containsKey(me.userId)),
      ],
    ];
  }

  Widget _empty(AppColors colors, String text) {
    return _card(
      colors,
      child: Text(text, textAlign: TextAlign.center, style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w600)),
    );
  }

  Widget _avatar(EventStanding r, double radius) {
    final entry = _entries[r.userId];
    return FramedAvatar(
      frameId: entry?.frameId,
      photoBase64: entry?.photoBase64,
      initial: _initials(r.name),
      backgroundColor: _avatarPalette[r.rank % _avatarPalette.length],
      radius: radius,
    );
  }

  Widget _podium(AppColors colors, List<EventStanding> top) {
    Widget slot(EventStanding? r, double height, Color color) {
      if (r == null) return const SizedBox();
      return InkWell(
        onTap: () => _openPlayer(r),
        borderRadius: BorderRadius.circular(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _avatar(r, r.rank == 1 ? 26 : 22),
            const SizedBox(height: 6),
            Text(r.name.split(' ').first, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: colors.textPrimary)),
            Text('${formatCount(r.score)} ${_event.unit}', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: colors.textSecondary)),
            const SizedBox(height: 6),
            Container(
              height: height,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.18), borderRadius: const BorderRadius.vertical(top: Radius.circular(14))),
              alignment: Alignment.topCenter,
              padding: const EdgeInsets.only(top: 10),
              child: Column(
                children: [
                  Icon(r.rank == 1 ? Icons.emoji_events : Icons.military_tech, color: color, size: 20),
                  const SizedBox(height: 4),
                  Text('#${r.rank}', style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 13)),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(child: slot(top.length > 1 ? top[1] : null, 84, const Color(0xFF9CA3AF))),
        const SizedBox(width: 10),
        Expanded(child: slot(top.first, 108, const Color(0xFFF2A93B))),
        const SizedBox(width: 10),
        Expanded(child: slot(top.length > 2 ? top[2] : null, 68, const Color(0xFFC2793D))),
      ],
    );
  }

  Widget _row(AppColors colors, EventStanding r, {required bool isMe, required int topScore, required bool winner}) {
    final progress = topScore <= 0 ? 0.0 : (r.score / topScore).clamp(0, 1).toDouble();
    final detail = _event.countsQuests
        ? '${formatCount(r.points)} points'
        : '${r.quests} ${r.quests == 1 ? 'quest' : 'quests'}';

    return InkWell(
      onTap: () => _openPlayer(r),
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
              width: 34,
              child: Text('${r.rank}', textAlign: TextAlign.center, style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w800, fontSize: 13)),
            ),
            const SizedBox(width: 6),
            _avatar(r, 18),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          isMe ? 'You (${r.name.split(' ').first})' : r.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: colors.textPrimary),
                        ),
                      ),
                      if (winner) ...[
                        const SizedBox(width: 4),
                        const Text('🎁', style: TextStyle(fontSize: 12)),
                      ],
                    ],
                  ),
                  Text(detail, style: TextStyle(color: colors.textSecondary, fontSize: 11.5)),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 5,
                      backgroundColor: colors.progressTrack,
                      valueColor: AlwaysStoppedAnimation(r.rank <= 3 ? const Color(0xFFEA580C) : const Color(0xFF22C55E)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: formatCount(r.score), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: colors.textPrimary)),
                  TextSpan(text: _event.countsQuests ? ' quests' : 'pts', style: TextStyle(fontSize: 11, color: colors.textMuted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
