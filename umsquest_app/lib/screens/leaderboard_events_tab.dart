import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/campus_quest.dart';
import '../models/leaderboard_event.dart';
import '../models/quest_progress.dart';
import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../services/leaderboard_events_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_layout.dart';
import '../widgets/event_bits.dart';
import '../widgets/game_card.dart';
import '../widgets/game_error_state.dart';
import 'event_leaderboard_screen.dart';
import '../utils/friendly_error.dart';
import '../widgets/app_icon.dart';

/// The Events tab of the leaderboard: seasonal / time-limited leaderboards
/// this player can take part in -- live, coming up, and past results.
///
/// Look (DESIGN.md, "Leaderboard events"): each event is a Level 2 game
/// card with its status, dates, prize and the player's own standing, all
/// from the event and its saved results.
class LeaderboardEventsTab extends StatefulWidget {
  const LeaderboardEventsTab({super.key});

  @override
  State<LeaderboardEventsTab> createState() => _LeaderboardEventsTabState();
}

class _LeaderboardEventsTabState extends State<LeaderboardEventsTab> {
  final LeaderboardEventsService _service = LeaderboardEventsService();

  bool _loading = true;
  String? _error;
  List<LeaderboardEvent> _events = [];
  Map<String, EventResults?> _results = {};
  Map<String, QuestProgress> _progress = {};
  Map<String, CampusQuest> _quests = {};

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
      final auth = context.read<AuthService>();
      final userId = auth.currentUser?.uid;
      final isStudent = auth.userProfile?.userType == UserType.student;
      final events = (await _service.fetchEvents()).where((e) => e.isOpenTo(isStudent: isStudent)).toList();

      // Standings for live and finished events, for "your rank".
      final now = DateTime.now();
      final withStandings = events.where((e) => e.phaseAt(now) != EventPhase.upcoming).take(12).toList();
      final results = await Future.wait(withStandings.map((e) => _service.fetchResults(e.id).catchError((_) => null)));

      var progress = <String, QuestProgress>{};
      var quests = <String, CampusQuest>{};
      if (userId != null && events.any((e) => e.phaseAt(now) != EventPhase.upcoming)) {
        (progress, quests) = await _service.loadMyRecords(userId);
      }

      if (!mounted) return;
      setState(() {
        _events = events;
        _results = {for (var i = 0; i < withStandings.length; i++) withStandings[i].id: results[i]};
        _progress = progress;
        _quests = quests;
      });
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not load events. ${friendlyError(error)}');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(LeaderboardEvent event) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => EventLeaderboardScreen(event: event)));
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return GameErrorState(message: _error!, onRetry: _load);

    final now = DateTime.now();
    final userId = context.watch<AuthService>().currentUser?.uid ?? '';
    final live = _events.where((e) => e.phaseAt(now) == EventPhase.live).toList();
    final upcoming = _events.where((e) => e.phaseAt(now) == EventPhase.upcoming).toList();
    final past = _events.where((e) => e.phaseAt(now) == EventPhase.ended).toList();

    if (_events.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(32),
          children: [
            const SizedBox(height: 40),
            Center(
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(color: colors.warningBackground, shape: BoxShape.circle, border: Border.all(color: colors.warningBorder)),
                child: AppIcon(Icons.event_rounded, size: 30, color: colors.warningText),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'No events right now',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w800, fontSize: 16),
            ),
            const SizedBox(height: 6),
            Text(
              'Weekly, monthly and special competitions will show up here. Everyone starts from zero!',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.textSecondary, fontSize: 13),
            ),
          ],
        ),
      );
    }

    Widget section(String title, List<LeaderboardEvent> list) {
      if (list.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
            child: Text(
              title.toUpperCase(),
              style: TextStyle(color: colors.textSecondary, fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 0.6),
            ),
          ),
          for (final e in list)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: LeaderboardEventCard(
                event: e,
                now: now,
                results: _results[e.id],
                myScore: e.phaseAt(now) == EventPhase.upcoming ? null : LeaderboardEventsService.myScore(e, _progress, _quests),
                userId: userId,
                onTap: () => _open(e),
              ),
            ),
        ],
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(AppLayout.pagePadding(context), 12, AppLayout.pagePadding(context), 24),
        children: [
          section('Live now', live),
          section('Coming up', upcoming),
          section('Past results', past),
        ],
      ),
    );
  }
}

