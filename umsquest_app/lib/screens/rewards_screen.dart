import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/campus_badge.dart';
import '../models/campus_quest.dart';
import '../models/campus_reward.dart';
import '../models/campus_title.dart';
import '../models/quest_progress.dart';
import '../models/user_badge.dart';
import '../models/user_profile.dart';
import '../models/user_reward.dart';
import '../models/user_stats.dart';
import '../services/auth_service.dart';
import '../widgets/guest_save_sheet.dart';
import '../services/badges_service.dart';
import '../services/notifications_service.dart';
import '../services/quest_progress_service.dart';
import '../services/quests_service.dart';
import '../services/rewards_service.dart';
import '../services/theme_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/app_layout.dart';
import '../widgets/badge_artwork.dart';
import '../widgets/framed_avatar.dart';
import '../widgets/reward_theme.dart';
import '../widgets/user_avatar.dart';
import '../map/open_campus_map.dart';
import 'certificate_screen.dart';
import 'memory_album_screen.dart';
import 'leaderboard_screen.dart';
import 'profile_screen.dart';
import 'quests_screen.dart';
import 'unlocked_quests_screen.dart';

const _categories = ['All', 'Exploration', 'Eco', 'Academic', 'Special'];

String _categoryValue(String label) {
  switch (label) {
    case 'Exploration':
      return 'exploration';
    case 'Eco':
      return 'eco';
    case 'Academic':
      return 'academic';
    case 'Special':
      return 'special';
    case 'All':
    default:
      return 'all';
  }
}

/// The Rewards & Badges screen, reached from the dashboard's "Rewards"
/// quick action -- shown identically for both student and external
/// accounts, since badges are earned through quest progress that either
/// account type can genuinely accumulate.
///
/// The Rewards tab is a placeholder for now, per explicit instruction --
/// that module comes later. The Badges tab is fully real: on load, it
/// evaluates every not-yet-earned badge against this user's actual
/// progress (BadgesService.checkAndAwardBadges) and genuinely awards any
/// that are now met, rather than just displaying static content.
class RewardsScreen extends StatefulWidget {
  const RewardsScreen({super.key, this.initialTab = 'rewards'});

  /// 'rewards' or 'badges' -- lets other screens (e.g. Profile's "View
  /// All" badges link) deep-link straight to the tab they care about.
  final String initialTab;

  @override
  State<RewardsScreen> createState() => _RewardsScreenState();
}

class _RewardsScreenState extends State<RewardsScreen> {
  final BadgesService _badgesService = BadgesService();
  final QuestProgressService _progressService = QuestProgressService();
  final QuestsService _questsService = QuestsService();
  final RewardsService _rewardsService = RewardsService();
  final NotificationsService _notificationsService = NotificationsService();

  late String _selectedTab = widget.initialTab;
  String _selectedCategory = 'All';

  bool _isLoading = true;
  String? _error;

  List<CampusBadge> _allBadges = [];
  List<UserBadge> _earnedBadges = [];
  List<CampusTitle> _allTitles = [];
  UserStats _stats = const UserStats();
  List<QuestProgress> _completedProgress = [];
  Map<String, CampusQuest> _questsById = {};
  List<CampusBadge> _recentlyUnlocked = [];
  int _shownBadgeCount = 0;

  List<CampusReward> _allRewards = [];
  List<UserReward> _userRewards = [];
  bool _isClaiming = false;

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
      // Evaluate and award any newly-met badges FIRST, so the fetch right
      // after picks up anything just unlocked.
      final newlyUnlocked = await _badgesService.checkAndAwardBadges(
        userId,
        isStudent: context.read<AuthService>().userProfile?.userType == UserType.student,
      );

      final results = await Future.wait([
        _badgesService.fetchAllBadges(),
        _badgesService.getUserBadges(userId),
        _badgesService.fetchAllTitles(),
        _progressService.computeUserStats(userId),
        _progressService.getAllProgressForUser(userId),
        // Including deactivated quests, so past completions still count
        // towards badge progress.
        _questsService.fetchAllQuestsIncludingInactive(),
        _rewardsService.fetchAllRewards(),
        _rewardsService.getUserRewards(userId),
      ]);

      final progressByQuestId = results[4] as Map<String, QuestProgress>;
      final allQuests = results[5] as List<CampusQuest>;

