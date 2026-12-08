import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/campus_badge.dart';
import '../models/campus_title.dart';
import '../models/leaderboard_entry.dart';
import '../models/user_badge.dart';
import '../models/user_profile.dart';
import '../models/user_stats.dart';
import '../services/auth_service.dart';
import '../widgets/guest_save_sheet.dart';
import '../services/badges_service.dart';
import '../services/leaderboard_service.dart';
import '../services/quest_progress_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/app_layout.dart';
import '../widgets/badge_artwork.dart';
import '../widgets/game_card.dart';
import '../widgets/game_button.dart';
import '../widgets/game_header.dart';
import '../widgets/event_bits.dart' show formatCount;
import '../widgets/game_nav_tile.dart';
import '../widgets/game_progress_bar.dart';
import '../widgets/game_stat_tile.dart';
import '../widgets/parchment_card.dart';
import '../widgets/player_identity.dart';
import '../widgets/profile_banner.dart';
import 'badge_history_screen.dart';
import 'edit_profile_screen.dart';
import 'quest_history_screen.dart';
import 'quests_screen.dart';
import 'rewards_screen.dart';
import 'settings_screen.dart';
import 'app_tabs.dart';
import '../widgets/app_icon.dart';
import '../models/localized_text.dart';

/// The Profile screen, reached from the bottom nav's "Profile" tab --
/// shows real, live stats (points/quests/badges/streak all genuinely
/// computed, same sources as the dashboard). "Student Hub" only appears
/// for student accounts, per the brief -- external visitors don't have
/// student-only features to access.
///
/// Signing out only ever happens from SettingsScreen's dedicated button --
/// this tab itself just navigates here like any other, matching how every
/// other bottom-nav tab behaves.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final QuestProgressService _progressService = QuestProgressService();
  final BadgesService _badgesService = BadgesService();

  // What Profile showed last for each player this session, so opening the
  // tab again shows it at once while it reads the current numbers.
  static final Map<String, List<CampusBadge>> _lastBadges = {};

  bool _isLoading = true;
  UserStats _stats = const UserStats();
  List<CampusBadge> _myBadges = [];
  List<CampusTitle> _titles = const [];

  /// All-time leaderboard place; null for guests, while loading, or with
  /// no entry yet.
  int? _rank;

  @override
  void initState() {
    super.initState();
    final userId = context.read<AuthService>().currentUser?.uid;
    if (userId != null) {
      final stats = QuestProgressService.lastUserStats(userId);
      if (stats != null) {
        _stats = stats;
        _isLoading = false;
      }
      _myBadges = _lastBadges[userId] ?? [];
      _rank = _rankIn(LeaderboardService.lastLeaderboard(LeaderboardPeriod.allTime), userId);
    }
    _load();
  }

  static int? _rankIn(List<LeaderboardEntry>? entries, String userId) {
    final index = entries?.indexWhere((e) => e.userId == userId) ?? -1;
    return index < 0 ? null : index + 1;
  }

  Future<void> _load() async {
    final userId = context.read<AuthService>().currentUser?.uid;
    if (userId == null) {
      setState(() => _isLoading = false);
      return;
    }

    try {
      final results = await Future.wait([
        _progressService.computeUserStats(userId),
        _badgesService.fetchAllBadges(),
        _badgesService.getUserBadges(userId),
      ]);

      final allBadges = results[1] as List<CampusBadge>;
      final earned = (results[2] as List<UserBadge>).map((b) => b.badgeId).toSet();

      final myBadges = allBadges.where((b) => earned.contains(b.id)).toList();
      _lastBadges[userId] = myBadges;
      if (!mounted) return;
      setState(() {
        _stats = results[0] as UserStats;
        _myBadges = myBadges;
      });
      _loadIdentityExtras(userId);
    } catch (_) {
      // Non-fatal -- the profile just shows zeros until this resolves;
      // the dashboard/rewards screens are the real sources of truth.
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// The earned title and leaderboard place for the header. Either can
  /// fail without harm: the header then says "Explorer" and shows no rank.
  Future<void> _loadIdentityExtras(String userId) async {
    try {
      final titles = await _badgesService.fetchTitlesCached();
      if (mounted) setState(() => _titles = titles);
    } catch (_) {}
    if (!mounted || context.read<AuthService>().isGuest) return;
    try {
      final entries = await LeaderboardService().fetchLeaderboard(LeaderboardPeriod.allTime);
      if (mounted) setState(() => _rank = _rankIn(entries, userId));
    } catch (_) {}
  }

  void _handleNavTap(String label) => openTab(context, label, current: 'Profile');

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final auth = context.watch<AuthService>();
    final profile = auth.userProfile;
    final isStudent = profile?.userType == UserType.student;
    final displayName = (profile?.displayName.isNotEmpty ?? false) ? profile!.displayName : tr('Explorer', 'Penjelajah');
    final avatarInitial = displayName[0].toUpperCase();

    final xpPercent = (_stats.xpIntoCurrentLevel / _stats.xpTargetForCurrentLevel * 100).clamp(0, 100).round();

    return Scaffold(
      backgroundColor: colors.scaffoldBackground,
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  GameHeader(
                    title: tr('My Profile', 'Profil Saya'),
                    // The player's own banner, when they've added one.
                    background: profile?.bannerVersion == null || auth.currentUser == null
                        ? null
                        : ProfileBanner(userId: auth.currentUser!.uid, version: profile!.bannerVersion),
                    trailing: GameHeaderButton(
                      icon: Icons.settings,
                      tooltip: tr('Settings', 'Tetapan'),
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
                    ),
                    bottom: SizedBox(
                      width: double.infinity,
                      child: Column(
                          children: [
                            PlayerIdentity.centered(
                              isStudent: isStudent,
                              level: _stats.level,
                              title: CampusTitle.nameFor(_titles, _stats.totalPoints),
                              name: displayName,
                              initial: avatarInitial,
                              photoBase64: profile?.photoBase64,
                              frameId: profile?.equippedFrameId,
                              rank: _rank,
                              onRankTap: () => _handleNavTap('Ranks'),
                              bio: profile?.bio,
                            ),
                            const SizedBox(height: 14),
                            GameButton.onHeader(
                              label: tr('Edit Profile', 'Sunting Profil'),
                              icon: Icons.edit_rounded,
                              onPressed: () async {
                                await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EditProfileScreen()));
                                _load();
                              },
                            ),
                          ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.all(AppLayout.pagePadding(context)),
                    child: Column(
                      children: [
                        if (context.watch<AuthService>().isGuest) ...[
                          _SaveProgressCard(colors: colors),
                          const SizedBox(height: 14),
                        ],
                        ParchmentCard(
                          padding: const EdgeInsets.fromLTRB(10, 14, 10, 14),
                          child: _isLoading
                              ? const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 16),
                                  child: Center(child: CircularProgressIndicator()),
                                )
                              : _ProfileStats(stats: _stats, xpPercent: xpPercent),
                        ),
                        const SizedBox(height: 14),
                        GameNavTile(
                          icon: Icons.track_changes_rounded,
                          tone: AppColors.brandGreen,
                          title: tr('Quest History', 'Sejarah Misi'),
                          subtitle: tr('${_stats.questsCompletedCount} ${_stats.questsCompletedCount == 1 ? 'quest' : 'quests'} completed', '${_stats.questsCompletedCount} misi diselesaikan'),
                          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const QuestHistoryScreen())),
                        ),
                        const SizedBox(height: 12),
                        // The whole tile opens the badge history.
                        GameNavTile(
                          icon: Icons.military_tech_rounded,
                          tone: AppColors.brandGold,
                          gold: true,
                          title: tr('My Badges', 'Lencana Saya'),
                          subtitle: tr('${_stats.badgesEarnedCount} ${_stats.badgesEarnedCount == 1 ? 'badge' : 'badges'} earned', '${_stats.badgesEarnedCount} lencana diperoleh'),
                          semanticLabel: tr('My Badges, ${_stats.badgesEarnedCount} badges earned. View all.', 'Lencana Saya, ${_stats.badgesEarnedCount} lencana diperoleh. Lihat semua.'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(tr('View All', 'Lihat Semua'), style: TextStyle(color: colors.accentText, fontWeight: FontWeight.w900, fontSize: 12.5)),
                              AppIcon(Icons.chevron_right_rounded, size: 20, color: colors.accentText),
                            ],
                          ),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const BadgeHistoryScreen()),
                          ),
                          below: _myBadges.isEmpty
                              ? null
                              // Up to six badges, as many as fit on one line
                              // (five on 320 px phones).
                              : LayoutBuilder(
                                  builder: (context, constraints) => Row(
                                    children: _myBadges.take(((constraints.maxWidth + 8) / 50).floor().clamp(1, 6)).map((badge) {
                                      return Padding(
                                        padding: const EdgeInsets.only(right: 8),
                                        child: BadgeArtwork(badge: badge, earned: true, size: 42),
                                      );
                                    }).toList(),
                                  ),
                                ),
                        ),
                        // A "Student Hub" row comes back here once the
                        // student features it opens exist.
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          AppBottomNav(activeLabel: 'Profile', onTap: _handleNavTap),
        ],
      ),
    );
  }
}

