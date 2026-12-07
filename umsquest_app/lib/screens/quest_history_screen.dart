import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../widgets/campus_artwork.dart';
import '../widgets/parchment_card.dart';
import '../widgets/game_entrance.dart';
import 'package:provider/provider.dart';

import '../models/campus_quest.dart';
import '../models/quest_progress.dart';
import '../models/user_stats.dart';
import '../services/auth_service.dart';
import '../services/quest_progress_service.dart';
import '../services/quests_service.dart';
import '../theme/app_colors.dart';
import '../widgets/game_header.dart';
import '../widgets/event_bits.dart' show formatCount;
import '../widgets/game_empty_state.dart';
import '../widgets/game_error_state.dart';
import '../utils/friendly_error.dart';
import 'quest_detail_screen.dart';
import 'quests_screen.dart';

String formatHistoryTimestamp(DateTime dt) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final date = DateTime(dt.year, dt.month, dt.day);
  final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final minute = dt.minute.toString().padLeft(2, '0');
  final ampm = dt.hour < 12 ? 'AM' : 'PM';
  final time = '$hour12:$minute $ampm';

  if (date == today) return 'Today, $time';
  if (date == today.subtract(const Duration(days: 1))) return 'Yesterday, $time';

  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${months[dt.month - 1]} ${dt.day}, $time';
}

/// A personal record of quests THIS user has completed and when -- unlike
/// the general Quests tab (which shows what's currently available/locked
/// for everyone), this is purely historical: every entry here was, by
/// definition, already finished, so there's no Done/Reset/locked status
/// to show -- just what was done, and when.
///
/// One row per completion (a daily quest done on three days shows three
/// times), with the points and XP exactly as earned at that moment. Quests
/// that were later deactivated or removed still appear.
class QuestHistoryScreen extends StatefulWidget {
  const QuestHistoryScreen({super.key});

  @override
  State<QuestHistoryScreen> createState() => _QuestHistoryScreenState();
}

class _QuestHistoryScreenState extends State<QuestHistoryScreen> {
  final QuestProgressService _progressService = QuestProgressService();
  final QuestsService _questsService = QuestsService();

  /// Rows that already arrived during this visit (GameEntrance).
  final Set<Object> _arrived = {};

