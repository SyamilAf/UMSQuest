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
import '../widgets/game_entrance.dart';
import '../widgets/game_tabs.dart';
import '../widgets/quest_card.dart';
import '../widgets/game_error_state.dart';
import 'quest_detail_screen.dart';
import '../utils/friendly_error.dart';
import 'app_tabs.dart';
import '../widgets/app_icon.dart';
import '../models/localized_text.dart';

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

  /// The list each player saw last this session, shown at once when the
  /// tab opens again while it reads the current one.
  static final Map<String, List<CampusQuest>> _lastSeen = {};

  late List<CampusQuest> _quests = _lastSeen[_userKey] ?? [];
  late bool _isLoading = !_lastSeen.containsKey(_userKey);
  String? _error;
  String _selectedFrequency = 'daily';

  /// What already arrived during this visit (the hero, the quest cards).
  final Set<Object> _arrived = {};

  @override
  void initState() {
    super.initState();
    _loadQuests();
  }

  String get _userKey => context.read<AuthService>().currentUser?.uid ?? '';

  /// Reads the quests and this player's progress. The list already on
  /// screen stays while it does (no spinner), and an error only replaces
  /// an empty list. [force]: read the server now (pull to refresh).
  Future<void> _loadQuests({bool force = false}) async {
    final userKey = _userKey;
    setState(() {
      _isLoading = _quests.isEmpty;
      _error = null;
    });

    try {
      final quests = await _questsService.fetchAllQuests(force: force);

      final userId = context.read<AuthService>().currentUser?.uid;
      final resolvedQuests = await _progressService.questsForPlayer(userId, quests, force: force);

      _lastSeen[userKey] = resolvedQuests;
      if (mounted) setState(() => _quests = resolvedQuests);
    } catch (error) {
      if (mounted && _quests.isEmpty) setState(() => _error = tr('Could not load quests. ${friendlyError(error)}', 'Misi tidak dapat dimuatkan. ${friendlyError(error)}'));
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


  void _handleNavTap(String label) => openTab(context, label, current: 'Quests');

  Future<void> _openQuest(CampusQuest quest) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => QuestDetailScreen(quest: quest)));
    // Refresh in case the quest was completed on the detail screen --
    // keeps this list's completed/available states genuinely current.
    _loadQuests();
  }

  /// The featured quest (DESIGN.md, "Quests tab"): the tab's hero, the
  /// same quest card as the list in its featured form (a gold edge and
  /// glow, and its Play button shines once), first in the list.
  Widget _featuredHero(CampusQuest quest) {
    return GameEntrance(
      index: 0,
      id: quest.id,
      played: _arrived,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: QuestCard(
          quest: quest,
          onTap: () => _openQuest(quest),
          featured: true,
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
            title: tr('Quests', 'Misi'),
            bottom: GameTabs<String>(
              tabs: [
                GameTab(value: 'daily', label: tr('Daily', 'Harian'), icon: Icons.bolt),
                GameTab(value: 'weekly', label: tr('Weekly', 'Mingguan'), icon: Icons.calendar_today),
                GameTab(value: 'special', label: tr('Special', 'Istimewa'), icon: Icons.auto_awesome),
              ],
              selected: _selectedFrequency,
              onChanged: (value) => setState(() => _selectedFrequency = value),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _loadQuests(force: true),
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
                          AppIcon(Icons.event_repeat, size: 16, color: colors.warningText),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              dailyResetLabel(),
                              style: TextStyle(color: colors.warningText, fontWeight: FontWeight.w800, fontSize: 12.5),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            tr('$completedCount/${visibleQuests.length} done', '$completedCount/${visibleQuests.length} selesai'),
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
                          tr('No $_selectedFrequency quests yet.\nCheck back soon!',
                              'Belum ada misi ${frequencyLabel(_selectedFrequency).toLowerCase()}.\nSemak semula nanti!'),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w600),
                        ),
                      ),
                    )
                  else ...[
                    if (featured != null) _featuredHero(featured),
                    for (var i = 0; i < listed.length; i++)
                      GameEntrance(
                        index: featured != null ? i + 1 : i,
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
