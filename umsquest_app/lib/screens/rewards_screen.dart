import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/campus_badge.dart';
import '../models/campus_quest.dart';
import '../models/localized_text.dart';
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
import '../services/tour_run.dart';
import '../theme/app_colors.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/app_layout.dart';
import '../widgets/badge_artwork.dart';
import '../widgets/badge_theme.dart' show badgeCategoryLabel;
import '../widgets/framed_avatar.dart';
import '../widgets/game_button.dart';
import '../widgets/game_card.dart';
import '../widgets/count_up_text.dart';
import '../widgets/game_entrance.dart';
import '../widgets/game_pressable.dart';
import '../widgets/game_sparkle.dart';
import '../widgets/game_header.dart';
import '../widgets/event_bits.dart' show formatCount;
import '../widgets/game_stat_tile.dart';
import '../widgets/game_progress_bar.dart';
import '../widgets/game_tabs.dart';
import '../widgets/reward_moment.dart';
import '../widgets/reward_theme.dart';
import '../widgets/user_avatar.dart';
import '../widgets/game_error_state.dart';
import 'certificate_screen.dart';
import 'memory_album_screen.dart';
import 'unlocked_quests_screen.dart';
import '../utils/friendly_error.dart';
import 'app_tabs.dart';
import '../utils/app_dates.dart';
import '../widgets/app_icon.dart';

const _categories = ['All', 'Exploration', 'Eco', 'Academic', 'Special'];

