import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/campus_quest.dart';
import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../services/quest_progress_service.dart';
import '../services/quests_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/app_layout.dart';
import '../widgets/game_header.dart';
import '../widgets/game_tabs.dart';
import '../widgets/quest_card.dart';
import '../map/open_campus_map.dart';
import 'leaderboard_screen.dart';
import 'profile_screen.dart';
import 'quest_detail_screen.dart';

/// The full Quests tab: a list of all quests grouped into Daily/Weekly/
/// Special, matching the reference design. Now reflects each quest's real
/// per-user completion state (via applyUserProgress), not just the admin's
/// global quest.state -- so a quest you've genuinely completed shows as
/// completed here too, not only on its own detail screen.
class QuestsScreen extends StatefulWidget {
  const QuestsScreen({super.key});

  @override
  State<QuestsScreen> createState() => _QuestsScreenState();
}

class _QuestsScreenState extends State<QuestsScreen> {
  final QuestsService _questsService = QuestsService();
  final QuestProgressService _progressService = QuestProgressService();

  List<CampusQuest> _quests = [];
  bool _isLoading = true;
  String? _error;
  String _selectedFrequency = 'daily';

  Timer? _countdownTimer;
  Duration _timeUntilReset = Duration.zero;

  @override
  void initState() {
    super.initState();
    _loadQuests();
    _updateCountdown();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) => _updateCountdown());
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  void _updateCountdown() {
    final now = DateTime.now();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    if (mounted) {
      setState(() => _timeUntilReset = nextMidnight.difference(now));
    }
  }

  Future<void> _loadQuests() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final quests = await _questsService.fetchAllQuests();

      final userId = context.read<AuthService>().currentUser?.uid;
      final resolvedQuests = await _progressService.questsForPlayer(userId, quests);

      setState(() => _quests = resolvedQuests);
    } catch (error) {
      setState(() => _error = 'Could not load quests: $error');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<CampusQuest> get _visibleQuests {
    final isStudent = context.read<AuthService>().userProfile?.userType == UserType.student;
    return _quests
        .where((quest) => quest.frequency == _selectedFrequency)
        // External users never see student-only quests -- not even as a
        // locked/greyed item, filtered out entirely before rendering.
        .where((quest) => !quest.isStudentOnly || isStudent)
        .toList();
  }


  void _handleNavTap(String label) {
    switch (label) {
      case 'Home':
        Navigator.of(context).pop();
        break;
      case 'Map':
        openCampusMap(context);
        break;
      case 'Ranks':
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LeaderboardScreen()));
        break;
      case 'Profile':
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProfileScreen()));
        break;
      default:
        // Quests: already here.
        break;
    }
  }

  Future<void> _openQuest(CampusQuest quest) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => QuestDetailScreen(quest: quest)));
    // Refresh in case the quest was completed on the detail screen --
    // keeps this list's completed/available states genuinely current.
    _loadQuests();
  }

  String _formatCountdown(Duration duration) {
    final hours = duration.inHours.toString().padLeft(2, '0');
    final minutes = (duration.inMinutes % 60).toString().padLeft(2, '0');
    final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '$hours:$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final visibleQuests = _visibleQuests;
    final completedCount = visibleQuests.where((q) => q.state == 'completed').length;

    return Scaffold(
      backgroundColor: colors.scaffoldBackground,
      body: Column(
        children: [
          GameHeader(
            title: 'Quests',
            bottom: GameTabs<String>(
              tabs: const [
                GameTab(value: 'daily', label: 'Daily', icon: Icons.bolt),
                GameTab(value: 'weekly', label: 'Weekly', icon: Icons.calendar_today),
                GameTab(value: 'special', label: 'Special', icon: Icons.auto_awesome),
              ],
              selected: _selectedFrequency,
              onChanged: (value) => setState(() => _selectedFrequency = value),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _loadQuests,
              child: ListView(
                padding: EdgeInsets.fromLTRB(AppLayout.pagePadding(context), 16, AppLayout.pagePadding(context), 24),
                children: [
                  if (_selectedFrequency == 'daily')
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: colors.warningBackground,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.access_time, size: 16, color: colors.warningText),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Resets in ${_formatCountdown(_timeUntilReset)}',
                              style: TextStyle(color: colors.warningText, fontWeight: FontWeight.w800, fontSize: 12.5),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '$completedCount/${visibleQuests.length} done',
                            style: TextStyle(color: colors.successText, fontWeight: FontWeight.w800, fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                  if (_isLoading)
                    const Padding(
                      padding: EdgeInsets.only(top: 40),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 40),
                      child: Center(
                        child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.red)),
                      ),
                    )
                  else if (visibleQuests.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 60),
                      child: Center(
                        child: Text(
                          'No ${_selectedFrequency} quests yet.\nCheck back soon!',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w600),
                        ),
                      ),
                    )
                  else
                    ...visibleQuests.map((quest) => Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: QuestCard(quest: quest, onTap: () => _openQuest(quest)),
                        )),
                ],
              ),
            ),
          ),
          AppBottomNav(activeLabel: 'Quests', onTap: _handleNavTap),
        ],
      ),
    );
  }
}