      if (!mounted) return;
      setState(() {
        _allBadges = results[0] as List<CampusBadge>;
        _earnedBadges = results[1] as List<UserBadge>;
        _allTitles = results[2] as List<CampusTitle>;
        _stats = results[3] as UserStats;
        _completedProgress = progressByQuestId.values.where((p) => p.completionCount > 0).toList();
        _questsById = {for (final quest in allQuests) quest.id: quest};
        _recentlyUnlocked = newlyUnlocked;
        _allRewards = results[6] as List<CampusReward>;
        _userRewards = results[7] as List<UserReward>;
      });
      // Older claims get the price they were bought at saved onto them.
      _rewardsService.saveMissingPrices(_userRewards, _rewardsById);
      if (newlyUnlocked.isNotEmpty && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) showBadgesUnlocked(context, newlyUnlocked);
        });
      }
    } catch (error) {
      setState(() => _error = 'Could not load rewards: $error');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  bool _isEarned(String badgeId) => _earnedBadges.any((b) => b.badgeId == badgeId);

  bool _isClaimed(String rewardId) => _userRewards.any((r) => r.rewardId == rewardId);

  Map<String, CampusReward> get _rewardsById => {for (final reward in _allRewards) reward.id: reward};

  /// Available points = lifetime total minus what was paid for claimed
  /// rewards (the price at the time of each claim -- see
  /// UserReward.pointsSpent). Total points (used for level, titles and
  /// badges) never go down; this is just how much hasn't been spent yet.
  int get _availablePoints {
    final available = _stats.totalPoints - RewardsService.pointsSpent(_userRewards, _rewardsById);
    return available < 0 ? 0 : available;
  }

  void _showMessage(String message, {SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message), action: action));
  }

  Future<void> _claimReward(CampusReward reward) async {
    final userId = context.read<AuthService>().currentUser?.uid;
    final available = _availablePoints;
    if (userId == null || available < reward.pointsCost || _isClaiming) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text('Claim ${reward.name}?'),
        content: Text(
          'This uses ${reward.pointsCost} of your $available available points. '
          'You\'ll have ${available - reward.pointsCost} left. Your total points and level stay the same.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('Claim')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isClaiming = true);
    try {
      final claim = await _rewardsService.claimReward(userId, reward, availablePoints: available);
      final updatedUserRewards = await _rewardsService.getUserRewards(userId);
      if (mounted) setState(() => _userRewards = updatedUserRewards);

      // Best-effort -- a notification failing to send should never undo
      // a reward that was genuinely just claimed.
      try {
        await _notificationsService.notifyRewardClaimed(userId: userId, rewardName: reward.name);
      } catch (_) {
        // Not critical.
      }

      if (reward.rewardType == 'certificate') {
        _showMessage('${reward.name} claimed!', action: SnackBarAction(label: 'View', onPressed: () => _openCertificate(reward, claim)));
      } else if (reward.rewardType == 'profile_frame') {
        _showMessage('${reward.name} claimed!', action: SnackBarAction(label: 'Wear it', onPressed: () => _setFrame(reward.id)));
      } else if (reward.rewardType == 'app_theme') {
        _showMessage('${reward.name} claimed!', action: SnackBarAction(label: 'Apply', onPressed: () => _setTheme(reward)));
      } else if (reward.rewardType == 'challenge_access' || reward.rewardType == 'memory_album') {
        _showMessage('${reward.name} claimed!', action: SnackBarAction(label: 'Open', onPressed: () => _openReward(reward)));
      } else {
        _showMessage('${reward.name} claimed!');
      }
    } on StateError catch (error) {
      _showMessage(error.message);
      _load();
    } catch (error) {
      _showMessage('Could not claim reward: $error');
    } finally {
      if (mounted) setState(() => _isClaiming = false);
    }
  }

  void _openCertificate(CampusReward reward, UserReward claim) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => CertificateScreen(reward: reward, claim: claim)));
  }

  /// Challenge Access and Memory Album rewards open their own screens.
  void _openReward(CampusReward reward) {
    final Widget screen = reward.rewardType == 'memory_album' ? const MemoryAlbumScreen() : UnlockedQuestsScreen(reward: reward);
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }

  /// Applies a claimed App Theme (or goes back to the standard colours
  /// with null). Saved on the account, so it follows the player.
  Future<void> _setTheme(CampusReward? reward) async {
    final themeService = context.read<ThemeService>();
    try {
      await context.read<AuthService>().setActiveTheme(reward?.id);
      await themeService.applyTheme(reward);
      _showMessage(reward == null ? 'Back to the standard UMSQuest colours.' : '${reward.name} applied.');
    } catch (error) {
      _showMessage('$error'.replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _setFrame(String? rewardId) async {
    try {
      await context.read<AuthService>().setEquippedFrame(rewardId);
      _showMessage(rewardId == null ? 'Frame taken off.' : 'Frame on! Everyone sees it on your profile and the leaderboard.');
    } catch (error) {
      _showMessage('$error'.replaceFirst('Exception: ', ''));
    }
  }

  void _handleNavTap(String label) {
    switch (label) {
      case 'Home':
        Navigator.of(context).pop();
        break;
      case 'Map':
        openCampusMap(context);
        break;
      case 'Quests':
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const QuestsScreen()));
        break;
      case 'Ranks':
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LeaderboardScreen()));
        break;
      case 'Profile':
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProfileScreen()));
        break;
      default:
        break;
    }
  }

  String get _currentTitleName {
    final reached = _allTitles.where((t) => _stats.totalPoints >= t.pointsThreshold).toList()
      ..sort((a, b) => b.pointsThreshold.compareTo(a.pointsThreshold));
    if (reached.isNotEmpty) return reached.first.name;
    return 'Level ${_stats.level} Explorer';
  }

  CampusTitle? get _nextTitle {
    final unreached = _allTitles.where((t) => _stats.totalPoints < t.pointsThreshold).toList()
      ..sort((a, b) => a.pointsThreshold.compareTo(b.pointsThreshold));
    return unreached.isNotEmpty ? unreached.first : null;
  }

  /// The unearned badge closest to completion, for the "Title & Badge
  /// Progress" highlight -- picks whichever numeric-threshold badge has
  /// the highest completion percentage, since that's the most encouraging
  /// one to show.
  MapEntry<CampusBadge, (int, int)>? get _featuredInProgressBadge {
    final isStudent = context.read<AuthService>().userProfile?.userType == UserType.student;
    final unearned = _allBadges
        .where((b) => !_isEarned(b.id) && b.isAvailable && !b.isSecret && (!b.isStudentOnly || isStudent))
        .toList();
    MapEntry<CampusBadge, (int, int)>? best;
    double bestRatio = -1;

    for (final badge in unearned) {
      final progress = _badgeProgress(badge);
      if (progress == null || progress.$2 <= 0) continue;
      final ratio = progress.$1 / progress.$2;
      if (ratio > bestRatio) {
        bestRatio = ratio;
        best = MapEntry(badge, progress);
      }
    }
    return best;
  }

  (int, int)? _badgeProgress(CampusBadge badge) => _badgesService.progressTowardBadge(
        badge,
        _stats,
        _completedProgress,
        _questsById,
        earnedBadgeCount: _earnedBadges.length,
      );

  void _openBadge(CampusBadge badge) {
    final earned = _earnedBadges.where((b) => b.badgeId == badge.id);
    showBadgeDetailSheet(
      context,
      badge: badge,
      earned: earned.isNotEmpty,
      earnedAt: earned.isNotEmpty ? earned.first.earnedAt : null,
      requirement: badgeRequirementText(badge, _questsById),
      progress: _badgeProgress(badge),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final isStudent = context.watch<AuthService>().userProfile?.userType == UserType.student;
    // The catalogue: available rewards this account can claim, in the
    // admin's order (RewardsService.fetchAllRewards sorts them).
    final visibleRewards = _allRewards.where((r) => r.isAvailable && (!r.isStudentOnly || isStudent)).toList();
    // Active badges this account can earn, plus any it already earned.
    final myBadges = BadgesService.visibleBadges(
      _allBadges,
      _earnedBadges.map((b) => b.badgeId).toSet(),
      isStudent: isStudent,
    );
    _shownBadgeCount = myBadges.length;
    final visibleBadges = _selectedCategory == 'All'
        ? myBadges
        : myBadges.where((b) => b.category == _categoryValue(_selectedCategory)).toList();
    final collectedCount = myBadges.where((b) => _isEarned(b.id)).length;

    return Scaffold(
      backgroundColor: colors.scaffoldBackground,
      body: Column(
        children: [
          Container(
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
                padding: EdgeInsets.fromLTRB(AppLayout.pagePadding(context, regular: 20), 16, AppLayout.pagePadding(context, regular: 20), 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Rewards & Badges', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text('Redeem rewards. Unlock badges.', style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 13)),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        _TabPill(
                          label: 'Rewards',
                          icon: Icons.card_giftcard,
                          selected: _selectedTab == 'rewards',
                          onTap: () => setState(() => _selectedTab = 'rewards'),
                        ),
                        const SizedBox(width: 8),
                        _TabPill(
                          label: 'Badges',
                          icon: Icons.emoji_events,
                          selected: _selectedTab == 'badges',
                          onTap: () => setState(() => _selectedTab = 'badges'),
                        ),
                      ],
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
                    : _selectedTab == 'rewards'
                        ? _buildRewardsTab(colors, visibleRewards)
                        : _buildBadgesTab(colors, visibleBadges, collectedCount),
          ),
          AppBottomNav(activeLabel: '', onTap: _handleNavTap),
        ],
      ),
    );
  }

  Widget _buildRewardsTab(AppColors colors, List<CampusReward> visibleRewards) {
    final catalogue = visibleRewards.where((r) => !_isClaimed(r.id)).toList();
    final claimableCount = catalogue.where((r) => _availablePoints >= r.pointsCost).length;
    final equippedFrameId = context.watch<AuthService>().userProfile?.equippedFrameId;
    final activeThemeId = context.watch<ThemeService>().activeThemeId;
    final rewardsById = _rewardsById;
    final myRewards = [..._userRewards]..sort((a, b) => b.claimedAt.compareTo(a.claimedAt));

    return RefreshIndicator(
      onRefresh: _load,
      child: AbsorbPointer(
        absorbing: _isClaiming,
        child: ListView(
          padding: EdgeInsets.fromLTRB(AppLayout.pagePadding(context), 16, AppLayout.pagePadding(context), 24),
          children: [
            Row(
              children: [
                Expanded(child: _StatCard(colors: colors, icon: Icons.star, value: '$_availablePoints', label: 'Available')),
                const SizedBox(width: 10),
                Expanded(child: _StatCard(colors: colors, icon: Icons.card_giftcard, value: '$claimableCount', label: 'Claimable')),
                const SizedBox(width: 10),
                Expanded(child: _StatCard(colors: colors, icon: Icons.inventory_2_outlined, value: '${_userRewards.length}', label: 'Claimed')),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Available points go down when you claim a reward -- your total '
              'points (used for level, titles, and badges) never do.',
              style: TextStyle(color: colors.textSecondary, fontSize: 11.5, fontStyle: FontStyle.italic),
            ),

            if (myRewards.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text('My Rewards', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: colors.textPrimary)),
              const SizedBox(height: 12),
              ...myRewards.map((claim) {
                final reward = rewardsById[claim.rewardId];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _MyRewardTile(
                    colors: colors,
                    claim: claim,
                    reward: reward,
                    isEquipped: reward != null &&
                        (reward.rewardType == 'app_theme' ? activeThemeId == reward.id : equippedFrameId == reward.id),
                    onOpenCertificate: reward == null ? null : () => _openCertificate(reward, claim),
                    onOpen: reward == null ? null : () => _openReward(reward),
                    onToggleFrame: reward == null
                        ? null
                        : reward.rewardType == 'app_theme'
                            ? () => _setTheme(activeThemeId == reward.id ? null : reward)
                            : () => _setFrame(equippedFrameId == reward.id ? null : reward.id),
                  ),
                );
              }),
            ],

            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text('Available Rewards', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: colors.textPrimary)),
                ),
                const SizedBox(width: 8),
                Text('$_availablePoints pts', style: TextStyle(color: AppColors.brandGreen, fontWeight: FontWeight.w800, fontSize: 13)),
              ],
            ),
            const SizedBox(height: 12),
            if (catalogue.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Center(
                  child: Text(
                    visibleRewards.isEmpty ? 'No rewards available yet.' : 'You\'ve claimed every reward. New ones will appear here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w600),
                  ),
                ),
              )
            else
              ...catalogue.map((reward) => Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: _RewardCard(
                      colors: colors,
                      reward: reward,
                      currentPoints: _availablePoints,
                      isClaimed: false,
                      // Guests can't claim certificates until they save.
                      lockedForGuest: context.watch<AuthService>().isGuest && reward.rewardType == 'certificate',
                      onClaim: () => _claimReward(reward),
                      onSaveProgress: () => showGuestSaveSheet(context),
                    ),
                  )),
          ],
        ),
      ),
    );
  }

  Widget _buildBadgesTab(AppColors colors, List<CampusBadge> visibleBadges, int collectedCount) {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(AppLayout.pagePadding(context), 16, AppLayout.pagePadding(context), 24),
        children: [
          if (_recentlyUnlocked.isNotEmpty) ...[
            _RecentlyUnlockedBanner(colors: colors, badges: _recentlyUnlocked),
            const SizedBox(height: 16),
          ],
          Row(
            children: [
              Expanded(child: _StatCard(colors: colors, icon: Icons.military_tech, value: '$collectedCount', label: 'Badges')),
              const SizedBox(width: 10),
              Expanded(child: _StatCard(colors: colors, icon: Icons.workspace_premium, value: _currentTitleName, label: 'Title', isTitle: true)),
              const SizedBox(width: 10),
              Expanded(child: _StatCard(colors: colors, icon: Icons.bolt, value: '${_stats.questsCompletedCount}', label: 'Quests')),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: colors.successBackground, borderRadius: BorderRadius.circular(16)),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: colors.cardBackground, borderRadius: BorderRadius.circular(12)),
                  child: Icon(Icons.auto_awesome, color: AppColors.brandGreen, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Badges are automatic', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: colors.textPrimary)),
                      const SizedBox(height: 2),
                      Text('Unlocked automatically as you progress.', style: TextStyle(color: colors.textSecondary, fontSize: 12.5)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text('Title & Badge Progress', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: colors.textPrimary)),
          const SizedBox(height: 10),
          _ProgressCard(
            colors: colors,
            eyebrow: 'CURRENT TITLE',
            title: _currentTitleName,
            trailing: const Icon(Icons.check_circle, color: Color(0xFF22C55E), size: 20),
            caption: 'Active automatically',
            progress: 1,
          ),
          if (_nextTitle != null) ...[
            const SizedBox(height: 10),
            _ProgressCard(
              colors: colors,
              eyebrow: 'NEXT TITLE',
              title: _nextTitle!.name,
              caption: 'Reach ${_nextTitle!.pointsThreshold} points',
              progress: (_stats.totalPoints / _nextTitle!.pointsThreshold).clamp(0, 1).toDouble(),
            ),
          ],
          if (_featuredInProgressBadge != null) ...[
            const SizedBox(height: 10),
            _ProgressCard(
              colors: colors,
              eyebrow: 'CHALLENGE BADGE',
              title: _featuredInProgressBadge!.key.name,
              caption: '${_featuredInProgressBadge!.value.$1}/${_featuredInProgressBadge!.value.$2} · '
                  '${badgeRequirementText(_featuredInProgressBadge!.key, _questsById)}',
              progress: (_featuredInProgressBadge!.value.$1 / _featuredInProgressBadge!.value.$2).clamp(0, 1).toDouble(),
            ),
          ],
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text('$collectedCount/$_shownBadgeCount badges collected', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: colors.textPrimary)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: _shownBadgeCount == 0 ? 0 : collectedCount / _shownBadgeCount,
              minHeight: 8,
              backgroundColor: colors.progressTrack,
              valueColor: const AlwaysStoppedAnimation(Color(0xFF22C55E)),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            // 36 at normal text size; taller when the text is larger, so
            // the chips aren't squeezed.
            height: math.max(36.0, MediaQuery.textScalerOf(context).scale(12.5) * 1.4 + 20),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _categories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final category = _categories[index];
                final selected = _selectedCategory == category;
                return ChoiceChip(
                  label: Text(category),
                  selected: selected,
                  onSelected: (_) => setState(() => _selectedCategory = category),
                  selectedColor: AppColors.brandGreen,
                  backgroundColor: colors.cardBackground,
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : colors.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                  side: BorderSide(color: selected ? AppColors.brandGreen : colors.cardBorder),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              // Same shape as before (width / 0.78), but never shorter than
              // the art, the name and two lines of description need, so
              // large text doesn't overflow the cells.
              final textScaler = MediaQuery.textScalerOf(context);
              final cellWidth = (constraints.maxWidth - 2 * 12) / 3;
              // Line heights vary by font, so allow 1.45x the font size per line.
              final contentHeight = 4 + 60 + 8 + textScaler.scale(12) * 1.45 + 2 + textScaler.scale(10) * 1.45 * 2 + 4;
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: visibleBadges.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 16,
                  mainAxisExtent: math.max(cellWidth / 0.78, contentHeight),
                ),
                itemBuilder: (context, index) {
                  final badge = visibleBadges[index];
                  return _BadgeGridItem(colors: colors, badge: badge, isEarned: _isEarned(badge.id), onTap: () => _openBadge(badge));
                },
              );
            },
          ),
        ],
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({required this.label, required this.icon, required this.selected, required this.onTap});
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.white.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 14, color: selected ? AppColors.brandGreen : Colors.white),
              const SizedBox(width: 5),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label, maxLines: 1, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: selected ? AppColors.brandGreen : Colors.white)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.colors, required this.icon, required this.value, required this.label, this.isTitle = false});
  final AppColors colors;
  final IconData icon;
  final String value;
  final String label;
  final bool isTitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      decoration: BoxDecoration(color: colors.cardBackground, borderRadius: BorderRadius.circular(16), border: Border.all(color: colors.cardBorder)),
      child: Column(
        children: [
          Icon(icon, size: 20, color: AppColors.brandGold),
          const SizedBox(height: 6),
          Text(
            value,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: isTitle ? 13 : 16, color: colors.textPrimary),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, maxLines: 1, style: TextStyle(color: colors.textSecondary, fontSize: 11, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.colors, required this.eyebrow, required this.title, required this.caption, required this.progress, this.trailing});
  final AppColors colors;
  final String eyebrow;
  final String title;
  final String caption;
  final double progress;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: colors.cardBackground, borderRadius: BorderRadius.circular(16), border: Border.all(color: colors.cardBorder)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(eyebrow, style: TextStyle(color: colors.textSecondary, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 0.4)),
                    const SizedBox(height: 2),
                    Text(title, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: colors.textPrimary)),
                  ],
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 4),
          Text(caption, style: TextStyle(color: colors.textSecondary, fontSize: 12)),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: colors.progressTrack,
              valueColor: const AlwaysStoppedAnimation(Color(0xFF22C55E)),
            ),
          ),
        ],
      ),
    );
  }
}

