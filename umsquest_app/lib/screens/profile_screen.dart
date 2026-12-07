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
import '../theme/game_motion.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/app_layout.dart';
import '../widgets/badge_artwork.dart';
import '../widgets/game_card.dart';
import '../widgets/game_button.dart';
import '../widgets/game_header.dart';
import '../widgets/count_up_text.dart';
import '../widgets/event_bits.dart' show formatCount;
import '../widgets/game_nav_tile.dart';
import '../widgets/game_pressable.dart';
import '../widgets/game_progress_bar.dart';
import '../widgets/parchment_card.dart';
import '../widgets/player_identity.dart';
import '../widgets/profile_banner.dart';
import 'badge_history_screen.dart';
import '../map/open_campus_map.dart';
import 'edit_profile_screen.dart';
import 'leaderboard_screen.dart';
import 'quest_history_screen.dart';
import 'quests_screen.dart';
import 'rewards_screen.dart';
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
              child: _StatTile(
                icon: Icons.star_rounded,
                value: stats.totalPoints,
                label: 'Points',
                gem: colors.pointsGem,
                ink: colors.pointsText,
                wash: colors.pointsBackground,
                opens: 'Open Rewards',
                onTap: () => open(const RewardsScreen(navTab: 'Profile')),
              ),
            ),
            gap,
            Expanded(
              child: _StatTile(
                icon: Icons.flag_rounded,
                value: stats.questsCompletedCount,
                label: 'Quests',
                gem: AppColors.readableOn(AppColors.brandGreen, Colors.white, minContrast: 3),
                ink: AppColors.readableOn(AppColors.brandGreen, questWash),
                wash: questWash,
                opens: 'Open Quest History',
                onTap: () => open(const QuestHistoryScreen()),
              ),
            ),
            gap,
            Expanded(
              child: _StatTile(
                icon: Icons.military_tech_rounded,
                value: stats.badgesEarnedCount,
                label: 'Badges',
                gem: AppColors.treasureGold,
                gold: true,
                ink: colors.achievementText,
                wash: colors.achievementBackground,
                opens: 'Open My Badges',
                onTap: () => open(const BadgeHistoryScreen()),
              ),
            ),
            gap,
            Expanded(
              child: _StatTile(
                icon: Icons.local_fire_department_rounded,
                value: stats.currentStreak,
                label: 'Streak',
                gem: colors.streakGem,
                ink: colors.warningText,
                wash: colors.warningBackground,
                opens: 'Play a quest',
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
                    'Level ${stats.level}',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, height: 1.15, color: colors.textPrimary),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    '${formatCount(stats.xpIntoCurrentLevel)} / ${formatCount(stats.xpTargetForCurrentLevel)} XP to Level ${stats.level + 1}',
                    style: TextStyle(color: colors.textPrimary, fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  GameProgressBar(value: xpPercent / 100, chunky: true, semanticsLabel: 'XP to the next level'),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// One raised stat tile: a wash of its colour lit from the top, a rim and an
/// edge in its ink that drop when pressed, a coin, the number and the label.
class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.value,
    required this.label,
    required this.gem,
    required this.ink,
    required this.wash,
    required this.opens,
    required this.onTap,
    this.gold = false,
  });

  final IconData icon;
  final int value;
  final String label;
  final Color gem;
  final Color ink;
  final Color wash;
  final String opens;
  final VoidCallback onTap;
  final bool gold;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final rim = Color.lerp(wash, ink, colors.isDark ? 0.35 : 0.3)!;
    final edge = Color.lerp(wash, ink, colors.isDark ? 0.5 : 0.45)!;
    return GamePressable(
      onTap: onTap,
      semanticLabel: '$label ${formatCount(value)}. $opens',
      builder: (context, pressed) => AnimatedContainer(
        duration: GameMotion.of(context, GameMotion.press),
        curve: GameMotion.arrive,
        // It sinks onto its edge while pressed; its height never changes.
        margin: EdgeInsets.only(top: pressed ? 3 : 0, bottom: pressed ? 0 : 3),
        padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: rim, width: 1.2),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.lerp(wash, Colors.white, colors.isDark ? 0.05 : 0.6)!, wash],
          ),
          boxShadow: [BoxShadow(color: edge, offset: Offset(0, pressed ? 1 : 4))],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _StatCoin(icon: icon, gem: gem, gold: gold),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: CountUpText(
                value,
                format: formatCount,
                style: TextStyle(color: ink, fontWeight: FontWeight.w900, fontSize: 20, height: 1.1, letterSpacing: -0.3),
              ),
            ),
            const SizedBox(height: 1),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w800, fontSize: 11.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A round 3D coin: [gem] lit from the top left, a white ring, a darker
/// edge under it and a gloss on its top; a white icon (treasure ink on gold).
class _StatCoin extends StatelessWidget {
  const _StatCoin({required this.icon, required this.gem, this.gold = false});

  final IconData icon;
  final Color gem;
  final bool gold;

  static const size = 38.0;

  @override
  Widget build(BuildContext context) {
    final edge = gold ? AppColors.treasureGoldDeep : Color.lerp(gem, Colors.black, 0.4)!;
    return Container(
      width: size,
      height: size,
      margin: const EdgeInsets.only(bottom: 3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: 0.9), width: 2),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gold
              ? const [AppColors.treasureGoldLight, AppColors.treasureGold, AppColors.treasureGoldDeep]
              : [Color.lerp(gem, Colors.white, 0.3)!, gem, Color.lerp(gem, Colors.black, 0.15)!],
        ),
        boxShadow: [BoxShadow(color: edge, offset: const Offset(0, 3))],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // The gloss on its top.
          Positioned(
            top: 3,
            child: Container(
              width: size * 0.5,
              height: size * 0.22,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          Icon(
            icon,
            size: 20,
            color: gold ? AppColors.treasureInk : Colors.white,
            shadows: gold ? null : [Shadow(color: Colors.black.withValues(alpha: 0.25), offset: const Offset(0, 1))],
          ),
        ],
      ),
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
