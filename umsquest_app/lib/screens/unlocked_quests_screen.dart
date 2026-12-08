import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/campus_quest.dart';
import '../models/campus_reward.dart';
import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../services/quest_progress_service.dart';
import '../services/quests_service.dart';
import '../theme/app_colors.dart';
import '../widgets/quest_card.dart';
import '../widgets/game_header.dart';
import 'quest_detail_screen.dart';
import '../utils/friendly_error.dart';
import '../models/localized_text.dart';

/// The quests a claimed Challenge Access reward unlocked (quests marked
/// with that reward in the admin portal), ready to play.
class UnlockedQuestsScreen extends StatefulWidget {
  const UnlockedQuestsScreen({super.key, required this.reward});

  final CampusReward reward;

  @override
  State<UnlockedQuestsScreen> createState() => _UnlockedQuestsScreenState();
}

class _UnlockedQuestsScreenState extends State<UnlockedQuestsScreen> {
  final QuestsService _questsService = QuestsService();
  final QuestProgressService _progressService = QuestProgressService();

  bool _loading = true;
  String? _error;
  List<CampusQuest> _quests = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool force = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final auth = context.read<AuthService>();
      final isStudent = auth.userProfile?.userType == UserType.student;
      final all = await _questsService.fetchAllQuests(force: force);
      final mine = all
          .where((q) => q.requiresRewardId == widget.reward.id)
          .where((q) => !q.isStudentOnly || isStudent)
          .toList();
      final resolved = await _progressService.questsForPlayer(auth.currentUser?.uid, mine, force: force);
      if (mounted) setState(() => _quests = resolved);
    } catch (error) {
      if (mounted) setState(() => _error = tr('Could not load the quests. ${friendlyError(error)}', 'Misi tidak dapat dimuatkan. ${friendlyError(error)}'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(CampusQuest quest) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => QuestDetailScreen(quest: quest)));
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Scaffold(
      backgroundColor: colors.scaffoldBackground,
      body: Column(
        children: [
          GameHeader(
            title: widget.reward.name,
            onBack: () => Navigator.of(context).pop(),
            subtitle: _loading
                ? tr('Unlocked challenges', 'Cabaran yang dibuka')
                : tr('${_quests.length} unlocked ${_quests.length == 1 ? 'challenge' : 'challenges'}', '${_quests.length} cabaran dibuka'),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(child: Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: colors.errorText)))
                    : _quests.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(32),
                              child: Text(
                                tr('No challenges are open right now. Check back soon.', 'Tiada cabaran dibuka buat masa ini. Semak semula nanti.'),
                                textAlign: TextAlign.center,
                                style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w600),
                              ),
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: () => _load(force: true),
                            child: ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: _quests.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 14),
                              itemBuilder: (context, index) {
                                final quest = _quests[index];
                                return QuestCard(quest: quest, onTap: () => _open(quest));
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}