class _RewardCard extends StatelessWidget {
  const _RewardCard({
    required this.colors,
    required this.reward,
    required this.currentPoints,
    required this.isClaimed,
    required this.onClaim,
    this.lockedForGuest = false,
    this.onSaveProgress,
  });

  final AppColors colors;
  final CampusReward reward;
  final int currentPoints;
  final bool isClaimed;
  final VoidCallback onClaim;
  final bool lockedForGuest;
  final VoidCallback? onSaveProgress;

  @override
  Widget build(BuildContext context) {
    final style = rewardIconStyle(reward.icon);
    final isAffordable = currentPoints >= reward.pointsCost;
    final progress = reward.pointsCost == 0 ? 1.0 : (currentPoints / reward.pointsCost).clamp(0, 1).toDouble();
    final pointsNeeded = (reward.pointsCost - currentPoints).clamp(0, reward.pointsCost);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.cardBackground,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _RewardThumb(colors: colors, reward: reward, size: 56, locked: !isAffordable && !isClaimed, style: style),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(child: Text(reward.name, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: colors.textPrimary))),
                        if (reward.isStudentOnly) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(color: const Color(0xFF6D28D9), borderRadius: BorderRadius.circular(999)),
                            child: const Text('Student', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 9.5)),
                          ),
                        ],
                      ],
                    ),
                    Text(reward.typeLabel, style: TextStyle(color: colors.textSecondary, fontSize: 12)),
                  ],
                ),
              ),
              Text('${reward.pointsCost} pts', style: const TextStyle(color: Color(0xFFD97706), fontWeight: FontWeight.w800, fontSize: 13)),
            ],
          ),
          const SizedBox(height: 10),
          Text(reward.description, style: TextStyle(fontSize: 13, height: 1.4, color: colors.textPrimary)),
          const SizedBox(height: 14),
          if (isClaimed)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(color: colors.successBackground, borderRadius: BorderRadius.circular(14)),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.check_circle, color: colors.successText, size: 18),
                  const SizedBox(width: 6),
                  Text('Claimed', style: TextStyle(color: colors.successText, fontWeight: FontWeight.w800)),
                ],
              ),
            )
          else if (lockedForGuest)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onSaveProgress,
                icon: Icon(Icons.lock_outline, size: 18, color: AppColors.brandGreen),
                label: Text(
                  'Save your progress to unlock',
                  style: TextStyle(color: AppColors.brandGreen, fontWeight: FontWeight.w800),
                ),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  side: BorderSide(color: AppColors.brandGreen, width: 1.5),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            )
          else if (isAffordable)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: onClaim,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.brandGreen,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: const Text('Claim Reward', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
              ),
            )
          else ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Progress', style: TextStyle(color: colors.textSecondary, fontSize: 12, fontWeight: FontWeight.w700)),
                Text('${(progress * 100).round()}%', style: TextStyle(color: colors.textSecondary, fontSize: 12, fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 7,
                backgroundColor: colors.progressTrack,
                valueColor: const AlwaysStoppedAnimation(Color(0xFF22C55E)),
              ),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(color: colors.progressTrack, borderRadius: BorderRadius.circular(14)),
              child: Center(
                child: Text('Need $pointsNeeded more points', style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w700, fontSize: 13)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Reward image (or the certificate/frame itself), else the type icon.
class _RewardThumb extends StatelessWidget {
  const _RewardThumb({required this.colors, required this.reward, required this.size, required this.style, this.locked = false});
  final AppColors colors;
  final CampusReward? reward;
  final double size;
  final RewardIconStyle style;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final bytes = reward?.thumbBytes;
    final isFrame = reward?.thumbIsFrame ?? false;
    final r = reward;
    // A theme without its own image shows its colours.
    if (bytes == null && r != null && r.rewardType == 'app_theme') {
      return _ThemeSwatch(palette: ThemeService.paletteOf(r), size: size);
    }
    Widget child;
    if (bytes != null) {
      child = Image.memory(bytes, fit: isFrame ? BoxFit.contain : BoxFit.cover, gaplessPlayback: true);
      if (locked) {
        child = Stack(
          fit: StackFit.expand,
          children: [
            ColorFiltered(colorFilter: const ColorFilter.mode(Colors.grey, BlendMode.saturation), child: child),
            Align(
              alignment: Alignment.bottomRight,
              child: Container(
                margin: const EdgeInsets.all(3),
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(color: colors.cardBackground, shape: BoxShape.circle),
                child: Icon(Icons.lock, size: 12, color: colors.iconMuted),
              ),
            ),
          ],
        );
      }
    } else {
      child = Icon(locked ? Icons.lock : style.icon, color: locked ? colors.iconMuted : Colors.white, size: size * 0.42);
    }
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      padding: bytes != null && isFrame ? const EdgeInsets.all(3) : EdgeInsets.zero,
      decoration: BoxDecoration(
        color: bytes != null ? colors.cardBackgroundSubtle : (locked ? colors.progressTrack : style.background),
        borderRadius: BorderRadius.circular(14),
      ),
      child: child,
    );
  }
}