/// The guest's key call to action (Level 2): a game card glowing in streak
/// amber with a clear primary button.
class _SaveProgressCard extends StatelessWidget {
  const _SaveProgressCard({required this.colors});
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    return GameCard(
      accent: colors.warningText,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GameCoin(icon: Icons.cloud_upload_rounded, gem: colors.streakGem, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr('Save your progress', 'Simpan kemajuan anda'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: colors.textPrimary)),
                    const SizedBox(height: 2),
                    Text(
                      tr('You\'re playing as a guest. Link Google or an email to keep everything.', 'Anda bermain sebagai tetamu. Pautkan Google atau e-mel supaya semuanya tersimpan.'),
                      style: TextStyle(color: colors.textSecondary, fontSize: 12, height: 1.35),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GameButton(label: tr('Save my progress', 'Simpan kemajuan saya'), icon: Icons.cloud_upload_outlined, onPressed: () => showGuestSaveSheet(context)),
        ],
      ),
    );
  }
}

/// The player's numbers (Level 2 card, a parchment card with leaf
/// sprigs): four raised stat tiles, each a coin in its own colour with the
/// number counting up once, that sink when pressed and open where that
/// number grows (Rewards, Quest History, My Badges, Quests); then the level
/// on a gold medallion with the XP still to go and the chunky bar.
class _ProfileStats extends StatelessWidget {
  const _ProfileStats({required this.stats, required this.xpPercent});