  bool _isLoading = true;
  String? _error;
  UserStats _stats = const UserStats();
  List<_HistoryEntry> _entries = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final userId = context.read<AuthService>().currentUser?.uid;
    if (userId == null) {
      setState(() => _isLoading = false);
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final results = await Future.wait([
        _progressService.computeUserStats(userId),
        _progressService.getAllProgressForUser(userId),
        _questsService.fetchAllQuestsIncludingInactive(),
      ]);

      final progressByQuestId = results[1] as Map<String, QuestProgress>;
      final allQuests = results[2] as List<CampusQuest>;
      final questsById = {for (final quest in allQuests) quest.id: quest};

      final entries = <_HistoryEntry>[];
      for (final progress in progressByQuestId.values) {
        final quest = questsById[progress.questId];
        for (final completion in completionsOf(progress, quest)) {
          entries.add(_HistoryEntry(
            name: quest?.name ?? progress.questName ?? 'Removed quest',
            completedAt: completion.completedAt,
            points: completion.points,
            xp: completion.xp,
            theme: quest?.theme ?? 'forest',
            cover: quest?.coverThumbBytes,
            // Still playable (published, not ended, a mode this app plays):
            // the row opens it, with this player's progress applied.
            quest: quest != null && quest.isPublished && !quest.hasEnded(DateTime.now()) && QuestsService.supportedModes.contains(quest.mode)
                ? applyUserProgress([quest], {quest.id: progress}).first
                : null,
          ));
        }
      }
      entries.sort((a, b) => b.completedAt.compareTo(a.completedAt));

      if (!mounted) return;
      setState(() {
        _stats = results[0] as UserStats;
        _entries = entries;
      });
    } catch (error) {
      setState(() => _error = 'Could not load your quest history. ${friendlyError(error)}');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Scaffold(
      backgroundColor: colors.scaffoldBackground,
      body: Column(
        children: [
          GameHeader(
            title: 'Quest History',
            onBack: () => Navigator.of(context).pop(),
            subtitle: '${_stats.questsCompletedCount} ${_stats.questsCompletedCount == 1 ? 'quest' : 'quests'} completed · ${formatCount(_stats.totalPoints)} pts earned',
          ),
          Expanded(
            child: Stack(
              children: [
                // The trail-map lines of the game board, faint, behind the list.
                Positioned.fill(child: CampusContours(seed: 41, color: AppColors.brandGreen.withValues(alpha: 0.06))),
                Positioned.fill(
                  child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? GameErrorState(message: _error!, onRetry: _load)
                    : _entries.isEmpty
                        ? GameEmptyState(
                            icon: Icons.track_changes_rounded,
                            tone: AppColors.brandGreen,
                            title: 'No quests completed yet',
                            message: 'Every quest you finish shows up here, with the XP and points it gave you.',
                            actionLabel: 'Find a quest',
                            actionIcon: Icons.explore_rounded,
                            onAction: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const QuestsScreen())),
                          )
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
                              itemCount: _entries.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 16),
                              itemBuilder: (context, index) => GameEntrance(
                                index: index,
                                id: index,
                                played: _arrived,
                                child: _HistoryRow(colors: colors, entry: _entries[index]),
                              ),
                            ),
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

class _HistoryEntry {
  final String name;
  final DateTime completedAt;
  final int points;
  final int xp;
  final String theme;
  final Uint8List? cover;

  /// The quest, when it can still be opened; null for a removed, ended or
  /// unpublished one.
  final CampusQuest? quest;
  const _HistoryEntry({
    required this.name,
    required this.completedAt,
    required this.points,
    required this.xp,
    required this.theme,
    this.cover,
    this.quest,
  });
}

/// One completed quest on parchment (DESIGN.md, "Quest history"): the
/// quest's picture in a brass frame with a done tick, its name, when, and
/// what it gave. A quest that can still be played opens from here.
class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.colors, required this.entry});
  final AppColors colors;
  final _HistoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final cover = entry.cover;
    final quest = entry.quest;

    return ParchmentCard(
      padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
      semanticLabel: '${entry.name}. Completed ${formatHistoryTimestamp(entry.completedAt)}. '
          '${entry.xp} XP and ${formatCount(entry.points)} points.${quest != null ? ' Open quest' : ''}',
      onTap: quest == null ? null : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => QuestDetailScreen(quest: quest))),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              // A brass frame around the picture.
              Container(
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(17),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.treasureGoldLight, Color.lerp(colors.panelWarmBorder, AppColors.treasureGoldDeep, 0.5)!],
                  ),
                  boxShadow: const [BoxShadow(color: Color(0x33000000), offset: Offset(0, 3), blurRadius: 6)],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14.5),
                  child: SizedBox(
                    width: 62,
                    height: 62,
                    child: CampusArtwork(
                      theme: entry.theme,
                      seed: CampusArtwork.seedOf('${entry.name}${entry.completedAt.millisecondsSinceEpoch}'),
                      photo: cover,
                      iconSize: 28,
                    ),
                  ),
                ),
              ),
              Positioned(
                right: -6,
                bottom: -6,
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(color: colors.panelWarm, shape: BoxShape.circle),
                  child: Icon(Icons.check_circle_rounded, size: 20, color: colors.successText),
                ),
              ),
            ],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5, height: 1.2, letterSpacing: -0.1, color: colors.textPrimary),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Icon(Icons.schedule_rounded, size: 13, color: colors.textSecondary),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        formatHistoryTimestamp(entry.completedAt),
                        style: TextStyle(color: colors.textSecondary, fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _RewardPill(icon: Icons.bolt_rounded, label: '+${formatCount(entry.xp)} XP', ink: colors.xpText, wash: colors.xpBackground),
                    _RewardPill(icon: Icons.star_rounded, label: '+${formatCount(entry.points)} pts', ink: colors.pointsText, wash: colors.pointsBackground),
                  ],
                ),
              ],
            ),
          ),
          if (quest != null) ...[
            const SizedBox(width: 6),
            _OpenMark(colors: colors),
          ],
        ],
      ),
    );
  }
}

/// The chevron on a parchment row that opens something: in a small raised
/// circle in the App Theme's colour.
class _OpenMark extends StatelessWidget {
  const _OpenMark({required this.colors});
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    final ink = AppColors.readableOn(AppColors.brandGreen, colors.panelWarm, minContrast: 3);
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.brandGreen.withValues(alpha: colors.isDark ? 0.22 : 0.12),
        border: Border.all(color: ink.withValues(alpha: 0.35)),
      ),
      child: Icon(Icons.chevron_right_rounded, size: 20, color: ink),
    );
  }
}

/// "+50 XP", "+100 pts": a reward as a small pill in its game colour.
class _RewardPill extends StatelessWidget {
  const _RewardPill({required this.icon, required this.label, required this.ink, required this.wash});
  final IconData icon;
  final String label;
  final Color ink;
  final Color wash;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(7, 3, 9, 3),
      decoration: BoxDecoration(
        color: wash,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: ink.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: ink),
          const SizedBox(width: 3),
          Text(label, style: TextStyle(color: ink, fontWeight: FontWeight.w900, fontSize: 12)),
        ],
      ),
    );
  }
}
