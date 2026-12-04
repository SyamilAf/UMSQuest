import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/campus_quest.dart';
import '../models/quest_progress.dart';
import '../models/user_stats.dart';
import '../services/auth_service.dart';
import '../services/quest_progress_service.dart';
import '../services/quests_service.dart';
import '../theme/app_colors.dart';
import '../widgets/campus_theme.dart';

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
      setState(() => _error = 'Could not load your quest history: $error');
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
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [AppColors.headerGradientStart, AppColors.headerGradientEnd]),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 12, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), shape: BoxShape.circle),
                        child: const Icon(Icons.arrow_back, color: Colors.white, size: 20),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(left: 12, top: 4),
                      child: Text('Quest History', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 12, top: 4),
                      child: Text(
                        '${_stats.questsCompletedCount} quests completed · ${_stats.totalPoints} pts earned',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: _isLoading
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
                            child: Text('No quests completed yet.', style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w600)),
                          )
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: _entries.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 12),
                              itemBuilder: (context, index) => _HistoryRow(colors: colors, entry: _entries[index]),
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

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: colors.cardBackground, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: style.gradient),
              borderRadius: BorderRadius.circular(14),
            ),
            child: cover != null
                ? Image.memory(cover, fit: BoxFit.cover, gaplessPlayback: true)
                : Icon(style.icon, color: Colors.white, size: 24),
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
                        const Icon(Icons.bolt, size: 13, color: Color(0xFFD97706)),
                        const SizedBox(width: 3),
                        Text('+${entry.xp} XP', style: const TextStyle(color: Color(0xFFD97706), fontWeight: FontWeight.w700, fontSize: 12.5)),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.star, size: 13, color: Color(0xFF2563EB)),
                        const SizedBox(width: 3),
                        Text('+${entry.points} pts', style: const TextStyle(color: Color(0xFF2563EB), fontWeight: FontWeight.w700, fontSize: 12.5)),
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
