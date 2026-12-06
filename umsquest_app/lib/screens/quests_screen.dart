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
import '../widgets/campus_theme.dart';
import '../widgets/game_header.dart';
import '../widgets/game_card.dart';
import '../widgets/game_entrance.dart';
import '../widgets/next_quest_panel.dart';
import '../widgets/game_tabs.dart';
import '../widgets/quest_card.dart';
import '../widgets/game_error_state.dart';
import '../map/open_campus_map.dart';
import 'leaderboard_screen.dart';
import 'profile_screen.dart';
import 'quest_detail_screen.dart';
import '../utils/friendly_error.dart';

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

  /// What already arrived during this visit (the hero, the quest cards).
  final Set<Object> _arrived = {};

  @override
  void initState() {
    super.initState();
    _loadQuests();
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
      setState(() => _error = 'Could not load quests. ${friendlyError(error)}');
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

  /// The featured quest (DESIGN.md, "Quests tab"): the tab's hero, with the
  /// gold Play button. The whole card opens the quest.
  Widget _featuredHero(CampusQuest quest) {
    final eyebrow = 'NEXT ${_selectedFrequency.toUpperCase()} QUEST';
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: GameCard.hero(
        onTap: () => _openQuest(quest),
        semanticLabel: NextQuestPanel.semanticsFor(quest, eyebrow: 'Next ${_selectedFrequency} quest'),
        played: _arrived,
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
        child: NextQuestPanel(
          quest: quest,
          onTap: () => _openQuest(quest),
          eyebrow: eyebrow,
          framed: false,
          thumbSize: 72,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final visibleQuests = _visibleQuests;
    final completedCount = visibleQuests.where((q) => q.state == 'completed').length;
    // The tab's one hero: the first quest the player can still play.
    CampusQuest? featured;
    for (final quest in visibleQuests) {
      if (quest.state != 'completed' && quest.state != 'locked') {
        featured = quest;
        break;
      }
    }
    final listed = visibleQuests.where((quest) => quest != featured).toList();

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
                          Icon(Icons.event_repeat, size: 16, color: colors.warningText),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              dailyResetLabel(),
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
                      padding: const EdgeInsets.only(top: 24),
                      child: GameErrorState(message: _error!, onRetry: _loadQuests),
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
                  else ...[
                    if (featured != null) _featuredHero(featured),
                    for (var i = 0; i < listed.length; i++)
                      GameEntrance(
                        index: i,
                        id: listed[i].id,
                        played: _arrived,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: QuestCard(quest: listed[i], onTap: () => _openQuest(listed[i])),
                        ),
                      ),
                  ],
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