/// One event on the Events tab (DESIGN.md, "Leaderboard events").
class LeaderboardEventCard extends StatelessWidget {
  const LeaderboardEventCard({
    super.key,
    required this.event,
    required this.now,
    required this.results,
    required this.myScore,
    required this.userId,
    required this.onTap,
  });

  final LeaderboardEvent event;
  final DateTime now;
  final EventResults? results;
  final MyEventScore? myScore;
  final String userId;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final phase = event.phaseAt(now);
    final finalRow = results?.isFinal == true ? results?.rowFor(userId) : null;
    final score = myScore;

    String? mine;
    if (phase == EventPhase.live && score != null) {
      mine = score.score > 0
          ? 'You: ${formatCount(score.score)} ${event.unit} · about #${LeaderboardEventsService.estimateRank(results, userId, score.score)}'
          : 'You haven\'t scored yet';
    } else if (phase == EventPhase.ended) {
      if (finalRow != null) {
        mine = 'You finished #${finalRow.rank} with ${formatCount(finalRow.score)} ${event.unit}';
      } else if (results?.isFinal != true && score != null && score.score > 0) {
        mine = 'You scored ${formatCount(score.score)} ${event.unit} · final results soon';
      } else {
        mine = 'You didn\'t take part';
      }
    }
    final winner = results?.isFinal == true && results!.rows.isNotEmpty ? results!.rows.first : null;

    final live = phase == EventPhase.live;
    final winnerName = winner != null && winner.userId != userId ? winner.name : null;
    final prize = event.prizeEnabled
        ? '${event.prizeTopN == 1 ? 'Winner gets' : 'Top ${event.prizeTopN} win'} a ${event.prizeKind == 'badge' ? 'badge' : 'reward'}'
        : null;

    return GameCard(
      onTap: onTap,
      accent: live ? AppColors.brandGreen : null,
      radius: 20,
      padding: const EdgeInsets.all(14),
      semanticLabel: [
        event.title,
        switch (phase) { EventPhase.live => 'Live', EventPhase.upcoming => 'Upcoming', EventPhase.ended => 'Ended' },
        eventWhenText(event, now),
        eventDateRange(event.startAt, event.endAt),
        ?prize,
        ?mine,
        if (winnerName != null) 'Winner: $winnerName',
        'Open the event',
      ].join('. '),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              EventIconTile(icon: event.icon, size: 52),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5, color: colors.textPrimary, height: 1.25),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        EventPhaseChip(phase: phase),
                        Text(
                          eventWhenText(event, now),
                          style: TextStyle(color: live ? colors.successText : colors.textSecondary, fontSize: 12, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              AppIcon(Icons.chevron_right_rounded, color: colors.iconMuted),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              AppIcon(Icons.calendar_today_rounded, size: 13, color: colors.textSecondary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  eventDateRange(event.startAt, event.endAt),
                  style: TextStyle(color: colors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          if (prize != null) ...[
            const SizedBox(height: 8),
            _PrizePill(label: prize),
          ],
          if (mine != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(color: colors.cardBackgroundSubtle, borderRadius: BorderRadius.circular(12)),
              child: Row(
                children: [
                  AppIcon(Icons.person_rounded, size: 15, color: colors.accentText),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(mine, style: TextStyle(color: colors.textPrimary, fontSize: 12.5, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
          ],
          if (winnerName != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const AppIcon(Icons.emoji_events_rounded, size: 15, color: AppColors.treasureGoldDeep),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Winner: $winnerName',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: colors.textSecondary, fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// "Top 3 win a badge": the event's prize, in treasure gold (gold means
/// achievement).
class _PrizePill extends StatelessWidget {
  const _PrizePill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: const LinearGradient(colors: [AppColors.treasureGoldLight, AppColors.treasureGold]),
        border: Border.all(color: AppColors.treasureGoldDeep),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AppIcon(Icons.card_giftcard_rounded, size: 13, color: AppColors.treasureInk),
          const SizedBox(width: 5),
          Flexible(
            child: Text(label, style: const TextStyle(color: AppColors.treasureInk, fontSize: 11.5, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }
}