/// A category chip's text in the app's language (the English is its key).
String _categoryShown(String label) => label == 'All' ? tr('All', 'Semua') : badgeCategoryLabel(_categoryValue(label));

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
  const RewardsScreen({super.key, this.initialTab = 'rewards', this.navTab = 'Home'});

  /// 'rewards' or 'badges' -- lets other screens (e.g. Profile's "View
  /// All" badges link) deep-link straight to the tab they care about.
  final String initialTab;

  /// The bottom-nav tab to highlight: Rewards has no tab of its own, so it
  /// shows the one it was opened from (Home unless told otherwise).
  final String navTab;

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

  /// Finished campus tours (the toursCompleted badges' progress).
  int _toursCompleted = 0;
  Map<String, CampusQuest> _questsById = {};
  List<CampusBadge> _recentlyUnlocked = [];
  int _shownBadgeCount = 0;

  List<CampusReward> _allRewards = [];
  List<UserReward> _userRewards = [];
  bool _isClaiming = false;

  /// Cards that already arrived during this visit (GameEntrance), so they
  /// don't replay when scrolled back into view.
  final Set<Object> _arrived = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// [force]: read the server now (pull to refresh). What's on screen
  /// stays while it reads; the spinner is only for the first load.
  Future<void> _load({bool force = false}) async {
    final userId = context.read<AuthService>().currentUser?.uid;
    if (userId == null) {
      setState(() => _isLoading = false);
      return;
    }

    setState(() {
      _isLoading = _allRewards.isEmpty && _allBadges.isEmpty;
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
        _badgesService.fetchAllBadges(force: force),
        _badgesService.getUserBadges(userId, force: force),
        _badgesService.fetchAllTitles(),
        _progressService.computeUserStats(userId, force: force),
        _progressService.getAllProgressForUser(userId),
        // Including deactivated quests, so past completions still count
        // towards badge progress.
        _questsService.fetchAllQuestsIncludingInactive(),
        _rewardsService.fetchAllRewards(),
        _rewardsService.getUserRewards(userId, force: force),
        TourRunStore.completedCount(userId),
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
        _toursCompleted = results[8] as int;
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
      if (!mounted) return;
      // A failed refresh keeps what's on screen and says so.
      if (_allRewards.isEmpty && _allBadges.isEmpty) {
        setState(() => _error = tr('Could not load rewards. ${friendlyError(error)}', 'Ganjaran tidak dapat dimuatkan. ${friendlyError(error)}'));
      } else {
        _showMessage(tr('Could not refresh. ${friendlyError(error)}', 'Tidak dapat dimuat semula. ${friendlyError(error)}'));
      }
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
        title: Text(tr('Claim ${reward.name}?', 'Tuntut ${reward.name}?')),
        content: Text(
          tr(
            'This uses ${reward.pointsCost} of your $available available points. '
                'You\'ll have ${available - reward.pointsCost} left. Your total points and level stay the same.',
            'Ini menggunakan ${reward.pointsCost} daripada $available mata anda yang tersedia. '
                'Baki anda ${available - reward.pointsCost} mata. Jumlah mata dan tahap anda kekal sama.',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: Text(tr('Cancel', 'Batal'))),
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: Text(tr('Claim', 'Tuntut'))),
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
        await _notificationsService.notifyRewardClaimed(userId: userId, rewardName: reward.nameEn, rewardNameMs: msText(reward.ms, 'name'));
      } catch (_) {
        // Not critical.
      }

      if (!mounted) return;
      setState(() => _isClaiming = false);
      await _celebrateClaim(reward, claim, pointsLeft: available - reward.pointsCost);
    } on StateError catch (error) {
      _showMessage(error.message);
      _load();
    } catch (error) {
      _showMessage(tr('Could not claim reward. ${friendlyError(error)}', 'Ganjaran tidak dapat dituntut. ${friendlyError(error)}'));
    } finally {
      if (mounted) setState(() => _isClaiming = false);
    }
  }

  /// The full-screen "Reward unlocked!" moment, with the one thing to do
  /// with this reward as its main button.
  Future<void> _celebrateClaim(CampusReward reward, UserReward claim, {required int pointsLeft}) async {
    final (String? label, IconData? icon, VoidCallback? use) = switch (reward.rewardType) {
      'certificate' => (tr('View certificate', 'Lihat sijil'), Icons.visibility_outlined, () => _openCertificate(reward, claim)),
      'profile_frame' => (tr('Wear it now', 'Pakai sekarang'), Icons.check_circle_outline, () => _setFrame(reward.id)),
      'app_theme' => (tr('Apply theme', 'Guna tema'), Icons.palette_outlined, () => _setTheme(reward)),
      'challenge_access' => (tr('Play now', 'Main sekarang'), Icons.lock_open, () => _openReward(reward)),
      'memory_album' => (tr('Open album', 'Buka album'), Icons.photo_album_outlined, () => _openReward(reward)),
      _ => (null, null, null),
    };
    final style = rewardIconStyle(reward.icon);
    final chosen = await showRewardMoment(
      context,
      eyebrow: tr('REWARD UNLOCKED!', 'GANJARAN DIBUKA!'),
      title: reward.name,
      subtitle: tr('You spent ${reward.pointsCost} points · $pointsLeft left', 'Anda membelanjakan ${reward.pointsCost} mata · baki $pointsLeft'),
      body: reward.description.isEmpty ? null : reward.description,
      // Built inside the moment, where AppColors can follow the theme.
      art: Builder(builder: (context) {
        final colors = AppColors.of(context);
        return Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: colors.cardBackground, borderRadius: BorderRadius.circular(18)),
          child: _RewardThumb(colors: colors, reward: reward, size: 112, style: style),
        );
      }),
      glow: style.background,
      doneLabel: label == null ? tr('Awesome!', 'Hebat!') : tr('Later', 'Nanti'),
      actionLabel: label,
      actionIcon: icon,
    );
    if (chosen && mounted) use?.call();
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
      _showMessage(reward == null
          ? tr('Back to the standard UMSQuest colours.', 'Kembali kepada warna asal UMSQuest.')
          : tr('${reward.name} applied.', '${reward.name} digunakan.'));
    } catch (error) {
      _showMessage(friendlyError(error));
    }
  }

  Future<void> _setFrame(String? rewardId) async {
    try {
      await context.read<AuthService>().setEquippedFrame(rewardId);
      _showMessage(rewardId == null
          ? tr('Frame taken off.', 'Bingkai ditanggalkan.')
          : tr('Frame on! Everyone sees it on your profile and the leaderboard.', 'Bingkai dipakai! Semua orang dapat melihatnya pada profil anda dan carta kedudukan.'));
    } catch (error) {
      _showMessage(friendlyError(error));
    }
  }

  void _handleNavTap(String label) {
    // The highlighted tab is the screen Rewards was opened from: go back to it.
    if (label == widget.navTab) {
      Navigator.of(context).pop();
      return;
    }
    openTab(context, label);
  }

  String get _currentTitleName => CampusTitle.nameFor(_allTitles, _stats.totalPoints);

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
        toursCompleted: _toursCompleted,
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
          GameHeader(
            title: tr('Rewards & Badges', 'Ganjaran & Lencana'),
            subtitle: tr('Redeem rewards. Unlock badges.', 'Tebus ganjaran. Buka lencana.'),
            bottom: GameTabs<String>(
              tabs: [
                GameTab(value: 'rewards', label: tr('Rewards', 'Ganjaran'), icon: Icons.card_giftcard),
                GameTab(value: 'badges', label: tr('Badges', 'Lencana'), icon: Icons.emoji_events),
              ],
              selected: _selectedTab,
              onChanged: (value) => setState(() => _selectedTab = value),
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? GameErrorState(message: _error!, onRetry: _load)
                    : _selectedTab == 'rewards'
                        ? _buildRewardsTab(colors, visibleRewards)
                        : _buildBadgesTab(colors, visibleBadges, collectedCount),
          ),
          AppBottomNav(activeLabel: widget.navTab, onTap: _handleNavTap),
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
    final isGuest = context.watch<AuthService>().isGuest;
    bool lockedForGuest(CampusReward reward) => isGuest && reward.rewardType == 'certificate';
    // Only the first reward the player can claim right now shines (at most
    // two shining things per screen).
    String? shiningId;
    for (final reward in catalogue) {
      if (_availablePoints >= reward.pointsCost && !lockedForGuest(reward)) {
        shiningId = reward.id;
        break;
      }
    }
    // The next reward to save up for: the cheapest one still out of reach.
    CampusReward? nextGoal;
    for (final reward in catalogue) {
      if (lockedForGuest(reward) || reward.pointsCost <= _availablePoints) continue;
      if (nextGoal == null || reward.pointsCost < nextGoal.pointsCost) nextGoal = reward;
    }

    return RefreshIndicator(
      onRefresh: () => _load(force: true),
      child: AbsorbPointer(
        absorbing: _isClaiming,
        child: ListView(
          padding: EdgeInsets.fromLTRB(AppLayout.pagePadding(context), 16, AppLayout.pagePadding(context), 24),
          children: [
            _PointsHero(available: _availablePoints, claimable: claimableCount, nextGoal: nextGoal, played: _arrived),
            const SizedBox(height: 16),
            // Raised coin tiles (the Profile and dashboard stats' look),
            // still: there's nowhere for them to open.
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: GameStatTile(
                      horizontal: true,
                      icon: Icons.card_giftcard_rounded,
                      label: tr('Claimable', 'Boleh dituntut'),
                      value: claimableCount,
                      gem: colors.actionRewards,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GameStatTile(
                      horizontal: true,
                      icon: Icons.inventory_2_rounded,
                      label: tr('Claimed', 'Dituntut'),
                      value: _userRewards.length,
                      gem: AppColors.brandGreen,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              tr('Available points go down when you claim a reward -- your total '
              'points (used for level, titles, and badges) never do.', 'Mata tersedia berkurang apabila anda menuntut ganjaran -- jumlah mata anda (untuk tahap, gelaran dan lencana) tidak pernah berkurang.'),
              style: TextStyle(color: colors.textSecondary, fontSize: 11.5, fontStyle: FontStyle.italic),
            ),

            if (myRewards.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text(tr('My Rewards', 'Ganjaran Saya'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: colors.textPrimary)),
              const SizedBox(height: 12),
              ...myRewards.indexed.map((entry) {
                final (index, claim) = entry;
                final reward = rewardsById[claim.rewardId];
                return GameEntrance(
                  index: index,
                  id: 'claimed:${claim.rewardId}',
                  played: _arrived,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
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
                  ),
                );
              }),
            ],

            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(tr('Available Rewards', 'Ganjaran Tersedia'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: colors.textPrimary)),
                ),
                const SizedBox(width: 8),
                Text(tr('$_availablePoints pts', '$_availablePoints mata'), style: TextStyle(color: colors.pointsText, fontWeight: FontWeight.w800, fontSize: 13)),
              ],
            ),
            const SizedBox(height: 12),
            if (catalogue.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Center(
                  child: Text(
                    visibleRewards.isEmpty
                        ? tr('No rewards available yet.', 'Belum ada ganjaran tersedia.')
                        : tr('You\'ve claimed every reward. New ones will appear here.', 'Anda telah menuntut semua ganjaran. Ganjaran baharu akan dipaparkan di sini.'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w600),
                  ),
                ),
              )
            else
              ...catalogue.indexed.map((entry) {
                final (index, reward) = entry;
                return GameEntrance(
                  index: myRewards.length + index,
                  id: 'reward:${reward.id}',
                  played: _arrived,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: _RewardCard(
                      colors: colors,
                      reward: reward,
                      currentPoints: _availablePoints,
                      isClaimed: false,
                      // Guests can't claim certificates until they save.
                      lockedForGuest: lockedForGuest(reward),
                      shine: reward.id == shiningId,
                      onClaim: () => _claimReward(reward),
                      onSaveProgress: () => showGuestSaveSheet(context),
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _buildBadgesTab(AppColors colors, List<CampusBadge> visibleBadges, int collectedCount) {
    return RefreshIndicator(
      onRefresh: () => _load(force: true),
      child: ListView(
        padding: EdgeInsets.fromLTRB(AppLayout.pagePadding(context), 16, AppLayout.pagePadding(context), 24),
        children: [
          _TitleHero(
            current: _currentTitleName,
            next: _nextTitle,
            totalPoints: _stats.totalPoints,
            played: _arrived,
          ),
          const SizedBox(height: 16),
          if (_recentlyUnlocked.isNotEmpty) ...[
            _RecentlyUnlockedBanner(colors: colors, badges: _recentlyUnlocked),
            const SizedBox(height: 16),
          ],
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: GameStatTile(
                    horizontal: true,
                    icon: Icons.military_tech_rounded,
                    label: tr('Badges', 'Lencana'),
                    value: collectedCount,
                    gem: AppColors.treasureGold,
                    gold: true,
                    ink: colors.achievementText,
                    wash: colors.achievementBackground,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GameStatTile(
                    horizontal: true,
                    icon: Icons.flag_rounded,
                    label: tr('Quests', 'Misi'),
                    value: _stats.questsCompletedCount,
                    gem: AppColors.brandGreen,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          GameCard(
            edge: AppColors.treasureGoldDeep,
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                GameCoin(icon: Icons.auto_awesome, gem: AppColors.treasureGold, gold: true, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr('Badges are automatic', 'Lencana diberikan secara automatik'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: colors.textPrimary)),
                      const SizedBox(height: 2),
                      Text(tr('Unlocked automatically as you progress.', 'Dibuka secara automatik apabila anda maju.'), style: TextStyle(color: colors.textSecondary, fontSize: 12.5)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (_featuredInProgressBadge != null) ...[
            const SizedBox(height: 20),
            Text(tr('Badge Progress', 'Kemajuan Lencana'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: colors.textPrimary)),
            const SizedBox(height: 10),
            _ProgressCard(
              colors: colors,
              eyebrow: tr('CHALLENGE BADGE', 'LENCANA CABARAN'),
              title: _featuredInProgressBadge!.key.name,
              accent: rarityColor(_featuredInProgressBadge!.key.rarity),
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
                child: Text(tr('$collectedCount/$_shownBadgeCount badges collected', '$collectedCount/$_shownBadgeCount lencana dikumpul'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: colors.textPrimary)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          GameProgressBar(value: _shownBadgeCount == 0 ? 0 : collectedCount / _shownBadgeCount, chunky: true, semanticsLabel: tr('Badges collected', 'Lencana dikumpul')),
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
                  label: Text(_categoryShown(category)),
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
                  return GameEntrance(
                    index: index,
                    id: 'badge:${badge.id}',
                    played: _arrived,
                    child: _BadgeGridItem(colors: colors, badge: badge, isEarned: _isEarned(badge.id), onTap: () => _openBadge(badge)),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }
}

/// The Rewards tab's hero (Level 1): the points the player can spend,
/// counting up, how many rewards are ready, and the next reward to save up
/// for with a gold bar. Every figure is real.
class _PointsHero extends StatelessWidget {
  const _PointsHero({required this.available, required this.claimable, required this.nextGoal, required this.played});

  final int available;
  final int claimable;
  final CampusReward? nextGoal;
  final Set<Object> played;

  @override
  Widget build(BuildContext context) {
    final goal = nextGoal;
    final white70 = Colors.white.withValues(alpha: 0.82);
    return GameCard.hero(
      played: played,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('YOUR POINTS', 'MATA ANDA'),
            style: TextStyle(color: AppColors.treasureGold, fontWeight: FontWeight.w900, fontSize: 11, letterSpacing: 0.6),
          ),
          const SizedBox(height: 2),
          const SizedBox(height: 4),
          Row(
            children: [
              GameCoin(icon: Icons.star_rounded, gem: AppColors.of(context).pointsGem, size: 40),
              const SizedBox(width: 10),
              Flexible(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.end,
                  spacing: 6,
                  children: [
                    CountUpText(available, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 30, height: 1.1)),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(tr('to spend', 'untuk dibelanjakan'), style: TextStyle(color: white70, fontWeight: FontWeight.w800, fontSize: 13)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (claimable > 0) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                GameCoin(icon: Icons.card_giftcard_rounded, gem: AppColors.of(context).actionRewards, size: 24),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    claimable == 1 ? tr('1 reward ready to claim', '1 ganjaran sedia dituntut') : tr('$claimable rewards ready to claim', '$claimable ganjaran sedia dituntut'),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13),
                  ),
                ),
              ],
            ),
          ],
          if (goal != null) ...[
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Text(
                    tr('Next: ${goal.name}', 'Seterusnya: ${goal.name}'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5),
                  ),
                ),
                const SizedBox(width: 8),
                Text(tr('$available / ${goal.pointsCost} pts', '$available / ${goal.pointsCost} mata'), style: TextStyle(color: white70, fontWeight: FontWeight.w700, fontSize: 12)),
              ],
            ),
            const SizedBox(height: 6),
            GameProgressBar(
              value: available / goal.pointsCost,
              onDark: true,
              chunky: true,
              color: AppColors.treasureGold,
              semanticsLabel: tr('Points toward ${goal.name}', 'Mata ke arah ${goal.name}'),
            ),
          ],
        ],
      ),
    );
  }
}

/// The Badges tab's hero (Level 1): the player's title, and the points
/// still to go to the next one with a gold bar.
class _TitleHero extends StatelessWidget {
  const _TitleHero({required this.current, required this.next, required this.totalPoints, required this.played});

  final String current;
  final CampusTitle? next;
  final int totalPoints;
  final Set<Object> played;

  @override
  Widget build(BuildContext context) {
    final next = this.next;
    final white70 = Colors.white.withValues(alpha: 0.82);
    return GameCard.hero(
      played: played,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('YOUR TITLE', 'GELARAN ANDA'),
            style: TextStyle(color: AppColors.treasureGold, fontWeight: FontWeight.w900, fontSize: 11, letterSpacing: 0.6),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const GameCoin(icon: Icons.workspace_premium_rounded, gem: AppColors.treasureGold, gold: true, size: 40),
              const SizedBox(width: 10),
              Expanded(
                child: Text(current, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 24, height: 1.15)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (next != null) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Text(
                    tr('Next: ${next.name}', 'Seterusnya: ${next.name}'),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5),
                  ),
                ),
                const SizedBox(width: 8),
                Text(tr('$totalPoints / ${next.pointsThreshold} pts', '$totalPoints / ${next.pointsThreshold} mata'), style: TextStyle(color: white70, fontWeight: FontWeight.w700, fontSize: 12)),
              ],
            ),
            const SizedBox(height: 6),
            GameProgressBar(
              value: totalPoints / next.pointsThreshold,
              onDark: true,
              chunky: true,
              color: AppColors.treasureGold,
              semanticsLabel: tr('Points toward ${next.name}', 'Mata ke arah ${next.name}'),
            ),
          ] else
            Text(tr('The highest title. Well explored!', 'Gelaran tertinggi. Tahniah, penjelajah!'), style: TextStyle(color: white70, fontWeight: FontWeight.w700, fontSize: 13)),
        ],
      ),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.colors, required this.eyebrow, required this.title, required this.caption, required this.progress, this.accent});
  final AppColors colors;

  /// The glow under the card: the badge's rarity colour.
  final Color? accent;
  final String eyebrow;
  final String title;
  final String caption;
  final double progress;

  @override
  Widget build(BuildContext context) {
    return GameCard(
      accent: accent,
      edge: accent ?? AppColors.brandGreen,
      padding: const EdgeInsets.all(14),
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
            ],
          ),
          const SizedBox(height: 4),
          Text(caption, style: TextStyle(color: colors.textSecondary, fontSize: 12)),
          const SizedBox(height: 8),
          GameProgressBar(value: progress, chunky: true),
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
    this.shine = false,
  });

  final AppColors colors;
  final CampusReward reward;
  final int currentPoints;
  final bool isClaimed;
  final VoidCallback onClaim;
  final bool lockedForGuest;
  final VoidCallback? onSaveProgress;

  /// The first claimable reward's Claim button shines (GameShine).
  final bool shine;

  @override
  Widget build(BuildContext context) {
    final style = rewardIconStyle(reward.icon);
    final isAffordable = currentPoints >= reward.pointsCost;
    final progress = reward.pointsCost == 0 ? 1.0 : (currentPoints / reward.pointsCost).clamp(0, 1).toDouble();
    final pointsNeeded = (reward.pointsCost - currentPoints).clamp(0, reward.pointsCost);

    // Claimable rewards glow in their own colour; the rest sit quietly.
    final ready = isAffordable && !isClaimed && !lockedForGuest;
    return GameCard(
      accent: ready ? style.background : null,
      // Ready rewards stand on an edge in their own colour; the rest on the
      // theme colour's.
      edge: ready ? style.background : AppColors.brandGreen,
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
                            decoration: BoxDecoration(color: AppColors.studentFill, borderRadius: BorderRadius.circular(999)),
                            child: Text(tr('Student', 'Pelajar'), style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 9.5)),
                          ),
                        ],
                      ],
                    ),
                    Text(reward.typeLabel, style: TextStyle(color: colors.textSecondary, fontSize: 12)),
                    const SizedBox(height: 6),
                    // The cost, under the name so the name keeps the width.
                    GameCoinPill(
                      icon: Icons.star_rounded,
                      label: tr('${formatCount(reward.pointsCost)} pts', '${formatCount(reward.pointsCost)} mata'),
                      gem: colors.pointsGem,
                      ink: colors.pointsText,
                      wash: colors.pointsBackground,
                      coinSize: 20,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(reward.description, style: TextStyle(fontSize: 13, height: 1.4, color: colors.textPrimary)),
          const SizedBox(height: 14),
          if (isClaimed)
            _StatusBar(icon: Icons.check_rounded, label: tr('Claimed', 'Dituntut'), gem: colors.successGem, ink: colors.successText, wash: colors.successBackground)
          else if (lockedForGuest)
            GameButton.secondary(
              label: tr('Save your progress to unlock', 'Simpan kemajuan anda untuk membukanya'),
              icon: Icons.lock_outline,
              onPressed: onSaveProgress,
            )
          else if (isAffordable)
            shine
                ? GameShine(borderRadius: BorderRadius.circular(16), child: GameButton(label: tr('Claim Reward', 'Tuntut Ganjaran'), onPressed: onClaim))
                : GameButton(label: tr('Claim Reward', 'Tuntut Ganjaran'), onPressed: onClaim)
          else ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(tr('Progress', 'Kemajuan'), style: TextStyle(color: colors.textSecondary, fontSize: 12, fontWeight: FontWeight.w700)),
                Text('${(progress * 100).round()}%', style: TextStyle(color: colors.textSecondary, fontSize: 12, fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 6),
            GameProgressBar(value: progress, chunky: true),
            const SizedBox(height: 10),
            _StatusBar(
              icon: Icons.lock_rounded,
              label: tr('Need ${formatCount(pointsNeeded)} more points', 'Perlu ${formatCount(pointsNeeded)} mata lagi'),
              gem: colors.rankGem,
              ink: colors.textPrimary,
              wash: colors.progressTrack,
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
                child: AppIcon(Icons.lock, size: 12, color: colors.iconMuted),
              ),
            ),
          ],
        );
      }
    } else {
      child = AppIcon(locked ? Icons.lock : style.icon, color: locked ? colors.iconMuted : Colors.white, size: size * 0.42);
    }
    // Raised like the coins: lit from the top, on a darker edge.
    final base = bytes != null ? colors.cardBackgroundSubtle : (locked ? colors.progressTrack : style.background);
    final lit = bytes == null && !locked;
    return Container(
      margin: const EdgeInsets.only(bottom: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: Color.lerp(base, Colors.black, lit ? 0.4 : (colors.isDark ? 0.35 : 0.12))!, offset: const Offset(0, 3))],
      ),
      child: Container(
        width: size,
        height: size,
        clipBehavior: Clip.antiAlias,
        padding: bytes != null && isFrame ? const EdgeInsets.all(3) : EdgeInsets.zero,
        decoration: BoxDecoration(
          color: base,
          gradient: lit
              ? LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(base, Colors.white, 0.22)!, base])
              : null,
          borderRadius: BorderRadius.circular(14),
        ),
        child: child,
      ),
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

    Widget action;
    if (r == null) {
      action = Text(tr('No longer offered', 'Tidak lagi ditawarkan'), style: TextStyle(color: colors.textSecondary, fontSize: 12));
    } else if (type == 'certificate') {
      action = _TileButton(label: tr('View', 'Lihat'), icon: Icons.visibility_outlined, onTap: onOpenCertificate);
    } else if (type == 'profile_frame') {
      action = _TileButton(
        label: isEquipped ? tr('Unequip', 'Tanggalkan') : tr('Equip', 'Pakai'),
        icon: isEquipped ? Icons.remove_circle_outline : Icons.check_circle_outline,
        onTap: onToggleFrame,
        outlined: isEquipped,
      );
    } else if (type == 'challenge_access') {
      action = _TileButton(label: tr('Play', 'Main'), icon: Icons.lock_open, onTap: onOpen);
    } else if (type == 'memory_album') {
      action = _TileButton(label: tr('Open', 'Buka'), icon: Icons.photo_album_outlined, onTap: onOpen);
    } else {
      action = _TileButton(
        label: isEquipped ? tr('Remove', 'Buang') : tr('Apply', 'Guna'),
        icon: isEquipped ? Icons.format_color_reset_outlined : Icons.palette_outlined,
        onTap: onToggleFrame,
        outlined: isEquipped,
      );
    }

    // What's in use glows in the theme colour ("In use" / "Wearing now").
    return GameCard(
      accent: isEquipped ? AppColors.brandGreen : null,
      edge: AppColors.brandGreen,
      padding: const EdgeInsets.all(12),
      radius: 18,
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
                  r?.name ?? claim.rewardName ?? tr('Reward', 'Ganjaran'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: colors.textPrimary),
                ),
                const SizedBox(height: 2),
                Text(
                  isEquipped
                      ? (type == 'app_theme' ? tr('In use', 'Sedang digunakan') : tr('Wearing now', 'Sedang dipakai'))
                      : tr('Claimed ${AppDates.dayMonthYear(date)}', 'Dituntut ${AppDates.dayMonthYear(date)}'),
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
    return GameButton.compact(label: label, icon: icon, onPressed: onTap, subdued: outlined);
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
    final glow = rarityColor(badge.rarity);
    return GamePressable(
      onTap: onTap,
      semanticLabel: hidden
          ? tr('Secret badge, not earned yet', 'Lencana rahsia, belum diperoleh')
          : '${badge.name}, ${isEarned ? rarityLabel(badge.rarity) : tr('not earned yet', 'belum diperoleh')}',
      builder: (context, pressed) => Column(
        children: [
          const SizedBox(height: 4),
          // Earned badges glow softly in their rarity colour.
          DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: isEarned ? [colors.glowOf(glow, pressed: pressed)] : null,
            ),
            child: BadgeArtwork(badge: badge, earned: isEarned, size: 60),
          ),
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
              isEarned ? rarityLabel(badge.rarity) : (hidden ? tr('Secret badge', 'Lencana rahsia') : badge.description),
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
    // Something new: a gold-glowing card with one shine (sparkles belong to
    // the hero).
    return GameShine(
      borderRadius: BorderRadius.circular(22),
      reducedOutline: true,
      child: GameCard(
        accent: AppColors.treasureGoldDeep,
        edge: AppColors.treasureGoldDeep,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                AppIcon(Icons.celebration_rounded, size: 16, color: colors.warningText),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(tr('NEW BADGES!', 'LENCANA BAHARU!'), style: TextStyle(color: colors.warningText, fontWeight: FontWeight.w900, fontSize: 11.5, letterSpacing: 0.6)),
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
      ),
    );
  }
}

/// A reward card's state under it ("Claimed", "Need 50 more points"): a
/// full-width raised bar, lit from the top on an edge in its ink, with a
/// small coin. Still: the card's button is the action.
class _StatusBar extends StatelessWidget {
  const _StatusBar({required this.icon, required this.label, required this.gem, required this.ink, required this.wash});

  final IconData icon;
  final String label;
  final Color gem;
  final Color ink;
  final Color wash;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 3),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Color.lerp(wash, ink, 0.25)!, width: 1.2),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.lerp(wash, Colors.white, colors.isDark ? 0.05 : 0.6)!, wash],
        ),
        boxShadow: [BoxShadow(color: Color.lerp(wash, ink, 0.35)!, offset: const Offset(0, 3))],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          GameCoin(icon: icon, gem: gem, size: 24),
          const SizedBox(width: 8),
          Flexible(
            child: Text(label, textAlign: TextAlign.center, style: TextStyle(color: ink, fontWeight: FontWeight.w900, fontSize: 13)),
          ),
        ],
      ),
    );
  }
}
