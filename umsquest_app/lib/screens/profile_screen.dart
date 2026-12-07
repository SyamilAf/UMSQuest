import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/campus_badge.dart';
import '../models/campus_title.dart';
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
import '../widgets/count_up_text.dart';
import '../widgets/event_bits.dart' show formatCount;
import '../widgets/game_nav_tile.dart';
import '../widgets/game_progress_bar.dart';
import '../widgets/player_identity.dart';
import '../widgets/profile_banner.dart';
import 'badge_history_screen.dart';
import '../map/open_campus_map.dart';
import 'edit_profile_screen.dart';
import 'leaderboard_screen.dart';
import 'quest_history_screen.dart';
import 'quests_screen.dart';
import 'settings_screen.dart';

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
    _load();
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

      if (!mounted) return;
      setState(() {
        _stats = results[0] as UserStats;
        _myBadges = allBadges.where((b) => earned.contains(b.id)).toList();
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
      final index = entries.indexWhere((e) => e.userId == userId);
      if (mounted) setState(() => _rank = index < 0 ? null : index + 1);
    } catch (_) {}
  }

  void _handleNavTap(String label) {
    switch (label) {
      case 'Home':
        Navigator.of(context).popUntil((route) => route.isFirst);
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
      default:
        // Profile: already here.
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final auth = context.watch<AuthService>();
    final profile = auth.userProfile;
    final isStudent = profile?.userType == UserType.student;
    final displayName = (profile?.displayName.isNotEmpty ?? false) ? profile!.displayName : 'Explorer';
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
                    title: 'My Profile',
                    // The player's own banner, when they've added one.
                    background: profile?.bannerVersion == null || auth.currentUser == null
                        ? null
                        : ProfileBanner(userId: auth.currentUser!.uid, version: profile!.bannerVersion),
                    trailing: GameHeaderButton(
                      icon: Icons.settings,
                      tooltip: 'Settings',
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
                              label: 'Edit Profile',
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
                        GameCard(
                          padding: const EdgeInsets.fromLTRB(12, 14, 12, 16),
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
                          title: 'Quest History',
                          subtitle: '${_stats.questsCompletedCount} ${_stats.questsCompletedCount == 1 ? 'quest' : 'quests'} completed',
                          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const QuestHistoryScreen())),
                        ),
                        const SizedBox(height: 12),
                        // The whole tile opens the badge history.
                        GameNavTile(
                          icon: Icons.military_tech_rounded,
                          tone: AppColors.brandGold,
                          title: 'My Badges',
                          subtitle: '${_stats.badgesEarnedCount} ${_stats.badgesEarnedCount == 1 ? 'badge' : 'badges'} earned',
                          semanticLabel: 'My Badges, ${_stats.badgesEarnedCount} badges earned. View all.',
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('View All', style: TextStyle(color: colors.accentText, fontWeight: FontWeight.w900, fontSize: 12.5)),
                              Icon(Icons.chevron_right_rounded, size: 20, color: colors.accentText),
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
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: colors.warningBackground, borderRadius: BorderRadius.circular(14)),
                child: Icon(Icons.cloud_upload_outlined, color: colors.warningText, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Save your progress', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: colors.textPrimary)),
                    const SizedBox(height: 2),
                    Text(
                      'You\'re playing as a guest. Link Google or an email to keep everything.',
                      style: TextStyle(color: colors.textSecondary, fontSize: 12, height: 1.35),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GameButton(label: 'Save my progress', icon: Icons.cloud_upload_outlined, onPressed: () => showGuestSaveSheet(context)),
        ],
      ),
    );
  }
}

/// The player's numbers (Level 2 card): points, quests, badges and streak,
/// each with its icon on a circle in its own colour, counting up once, split
/// by hairlines; then the level on a gold medallion with the XP still to go
/// and the bar.
class _ProfileStats extends StatelessWidget {
  const _ProfileStats({required this.stats, required this.xpPercent});

  final UserStats stats;
  final int xpPercent;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    Widget divider() => Container(width: 1, margin: const EdgeInsets.symmetric(vertical: 6), color: colors.divider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _ProfileStat(icon: Icons.star_rounded, value: stats.totalPoints, label: 'Points', ink: colors.pointsText, wash: colors.pointsBackground)),
              divider(),
              Expanded(child: _ProfileStat(icon: Icons.flag_rounded, value: stats.questsCompletedCount, label: 'Quests', ink: colors.accentText, wash: colors.successBackground)),
              divider(),
              Expanded(
                child: _ProfileStat(
                  icon: Icons.military_tech_rounded,
                  value: stats.badgesEarnedCount,
                  label: 'Badges',
                  ink: colors.achievementText,
                  wash: colors.achievementBackground,
                ),
              ),
              divider(),
              Expanded(
                child: _ProfileStat(
                  icon: Icons.local_fire_department_rounded,
                  value: stats.currentStreak,
                  label: 'Streak',
                  ink: colors.warningText,
                  wash: colors.warningBackground,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(height: 1, color: colors.divider),
        const SizedBox(height: 12),
        Row(
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.treasureGoldLight, AppColors.treasureGoldDeep],
                ),
                boxShadow: [BoxShadow(color: AppColors.treasureGoldDeep.withValues(alpha: 0.35), offset: const Offset(0, 2), blurRadius: 6)],
              ),
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: FittedBox(
                  child: Text(
                    '${stats.level}',
                    style: const TextStyle(color: AppColors.treasureInk, fontWeight: FontWeight.w900, fontSize: 14, height: 1),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text('Level ${stats.level}', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: colors.textPrimary)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '${formatCount(stats.xpIntoCurrentLevel)} / ${formatCount(stats.xpTargetForCurrentLevel)} XP to Level ${stats.level + 1}',
                textAlign: TextAlign.end,
                style: TextStyle(color: colors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        GameProgressBar(value: xpPercent / 100, semanticsLabel: 'XP to the next level'),
      ],
    );
  }
}

class _ProfileStat extends StatelessWidget {
  const _ProfileStat({required this.icon, required this.value, required this.label, required this.ink, required this.wash});

  final IconData icon;
  final int value;
  final String label;
  final Color ink;
  final Color wash;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Semantics(
      label: '$label: ${formatCount(value)}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(shape: BoxShape.circle, color: wash),
              child: Icon(icon, size: 19, color: ink),
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: CountUpText(
                value,
                format: formatCount,
                style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w900, fontSize: 18, height: 1.15),
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, maxLines: 1, style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w700, fontSize: 11.5)),
            ),
          ],
        ),
      ),
    );
  }
}