/// A claimed reward with what the player can do with it.
class _MyRewardTile extends StatelessWidget {
  const _MyRewardTile({
    required this.colors,
    required this.claim,
    required this.reward,
    required this.isEquipped,
    required this.onOpenCertificate,
    required this.onToggleFrame,
    required this.onOpen,
  });

  final AppColors colors;
  final UserReward claim;
  final CampusReward? reward;
  final bool isEquipped;
  final VoidCallback? onOpenCertificate;
  final VoidCallback? onToggleFrame;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final r = reward;
    final type = r?.rewardType ?? claim.rewardType ?? 'certificate';
    final style = rewardIconStyle(r?.icon ?? 'certificate');
    final date = claim.claimedAt;
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

    Widget action;
    if (r == null) {
      action = Text('No longer offered', style: TextStyle(color: colors.textSecondary, fontSize: 12));
    } else if (type == 'certificate') {
      action = _TileButton(label: 'View', icon: Icons.visibility_outlined, onTap: onOpenCertificate);
    } else if (type == 'profile_frame') {
      action = _TileButton(
        label: isEquipped ? 'Unequip' : 'Equip',
        icon: isEquipped ? Icons.remove_circle_outline : Icons.check_circle_outline,
        onTap: onToggleFrame,
        outlined: isEquipped,
      );
    } else if (type == 'challenge_access') {
      action = _TileButton(label: 'Play', icon: Icons.lock_open, onTap: onOpen);
    } else if (type == 'memory_album') {
      action = _TileButton(label: 'Open', icon: Icons.photo_album_outlined, onTap: onOpen);
    } else {
      action = _TileButton(
        label: isEquipped ? 'Remove' : 'Apply',
        icon: isEquipped ? Icons.format_color_reset_outlined : Icons.palette_outlined,
        onTap: onToggleFrame,
        outlined: isEquipped,
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.cardBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isEquipped ? AppColors.brandGreen : colors.cardBorder, width: isEquipped ? 1.5 : 1),
      ),
      child: Row(
        children: [
          if (type == 'profile_frame' && r != null)
            FutureBuilder<FrameStyle?>(
              future: loadFrameStyle(r.id, reward: r),
              builder: (context, snapshot) {
                final frame = snapshot.data;
                final profile = context.watch<AuthService>().userProfile;
                final name = profile?.displayName ?? '';
                final avatar = UserAvatar(
                  photoBase64: profile?.photoBase64,
                  initial: name.isNotEmpty ? name[0].toUpperCase() : '?',
                  backgroundColor: AppColors.brandGreen,
                  radius: 24 * (frame?.photoScale ?? 1),
                );
                if (frame == null) return _RewardThumb(colors: colors, reward: r, size: 48, style: style);
                return framedAvatarStack(size: 48, frame: frame, avatar: avatar);
              },
            )
          else if (type == 'app_theme' && r != null && r.thumbBytes == null)
            _ThemeSwatch(palette: ThemeService.paletteOf(r), size: 48)
          else
            _RewardThumb(colors: colors, reward: r, size: 48, style: style),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r?.name ?? claim.rewardName ?? 'Reward',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: colors.textPrimary),
                ),
                const SizedBox(height: 2),
                Text(
                  isEquipped ? (type == 'app_theme' ? 'In use' : 'Wearing now') : 'Claimed ${date.day} ${months[date.month - 1]} ${date.year}',
                  style: TextStyle(
                    color: isEquipped ? colors.successText : colors.textSecondary,
                    fontSize: 12,
                    fontWeight: isEquipped ? FontWeight.w800 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          action,
        ],
      ),
    );
  }
}