  final UserStats stats;
  final int xpPercent;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    void open(Widget screen) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    // Quests follow the App Theme: a wash and ink made from its colour.
    final questWash = colors.isDark
        ? Color.lerp(AppColors.brandGreen, colors.panelWarm, 0.82)!
        : Color.lerp(AppColors.brandGreen, Colors.white, 0.88)!;
    const gap = SizedBox(width: 6);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The four tiles share the tallest one's height.
        IntrinsicHeight(
          child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: GameStatTile(
                icon: Icons.star_rounded,
                value: stats.totalPoints,
                label: tr('Points', 'Mata'),
                gem: colors.pointsGem,
                ink: colors.pointsText,
                wash: colors.pointsBackground,
                semanticLabel: tr('Points ${formatCount(stats.totalPoints)}. Open Rewards', 'Mata ${formatCount(stats.totalPoints)}. Buka Ganjaran'),
                onTap: () => open(const RewardsScreen(navTab: 'Profile')),
              ),
            ),
            gap,
            Expanded(
              child: GameStatTile(
                icon: Icons.flag_rounded,
                value: stats.questsCompletedCount,
                label: tr('Quests', 'Misi'),
                gem: AppColors.readableOn(AppColors.brandGreen, Colors.white, minContrast: 3),
                ink: AppColors.readableOn(AppColors.brandGreen, questWash),
                wash: questWash,
                semanticLabel: tr('Quests ${formatCount(stats.questsCompletedCount)}. Open Quest History', 'Misi ${formatCount(stats.questsCompletedCount)}. Buka Sejarah Misi'),
                onTap: () => open(const QuestHistoryScreen()),
              ),
            ),
            gap,
            Expanded(
              child: GameStatTile(
                icon: Icons.military_tech_rounded,
                value: stats.badgesEarnedCount,
                label: tr('Badges', 'Lencana'),
                gem: AppColors.treasureGold,
                gold: true,
                ink: colors.achievementText,
                wash: colors.achievementBackground,
                semanticLabel: tr('Badges ${formatCount(stats.badgesEarnedCount)}. Open My Badges', 'Lencana ${formatCount(stats.badgesEarnedCount)}. Buka Lencana Saya'),
                onTap: () => open(const BadgeHistoryScreen()),
              ),
            ),
            gap,
            Expanded(
              child: GameStatTile(
                icon: Icons.local_fire_department_rounded,
                value: stats.currentStreak,
                label: tr('Streak', 'Rentetan'),
                gem: colors.streakGem,
                ink: colors.warningText,
                wash: colors.warningBackground,
                semanticLabel: tr('Streak ${formatCount(stats.currentStreak)}. Play a quest', 'Rentetan ${formatCount(stats.currentStreak)}. Main misi'),
                onTap: () => open(const QuestsScreen()),
              ),
            ),
          ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            _LevelMedallion(level: stats.level),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('Level ${stats.level}', 'Tahap ${stats.level}'),
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, height: 1.15, color: colors.textPrimary),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    tr('${formatCount(stats.xpIntoCurrentLevel)} / ${formatCount(stats.xpTargetForCurrentLevel)} XP to Level ${stats.level + 1}', '${formatCount(stats.xpIntoCurrentLevel)} / ${formatCount(stats.xpTargetForCurrentLevel)} XP ke Tahap ${stats.level + 1}'),
                    style: TextStyle(color: colors.textPrimary, fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  GameProgressBar(value: xpPercent / 100, chunky: true, semanticsLabel: tr('XP to the next level', 'XP ke tahap seterusnya')),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The level on a raised gold medallion: a brass ring around a gold face,
/// standing on its deep-gold edge.
class _LevelMedallion extends StatelessWidget {
  const _LevelMedallion({required this.level});

  final int level;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: 46,
        height: 46,
        margin: const EdgeInsets.only(bottom: 3),
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.treasureGoldLight, AppColors.treasureGoldDeep],
          ),
          boxShadow: [
            BoxShadow(color: Color.lerp(AppColors.treasureGoldDeep, Colors.black, 0.3)!, offset: const Offset(0, 3)),
            BoxShadow(color: AppColors.treasureGoldDeep.withValues(alpha: 0.3), offset: const Offset(0, 6), blurRadius: 10),
          ],
        ),
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: 0.7), width: 1.5),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [AppColors.treasureGold, AppColors.treasureGoldLight],
            ),
          ),
          child: FittedBox(
            child: Text(
              '$level',
              style: const TextStyle(color: AppColors.treasureInk, fontWeight: FontWeight.w900, fontSize: 18, height: 1),
            ),
          ),
        ),
      ),
    );
  }
}
