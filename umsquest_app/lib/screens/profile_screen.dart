import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/campus_badge.dart';
import '../models/user_badge.dart';
import '../models/user_profile.dart';
import '../models/user_stats.dart';
import '../services/auth_service.dart';
import '../widgets/guest_save_sheet.dart';
import '../services/badges_service.dart';
import '../services/quest_progress_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/app_layout.dart';
import '../widgets/badge_artwork.dart';
import '../widgets/framed_avatar.dart';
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
    } catch (_) {
      // Non-fatal -- the profile just shows zeros until this resolves;
      // the dashboard/rewards screens are the real sources of truth.
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showComingSoon() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('This is coming in a later stage.')),
    );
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
                  Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [AppColors.headerGradientStart, AppColors.headerGradientEnd]),
                    ),
                    child: SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 12, 24),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('My Profile', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                                IconButton(
                                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
                                  icon: Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(10)),
                                    child: const Icon(Icons.settings, color: Colors.white, size: 20),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Stack(
                              clipBehavior: Clip.none,
                              children: [
                                FramedAvatar(
                                  frameId: profile?.equippedFrameId,
                                  photoBase64: profile?.photoBase64,
                                  initial: avatarInitial,
                                  backgroundColor: isStudent ? AppColors.brandGreen : const Color(0xFF245BE8),
                                  radius: 44,
                                ),
                                Positioned(
                                  bottom: -2,
                                  right: -2,
                                  child: Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: const BoxDecoration(color: Color(0xFFF2A93B), shape: BoxShape.circle),
                                    child: const Icon(Icons.workspace_premium, color: Colors.white, size: 16),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(displayName, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(isStudent ? Icons.school : Icons.public, size: 13, color: Colors.white.withValues(alpha: 0.75)),
                                const SizedBox(width: 5),
                                Text(
                                  isStudent ? 'UMS Student' : 'Campus Visitor',
                                  style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 12.5, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                            if (profile?.bio != null && profile!.bio!.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                child: Text(
                                  profile.bio!,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12.5, height: 1.4),
                                ),
                              ),
                            ],
                            const SizedBox(height: 14),
                            OutlinedButton(
                              onPressed: () async {
                                await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EditProfileScreen()));
                                _load();
                              },
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(color: Colors.white54),
                                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                              ),
                              child: const Text('Edit Profile', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.all(AppLayout.pagePadding(context)),
                    child: Column(
                      children: [
                        if (context.watch<AuthService>().isGuest) ...[
                          _ProfileNavRow(
                            colors: colors,
                            icon: Icons.cloud_upload_outlined,
                            iconBackground: colors.warningBackground,
                            iconColor: colors.warningText,
                            title: 'Save your progress',
                            subtitle: 'You\'re playing as a guest. Link Google or an email to keep everything.',
                            onTap: () => showGuestSaveSheet(context),
                          ),
                          const SizedBox(height: 14),
                        ],
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(color: colors.cardBackground, borderRadius: BorderRadius.circular(18)),
                          child: _isLoading
                              ? const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 16),
                                  child: Center(child: CircularProgressIndicator()),
                                )
                              : Column(
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(child: _StatTile(colors: colors, icon: Icons.star, value: '${_stats.totalPoints}', label: 'Points')),
                                        Expanded(child: _StatTile(colors: colors, icon: Icons.bolt, value: '${_stats.questsCompletedCount}', label: 'Quests')),
                                        Expanded(child: _StatTile(colors: colors, icon: Icons.military_tech, value: '${_stats.badgesEarnedCount}', label: 'Badges')),
                                        Expanded(child: _StatTile(colors: colors, icon: Icons.local_fire_department, value: '${_stats.currentStreak}', label: 'Streak')),
                                      ],
                                    ),
                                    const SizedBox(height: 14),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Flexible(child: Text('Lvl ${_stats.level} Explorer', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: colors.textPrimary))),
                                        const SizedBox(width: 8),
                                        Text('${_stats.xpIntoCurrentLevel}/${_stats.xpTargetForCurrentLevel} XP', style: TextStyle(color: colors.textSecondary, fontSize: 12)),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(999),
                                      child: LinearProgressIndicator(
                                        value: xpPercent / 100,
                                        minHeight: 8,
                                        backgroundColor: colors.progressTrack,
                                        valueColor: const AlwaysStoppedAnimation(Color(0xFF22C55E)),
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                        const SizedBox(height: 14),
                        _ProfileNavRow(
                          colors: colors,
                          icon: Icons.track_changes,
                          iconBackground: colors.successBackground,
                          iconColor: AppColors.brandGreen,
                          title: 'Quest History',
                          subtitle: '${_stats.questsCompletedCount} quests completed',
                          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const QuestHistoryScreen())),
                        ),
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(color: colors.cardBackground, borderRadius: BorderRadius.circular(18)),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(color: colors.warningBackground, borderRadius: BorderRadius.circular(12)),
                                    child: const Icon(Icons.military_tech, color: AppColors.brandGold, size: 20),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text('My Badges', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: colors.textPrimary)),
                                        Text('${_stats.badgesEarnedCount} badges earned', style: TextStyle(color: colors.textSecondary, fontSize: 12)),
                                      ],
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () => Navigator.of(context).push(
                                      MaterialPageRoute(builder: (_) => const BadgeHistoryScreen()),
                                    ),
                                    style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 0)),
                                    child: Text('View All →', style: TextStyle(color: AppColors.brandGreen, fontWeight: FontWeight.w800, fontSize: 12.5)),
                                  ),
                                ],
                              ),
                              if (_myBadges.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                // Up to six badges, as many as fit on one line
                                // (five on 320 px phones).
                                LayoutBuilder(
                                  builder: (context, constraints) => Row(
                                    children: _myBadges.take(((constraints.maxWidth + 8) / 50).floor().clamp(1, 6)).map((badge) {
                                      return Padding(
                                        padding: const EdgeInsets.only(right: 8),
                                        child: BadgeArtwork(badge: badge, earned: true, size: 42),
                                      );
                                    }).toList(),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (isStudent) ...[
                          const SizedBox(height: 14),
                          _ProfileNavRow(
                            colors: colors,
                            icon: Icons.school,
                            iconBackground: colors.cardBackgroundSubtle,
                            iconColor: const Color(0xFF6D28D9),
                            title: 'Student Hub',
                            subtitle: 'Exclusive features for UMS students',
                            onTap: _showComingSoon,
                          ),
                        ],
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

class _StatTile extends StatelessWidget {
  const _StatTile({required this.colors, required this.icon, required this.value, required this.label});
  final AppColors colors;
  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, size: 18, color: AppColors.brandGold),
        const SizedBox(height: 4),
        // Big totals shrink a little instead of wrapping in a quarter-width tile.
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(value, maxLines: 1, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: colors.textPrimary)),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(label, maxLines: 1, style: TextStyle(color: colors.textSecondary, fontSize: 11, fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}

class _ProfileNavRow extends StatelessWidget {
  const _ProfileNavRow({
    required this.colors,
    required this.icon,
    required this.iconBackground,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final AppColors colors;
  final IconData icon;
  final Color iconBackground;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: colors.cardBackground, borderRadius: BorderRadius.circular(18)),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: iconBackground, borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: colors.textPrimary)),
                  Text(subtitle, style: TextStyle(color: colors.textSecondary, fontSize: 12)),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: colors.iconMuted),
          ],
        ),
      ),
    );
  }
}