/// An App Theme's colours: header gradient with a button-colour dot.
class _ThemeSwatch extends StatelessWidget {
  const _ThemeSwatch({required this.palette, required this.size});
  final ThemePalette palette;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [palette.headerStart, palette.headerEnd],
        ),
      ),
      alignment: Alignment.bottomRight,
      padding: const EdgeInsets.all(6),
      child: Container(
        width: size * 0.32,
        height: size * 0.32,
        decoration: BoxDecoration(
          color: palette.primary,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2),
        ),
      ),
    );
  }
}

class _TileButton extends StatelessWidget {
  const _TileButton({required this.label, required this.icon, required this.onTap, this.outlined = false});
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return ElevatedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 16, color: outlined ? colors.textSecondary : Colors.white),
      label: Text(label, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: outlined ? colors.textSecondary : Colors.white)),
      style: ElevatedButton.styleFrom(
        backgroundColor: outlined ? colors.progressTrack : AppColors.brandGreen,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        minimumSize: const Size(0, 0),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      ),
    );
  }
}

class _BadgeGridItem extends StatelessWidget {
  const _BadgeGridItem({required this.colors, required this.badge, required this.isEarned, required this.onTap});
  final AppColors colors;
  final CampusBadge badge;
  final bool isEarned;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hidden = !isEarned && badge.isSecret;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Column(
        children: [
          const SizedBox(height: 4),
          BadgeArtwork(badge: badge, earned: isEarned, size: 60),
          const SizedBox(height: 8),
          Text(
            hidden ? '???' : badge.name,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: isEarned ? colors.textPrimary : colors.iconMuted),
          ),
          const SizedBox(height: 2),
          // Flexible: if a font runs taller than expected, the description
          // is cut short instead of overflowing the grid cell.
          Flexible(
            child: Text(
              isEarned ? rarityLabel(badge.rarity) : (hidden ? 'Secret badge' : badge.description),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                color: isEarned ? rarityColor(badge.rarity) : colors.iconMuted,
                fontWeight: isEarned ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecentlyUnlockedBanner extends StatelessWidget {
  const _RecentlyUnlockedBanner({required this.colors, required this.badges});
  final AppColors colors;
  final List<CampusBadge> badges;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.warningBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFF5D98B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('🎉', style: TextStyle(fontSize: 14)),
              const SizedBox(width: 6),
              Flexible(
                child: Text('RECENTLY AUTO-UNLOCKED', style: TextStyle(color: colors.warningText, fontWeight: FontWeight.w800, fontSize: 11.5, letterSpacing: 0.3)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...badges.map((badge) {
            return Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  BadgeArtwork(badge: badge, earned: true, size: 40),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(badge.name, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: colors.textPrimary)),
                        Text(badge.description, style: TextStyle(color: colors.warningText, fontSize: 11.5, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}
