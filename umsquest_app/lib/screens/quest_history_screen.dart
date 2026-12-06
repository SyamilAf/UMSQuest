import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../widgets/campus_artwork.dart';
import '../widgets/game_card.dart';
import '../widgets/game_entrance.dart';
import 'package:provider/provider.dart';

import '../models/campus_quest.dart';
import '../models/quest_progress.dart';
import '../models/user_stats.dart';
import '../services/auth_service.dart';
import '../services/quest_progress_service.dart';
import '../services/quests_service.dart';
import '../theme/app_colors.dart';
import '../widgets/campus_theme.dart';
import '../widgets/game_header.dart';
import '../widgets/game_error_state.dart';
import '../utils/friendly_error.dart';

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
            subtitle: '${_stats.questsCompletedCount} quests completed · ${_stats.totalPoints} pts earned',
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? GameErrorState(message: _error!, onRetry: _load)
                    : _entries.isEmpty
                        ? Center(
                            child: Text('No quests completed yet.', style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w600)),
                          )
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: _entries.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 12),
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
  const _HistoryEntry({
    required this.name,
    required this.completedAt,
    required this.points,
    required this.xp,
    required this.theme,
    this.cover,
  });
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.colors, required this.entry});
  final AppColors colors;
  final _HistoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final style = campusThemeStyle(entry.theme);
    final cover = entry.cover;

    // A game card glowing in the quest's theme colour, with its photo (or
    // theme artwork) as the thumbnail.
    return GameCard(
      accent: style.gradient.first,
      padding: const EdgeInsets.all(12),
      radius: 18,
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              width: 52,
              height: 52,
              child: CampusArtwork(
                theme: entry.theme,
                seed: CampusArtwork.seedOf('${entry.name}${entry.completedAt.millisecondsSinceEpoch}'),
                photo: cover,
                iconSize: 26,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.name, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: colors.textPrimary)),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Icon(Icons.access_time, size: 12, color: colors.iconMuted),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(formatHistoryTimestamp(entry.completedAt), style: TextStyle(color: colors.textSecondary, fontSize: 12)),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 10,
                  runSpacing: 2,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.bolt, size: 13, color: colors.xpText),
                        const SizedBox(width: 3),
                        Text('+${entry.xp} XP', style: TextStyle(color: colors.xpText, fontWeight: FontWeight.w700, fontSize: 12.5)),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.star, size: 13, color: colors.pointsText),
                        const SizedBox(width: 3),
                        Text('+${entry.points} pts', style: TextStyle(color: colors.pointsText, fontWeight: FontWeight.w700, fontSize: 12.5)),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
