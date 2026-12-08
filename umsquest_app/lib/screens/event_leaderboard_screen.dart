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
import '../widgets/game_header.dart';
import '../widgets/game_progress_bar.dart';
import '../utils/friendly_error.dart';
import '../widgets/app_icon.dart';
import '../models/localized_text.dart';

const int _pageSize = 50;

const List<Color> _avatarPalette = AppColors.avatarPalette;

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
      if (mounted) setState(() => _error = tr('Could not load this leaderboard. ${friendlyError(error)}', 'Carta kedudukan ini tidak dapat dimuatkan. ${friendlyError(error)}'));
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
    if (entry == null) return;
    final isMe = row.userId == context.read<AuthService>().currentUser?.uid;
    showPlayerProfileDialog(context, entry, rank: row.rank, rankLabel: tr('Event', 'Acara'), isMe: isMe);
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
          GameHeader(
            title: event.title,
            onBack: () => Navigator.of(context).pop(),
            leading: EventIconTile(icon: event.icon, size: 46),
            subtitle: '${eventDateRange(event.startAt, event.endAt)} · ${eventWhenText(event, now)}',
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
        headline = tr('Starting soon', 'Akan bermula');
        big = '0';
        final from = eventDateRange(event.startAt, event.endAt).split(' – ').first;
        notes.add(tr('Complete quests from $from to start scoring.', 'Selesaikan misi mulai $from untuk mula mengumpul skor.'));
      case EventPhase.live:
        headline = tr('Your score', 'Skor anda');
        big = formatCount(_mine.score);
        if (_mine.score > 0) {
          final total = results?.participants ?? 0;
          final about = LeaderboardEventsService.estimateRank(results, userId, _mine.score);
          notes.add(tr(
            'About #$about${total > 0 ? ' of $total players' : ''}',
            'Kira-kira #$about${total > 0 ? ' daripada $total pemain' : ''}',
          ));
        } else {
          notes.add(tr(
            'Complete a quest${event.scoring == 'challenges' ? ' from the challenges below' : ''} to get on the board.',
            'Selesaikan misi${event.scoring == 'challenges' ? ' daripada cabaran di bawah' : ''} untuk masuk ke carta.',
          ));
        }
        notes.add(
          tr(
            'Your score updates straight away. Rankings are recalculated about every 30 minutes'
                '${results?.calculatedAt != null ? ' (last ${agoText(results!.calculatedAt!, now)})' : ''}.',
            'Skor anda dikemas kini serta-merta. Kedudukan dikira semula kira-kira setiap 30 minit'
                '${results?.calculatedAt != null ? ' (kali terakhir ${agoText(results!.calculatedAt!, now)})' : ''}.',
          ),
        );
      case EventPhase.ended:
        if (finalRow != null) {
          headline = tr('You finished', 'Kedudukan akhir anda');
          big = '#${finalRow.rank}';
          notes.add(tr(
            '${formatCount(finalRow.score)} ${unitLabel(event.unit)} · out of ${results!.participants} players',
            '${formatCount(finalRow.score)} ${unitLabel(event.unit)} · daripada ${results.participants} pemain',
          ));
          if (prize == 'awarded') notes.add(tr('🎁 You won the prize! Find it in Rewards.', '🎁 Anda memenangi hadiah! Lihat di Ganjaran.'));
          if (prize == 'alreadyHad') notes.add(tr('🎁 You were a prize winner (you already had this prize).', '🎁 Anda pemenang hadiah (anda sudah memiliki hadiah ini).'));
        } else if (results == null || !results.isFinal) {
          headline = tr('Event over', 'Acara tamat');
          big = formatCount(_mine.score);
          notes.add(tr('Final results are being saved. Check back soon.', 'Keputusan akhir sedang disimpan. Semak semula sebentar lagi.'));
        } else {
          headline = tr('Event over', 'Acara tamat');
          big = '–';
          notes.add(tr('You didn\'t score in this one. There\'s always the next!', 'Anda tidak mendapat skor kali ini. Cuba lagi dalam acara seterusnya!'));
        }
    }

    return _card(
      colors,
      border: phase == EventPhase.live ? AppColors.treasureGold : null,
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
              AppIcon(icon, size: 18, color: AppColors.brandGreen),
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
          Text(tr('How it works', 'Cara ia berfungsi'), style: TextStyle(color: colors.textPrimary, fontSize: 15, fontWeight: FontWeight.w800)),
          if (event.description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(event.description, style: TextStyle(color: colors.textSecondary, fontSize: 13, height: 1.4)),
          ],
          row(Icons.flag_outlined, tr('Everyone starts at zero. Your total points and the General leaderboard aren\'t affected.', 'Semua orang bermula dari kosong. Jumlah mata anda dan carta kedudukan Umum tidak terjejas.')),
          row(Icons.star_outline, event.scoringText),
          if (event.scoring == 'challenges')
            row(Icons.checklist, challengeNames.isEmpty ? tr('Selected challenges only', 'Cabaran terpilih sahaja') : tr('Challenges: ${challengeNames.join(', ')}', 'Cabaran: ${challengeNames.join(', ')}')),
          row(Icons.groups_outlined, event.eligibilityText),
          if (event.prizeEnabled)
            row(
              Icons.card_giftcard,
              tr(
                '${event.prizeTopN == 1 ? 'The winner gets' : 'The top ${event.prizeTopN} get'} a special '
                    '${event.prizeKind == 'badge' ? 'badge' : 'reward'} when it ends.',
                '${event.prizeTopN == 1 ? 'Pemenang' : '${event.prizeTopN} pemain teratas'} akan menerima '
                    '${event.prizeKind == 'badge' ? 'lencana' : 'ganjaran'} istimewa apabila acara tamat.',
              ),
            ),
          row(Icons.timer_outlined, tr('Ties go to whoever reached the score first.', 'Jika seri, pemain yang mencapai skor itu dahulu akan menang.')),
          if (event.autoRepeat) row(Icons.autorenew, tr(
                  'A new ${event.duration == 'weekly' ? 'week' : 'month'}\'s season starts when this one ends.',
                  'Musim ${event.duration == 'weekly' ? 'mingguan' : 'bulanan'} baharu bermula apabila musim ini tamat.',
                )),
        ],
      ),
    );
  }

  List<Widget> _standings(AppColors colors, EventPhase phase, DateTime now) {
    final results = _results;
    final userId = context.read<AuthService>().currentUser?.uid ?? '';
    final title = Text(
      results?.isFinal == true ? tr('Final standings', 'Kedudukan akhir') : tr('Standings', 'Kedudukan'),
      style: TextStyle(color: colors.textPrimary, fontSize: 16, fontWeight: FontWeight.w800),
    );

    if (phase == EventPhase.upcoming) {
      return [title, const SizedBox(height: 8), _empty(colors, tr('The standings appear once it starts.', 'Kedudukan akan dipaparkan sebaik sahaja acara bermula.'))];
    }
    if (results == null || results.rows.isEmpty) {
      return [
        title,
        const SizedBox(height: 8),
        _empty(colors, results == null ? tr('The first rankings are on their way.', 'Kedudukan pertama sedang disediakan.') : tr('Nobody has scored yet. Be the first!', 'Belum ada sesiapa yang mendapat skor. Jadilah yang pertama!')),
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
            tr(
              '${formatCount(results.participants)} ${results.participants == 1 ? 'player' : 'players'}',
              '${formatCount(results.participants)} pemain',
            ),
            style: TextStyle(color: colors.textSecondary, fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
        ],
      ),
      if (!results.isFinal && results.calculatedAt != null)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(tr('Updated ${agoText(results.calculatedAt!, now)}', 'Dikemas kini ${agoText(results.calculatedAt!, now)}'), style: TextStyle(color: colors.textMuted, fontSize: 12)),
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
            child: Text(tr('Show more (${formatCount(rows.length - shown.length)} more)', 'Tunjuk lagi (${formatCount(rows.length - shown.length)} lagi)')),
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
            Text('${formatCount(r.score)} ${unitLabel(_event.unit)}', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: colors.textSecondary)),
            const SizedBox(height: 6),
            Container(
              height: height,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.18), borderRadius: const BorderRadius.vertical(top: Radius.circular(14))),
              alignment: Alignment.topCenter,
              padding: const EdgeInsets.only(top: 10),
              child: Column(
                children: [
                  AppIcon(r.rank == 1 ? Icons.emoji_events : Icons.military_tech, color: color, size: 20),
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
        Expanded(child: slot(top.length > 1 ? top[1] : null, 84, AppColors.rankSilver)),
        const SizedBox(width: 10),
        Expanded(child: slot(top.first, 108, AppColors.rankGold)),
        const SizedBox(width: 10),
        Expanded(child: slot(top.length > 2 ? top[2] : null, 68, AppColors.rankBronze)),
      ],
    );
  }

  Widget _row(AppColors colors, EventStanding r, {required bool isMe, required int topScore, required bool winner}) {
    final progress = topScore <= 0 ? 0.0 : (r.score / topScore).clamp(0, 1).toDouble();
    final detail = _event.countsQuests
        ? tr('${formatCount(r.points)} points', '${formatCount(r.points)} mata')
        : tr('${r.quests} ${r.quests == 1 ? 'quest' : 'quests'}', '${r.quests} misi');

    return InkWell(
      onTap: () => _openPlayer(r),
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
                          isMe ? tr('You (${r.name.split(' ').first})', 'Anda (${r.name.split(' ').first})') : r.name,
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
                  GameProgressBar(value: progress, slim: true, color: r.rank <= 3 ? AppColors.rankGold : null),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: formatCount(r.score), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: colors.textPrimary)),
                  TextSpan(text: ' ${unitLabel(_event.unit)}', style: TextStyle(fontSize: 11, color: colors.textMuted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
