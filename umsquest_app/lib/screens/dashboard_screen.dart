import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/campus_quest.dart';
import '../models/user_profile.dart';
import '../models/user_stats.dart';
import '../services/auth_service.dart';
import '../services/leaderboard_service.dart';
import '../services/locations_service.dart';
import '../services/notifications_service.dart';
import '../services/quest_progress_service.dart';
import '../services/quests_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/app_layout.dart';
import '../widgets/auth_widgets.dart' show CooldownBuilder;
import '../widgets/campus_theme.dart';
import '../widgets/quest_card.dart';
import '../widgets/framed_avatar.dart';
import '../widgets/guest_save_sheet.dart';
import '../map/open_campus_map.dart';
import 'leaderboard_screen.dart';
import 'notifications_screen.dart';
import 'profile_screen.dart';
import 'quest_detail_screen.dart';
import 'quests_screen.dart';
import 'rewards_screen.dart';

// ---------------------------------------------------------------------------
// Everything on the dashboard is real: points, quests, badges, XP and level
// come from this user's QuestProgress (see UserStats + computeUserStats),
// the rank chip from the all-time leaderboard, and Featured Locations from
// the admin-managed locations and quests in Firestore. Nothing is shown
// that the app can't back with data, and every button goes somewhere.
// ---------------------------------------------------------------------------

const _studentFeatureThreshold = 1000;

/// How many places Featured Locations shows at most.
const _maxFeaturedPlaces = 5;

/// A real campus location with quests this player can play there.
class _FeaturedPlace {
  final String locationId;
  final String name;
  final int questCount;
  final String theme;
  const _FeaturedPlace(this.locationId, this.name, this.questCount, this.theme);
}

class _QuickAction {
  final String label;
  final IconData icon;
  const _QuickAction(this.label, this.icon);
}

// Every action opens a real screen. A "Student" action comes back once the
// student features it would open exist.
const _quickActions = [
  _QuickAction('Explore', Icons.explore),
  _QuickAction('Quests', Icons.bolt),
  _QuickAction('Rewards', Icons.emoji_events_outlined),
  _QuickAction('Ranks', Icons.leaderboard),
];

String _toDisplayFirstName(String? fullName) {
  final parts = (fullName ?? '').trim().split(RegExp(r'\s+'));
  final first = parts.isNotEmpty ? parts.first : '';
  if (first.isEmpty) return 'Explorer';
  return first[0].toUpperCase() + first.substring(1).toLowerCase();
}

class _Greeting {
  final String text;
  final IconData icon;
  const _Greeting(this.text, this.icon);
}

_Greeting _getTimeGreeting() {
  final hour = DateTime.now().hour;
  if (hour < 12) return const _Greeting('Good Morning', Icons.wb_sunny_outlined);
  if (hour < 18) return const _Greeting('Good Afternoon', Icons.wb_sunny_outlined);
  return const _Greeting('Good Evening', Icons.nightlight_outlined);
}

const kBrandGreen = Color(0xFF127C58);
const kDashBackground = Color(0xFFF1FAF5);

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final QuestsService _questsService = QuestsService();
  final QuestProgressService _progressService = QuestProgressService();
  final LeaderboardService _leaderboardService = LeaderboardService();
  final NotificationsService _notificationsService = NotificationsService();
  final LocationsService _locationsService = LocationsService();
  int _unreadNotifications = 0;
  List<CampusQuest> _todaysQuests = [];
  List<_FeaturedPlace> _featuredPlaces = [];
  bool _isLoadingQuests = true;

  /// This player's place on the all-time leaderboard; null for guests,
  /// before it loads, or when they have no entry yet.
  int? _myRank;
  UserStats _userStats = const UserStats();
  bool _hasLoadedStatsOnce = false;

  @override
  void initState() {
    super.initState();
    _loadTodaysQuests();
    _loadUserStats();
    _loadUnreadCount();
  }

  Future<void> _loadUnreadCount() async {
    final auth = context.read<AuthService>();
    final userId = auth.currentUser?.uid;
    if (userId == null) return;
    final isStudent = auth.userProfile?.userType == UserType.student;
    try {
      final count = await _notificationsService.unreadCount(userId, isStudent: isStudent);
      if (mounted) setState(() => _unreadNotifications = count);
    } catch (_) {
      // Non-fatal -- bell just shows no badge until this resolves.
    }
  }

  Future<void> _openNotifications() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationsScreen()));
    _loadUnreadCount();
  }

  Future<void> _loadUserStats() async {
    final auth = context.read<AuthService>();
    final userId = auth.currentUser?.uid;
    if (userId == null) return;

    try {
      final stats = await _progressService.computeUserStats(userId);
      final previousStats = _userStats;
      // Only fire "just happened" notifications from the SECOND load
      // onward -- on the very first load, previousStats is just the
      // default placeholder, not a real earlier reading, so comparing
      // against it would falsely announce a level-up/unlock for progress
      // that actually happened before this feature even existed.
      final isFirstLoad = !_hasLoadedStatsOnce;

      if (mounted) {
        setState(() {
          _userStats = stats;
          _hasLoadedStatsOnce = true;
        });
        // Guests: suggest saving after their first completed quest (once).
        if (auth.isGuest) unawaited(maybePromptGuestSave(context, questsCompleted: stats.questsCompletedCount));
      }

      if (!isFirstLoad) {
        final isStudent = auth.userProfile?.userType == UserType.student;
        var firedNotification = false;

        if (isStudent &&
            previousStats.totalPoints < _studentFeatureThreshold &&
            stats.totalPoints >= _studentFeatureThreshold) {
          try {
            await _notificationsService.notifyStudentFeaturesUnlocked(userId: userId);
            firedNotification = true;
          } catch (_) {
            // Not critical.
          }
        }

        if (stats.level > previousStats.level) {
          try {
            await _notificationsService.notifyMilestoneReached(userId: userId, level: stats.level);
            firedNotification = true;
          } catch (_) {
            // Not critical.
          }
        }

        if (firedNotification) _loadUnreadCount();
      }

      // This is the leaderboard's actual "auto-update" mechanism -- every
      // time this user's own stats are freshly computed, their public
      // leaderboard entry is refreshed to match, as a normal side effect
      // of using the app. No admin step involved. See LeaderboardEntry's
      // doc comment for the full reasoning.
      // Guests never get a leaderboard entry (Firestore rules block it too);
      // it is created here as soon as they save their account.
      final displayName = auth.userProfile?.displayName;
      if (displayName != null && displayName.isNotEmpty && !auth.isGuest) {
        await _leaderboardService.syncMyEntry(
          userId: userId,
          displayName: displayName,
          stats: stats,
          photoBase64: auth.userProfile?.photoBase64,
          bio: auth.userProfile?.bio,
          profileVisibility: auth.userProfile?.profileVisibility ?? 'public',
          userType: auth.userProfile?.userType.value ?? 'external',
          frameId: auth.userProfile?.equippedFrameId,
        );
      }

      // The rank chip: read after the sync above, so it counts this
      // player's latest points. Same ranking as the Ranks tab's All Time.
      if (!auth.isGuest) await _loadMyRank(userId);
    } catch (_) {
      // Non-fatal: dashboard just keeps showing zeros until this resolves.
    }
  }

  Future<void> _loadMyRank(String userId) async {
    try {
      final entries = await _leaderboardService.fetchLeaderboard(LeaderboardPeriod.allTime);
      final index = entries.indexWhere((e) => e.userId == userId);
      if (mounted) setState(() => _myRank = index < 0 ? null : index + 1);
    } catch (_) {
      // Non-fatal: the chip just stays hidden.
    }
  }

  /// Real places with the most quests this player can still do there, from the
  /// same quest list as Today's Quests. Places are the admin-managed
  /// locations; a quest counts for the place it is linked to.
  Future<List<_FeaturedPlace>> _featuredPlacesFor(List<CampusQuest> playable) async {
    final byLocation = <String, List<CampusQuest>>{};
    for (final quest in playable) {
      final id = quest.locationId;
      if (id == null || id.isEmpty) continue;
      (byLocation[id] ??= []).add(quest);
    }
    if (byLocation.isEmpty) return [];

    final locations = await _locationsService.fetchAllLocations();
    final places = [
      for (final location in locations)
        if (byLocation[location.id] case final quests?)
          _FeaturedPlace(location.id, location.name, quests.length, quests.first.theme),
    ];
    places.sort((a, b) {
      final byCount = b.questCount.compareTo(a.questCount);
      return byCount != 0 ? byCount : a.name.compareTo(b.name);
    });
    return places.take(_maxFeaturedPlaces).toList();
  }

  Future<void> _loadTodaysQuests() async {
    try {
      final quests = await _questsService.fetchAllQuests();
      if (!mounted) return;

      final userId = context.read<AuthService>().currentUser?.uid;
      // Reward-only quests the player hasn't unlocked stay in the Quests
      // tab; Today's Quests only lists ones they can play.
      final resolvedQuests = (await _progressService.questsForPlayer(userId, quests))
          .where((q) => !(q.requiresRewardId != null && q.state == 'locked'))
          .toList();

      if (!mounted) return;
      final isStudent = context.read<AuthService>().userProfile?.userType == UserType.student;
      // External users never see student-only quests here -- same rule as
      // the Quests tab itself, enforced independently since this fetches
      // its own quest list rather than sharing QuestsScreen's.
      final visible = resolvedQuests.where((q) => !q.isStudentOnly || isStudent).toList();
      setState(() {
        // "Today's Quests" shows the daily ones, same as the Quests tab's
        // default view -- capped at 3 so the dashboard stays a summary,
        // not a full duplicate of the Quests tab.
        _todaysQuests = visible.where((q) => q.frequency == 'daily').take(3).toList();
      });

      // Featured Locations loads after, so it never holds up the quests.
      // A place counts the quests the player can still do there: not
      // locked and not already completed.
      try {
        final open = visible.where((q) => q.state != 'locked' && q.state != 'completed').toList();
        final featured = await _featuredPlacesFor(open);
        if (mounted) setState(() => _featuredPlaces = featured);
      } catch (_) {
        // Non-fatal: Featured Locations keeps what it had (or stays hidden).
      }
    } catch (_) {
      // Non-fatal for the dashboard -- the Quests tab is the real source
      // of truth and will show its own error if Firestore is unreachable.
    } finally {
      if (mounted) setState(() => _isLoadingQuests = false);
    }
  }

  Future<void> _handleNavTap(String label) async {
    switch (label) {
      case 'Map':
        await openCampusMap(context);
        _loadTodaysQuests();
        _loadUserStats();
        break;
      case 'Quests':
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const QuestsScreen()));
        _loadTodaysQuests();
        _loadUserStats();
        break;
      case 'Ranks':
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LeaderboardScreen()));
        break;
      case 'Profile':
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProfileScreen()));
        _loadUserStats();
        break;
      default:
        // Home: already here.
        break;
    }
  }

  /// A dashboard quest opens that quest, like a card in the Quests tab.
  Future<void> _openQuest(CampusQuest quest) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => QuestDetailScreen(quest: quest)));
    _loadTodaysQuests();
    _loadUserStats();
  }

  /// A Featured Locations tile opens the map on that place, with its card.
  Future<void> _openPlace(String locationId) async {
    await openCampusMap(context, focusLocationId: locationId);
    _loadTodaysQuests();
    _loadUserStats();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final auth = context.watch<AuthService>();
    final profile = auth.userProfile;
    final isStudent = profile?.userType == UserType.student;

    final stats = _userStats;
    final greeting = _getTimeGreeting();

    // The mockup shows the student header personalized with the student's
    // own name, but shows the external header with a generic "Campus
    // Visitor" role label rather than the visitor's personal name.
    final firstName = isStudent
        ? _toDisplayFirstName(profile?.displayName)
        : auth.isGuest
            ? 'Guest Explorer'
            : 'Campus Visitor';
    final avatarInitial = isStudent ? firstName[0].toUpperCase() : (auth.isGuest ? 'G' : 'V');

    final xpPercent = (stats.xpIntoCurrentLevel / stats.xpTargetForCurrentLevel * 100).clamp(0, 100).round();
    final studentFeaturesUnlocked = stats.totalPoints >= _studentFeatureThreshold;
    final studentFeaturesPercent = (stats.totalPoints / _studentFeatureThreshold * 100).clamp(0, 100).round();

    return Scaffold(
      backgroundColor: colors.scaffoldBackground,
      // expand: always the full screen width, whatever the content's width.
      body: Stack(
        fit: StackFit.expand,
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 90),
            child: Column(
              children: [
                SafeArea(
                  bottom: false,
                  child: _DashboardHeader(
                    colors: colors,
                    isStudent: isStudent,
                    greeting: greeting,
                    firstName: firstName,
                    avatarInitial: avatarInitial,
                    photoBase64: profile?.photoBase64,
                    frameId: profile?.equippedFrameId,
                    streak: stats.currentStreak,
                    notifications: _unreadNotifications,
                    onNotificationsTap: _openNotifications,
                  ),
                ),
                _LevelCard(
                  isStudent: isStudent,
                  stats: stats,
                  xpPercent: xpPercent,
                  rank: _myRank,
                  onRankTap: () => _handleNavTap('Ranks'),
                ),
                Transform.translate(
                  offset: const Offset(0, -20),
                  child: Container(
                    padding: EdgeInsets.fromLTRB(AppLayout.pagePadding(context), 22, AppLayout.pagePadding(context), 8),
                    decoration: BoxDecoration(
                      color: colors.scaffoldBackground,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (auth.needsVisitorEmailVerification && !auth.verifyBannerDismissed) ...[
                          _VerifyEmailBanner(colors: colors, email: auth.currentUser?.email ?? ''),
                          const SizedBox(height: 16),
                        ],
                        _QuickActions(
                          colors: colors,
                          actions: _quickActions,
                          onTap: (label) async {
                            switch (label) {
                              case 'Explore':
                                await _handleNavTap('Map');
                              case 'Quests':
                                await _handleNavTap('Quests');
                              case 'Rewards':
                                await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RewardsScreen()));
                                _loadUserStats();
                              case 'Ranks':
                                await _handleNavTap('Ranks');
                            }
                          },
                        ),
                        if (isStudent) ...[
                          const SizedBox(height: 20),
                          _StudentFeaturesCard(
                            colors: colors,
                            unlocked: studentFeaturesUnlocked,
                            points: stats.totalPoints,
                            percent: studentFeaturesPercent,
                          ),
                        ],
                        const SizedBox(height: 16),
                        _DailyChallengeCard(completedToday: stats.questsCompletedToday),
                        const SizedBox(height: 24),
                        if (_featuredPlaces.isNotEmpty) ...[
                          _FeaturedLocationsSection(
                            colors: colors,
                            places: _featuredPlaces,
                            onOpenMap: () => _handleNavTap('Map'),
                            onOpenPlace: _openPlace,
                          ),
                          const SizedBox(height: 24),
                        ],
                        _TodaysQuestsSection(
                          colors: colors,
                          quests: _todaysQuests,
                          isLoading: _isLoadingQuests,
                          onOpenQuest: _openQuest,
                          onSeeAll: () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const QuestsScreen()),
                            );
                            _loadTodaysQuests();
                            _loadUserStats();
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: AppBottomNav(activeLabel: 'Home', onTap: _handleNavTap),
          ),
        ],
      ),
    );
  }
}

/// Small reminder for Campus Visitors who haven't verified their email
/// yet. They can play without it; closing it hides it until the next time
/// the app opens.
class _VerifyEmailBanner extends StatefulWidget {
  const _VerifyEmailBanner({required this.colors, required this.email});

  final AppColors colors;
  final String email;

  @override
  State<_VerifyEmailBanner> createState() => _VerifyEmailBannerState();
}

class _VerifyEmailBannerState extends State<_VerifyEmailBanner> {
  bool _isResending = false;
  bool _isChecking = false;

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _resend() async {
    setState(() => _isResending = true);
    try {
      await context.read<AuthService>().resendExternalVerificationEmail();
      _showSnack('Verification email sent to ${widget.email}. Check your Spam or Junk folder too.');
    } catch (err) {
      _showSnack(err.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  Future<void> _checkVerified() async {
    setState(() => _isChecking = true);
    try {
      final verified = await context.read<AuthService>().refreshExternalVerificationStatus();
      if (!mounted) return;
      if (verified) {
        _showSnack('Email verified. Thank you!');
      } else if (context.read<AuthService>().currentUser != null) {
        _showSnack('Not verified yet. Open the link in the email first, then tap this again.');
      }
    } catch (err) {
      if (mounted) _showSnack(err.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isChecking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final auth = context.watch<AuthService>();
    final actionStyle = TextButton.styleFrom(
      foregroundColor: colors.warningText,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      minimumSize: const Size(0, 32),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 4, 6),
      decoration: BoxDecoration(
        color: colors.warningBackground,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(Icons.mark_email_unread_outlined, color: colors.warningText, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Verify your email', style: TextStyle(fontWeight: FontWeight.w800, color: colors.textPrimary)),
                const SizedBox(height: 2),
                Text(
                  "We sent a link to ${widget.email}. Can't find it? Check your Spam or Junk folder.",
                  style: TextStyle(color: colors.textSecondary, fontSize: 12.5, height: 1.35),
                ),
                Wrap(
                  children: [
                    CooldownBuilder(
                      since: auth.verificationEmailSentAt,
                      duration: AuthService.verificationEmailCooldown,
                      builder: (context, secondsLeft) => TextButton(
                        style: actionStyle,
                        onPressed: (secondsLeft > 0 || _isResending) ? null : _resend,
                        child: Text(_isResending
                            ? 'Sending...'
                            : secondsLeft > 0
                                ? 'Resend in ${secondsLeft}s'
                                : 'Resend'),
                      ),
                    ),
                    TextButton(
                      style: actionStyle,
                      onPressed: _isChecking ? null : _checkVerified,
                      child: Text(_isChecking ? 'Checking...' : "I've verified"),
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Dismiss',
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.close, size: 18, color: colors.textSecondary),
            onPressed: () => context.read<AuthService>().dismissVerifyBanner(),
          ),
        ],
      ),
    );
  }
}

class _DashboardHeader extends StatelessWidget {
  const _DashboardHeader({
    required this.colors,
    required this.isStudent,
    required this.greeting,
    required this.firstName,
    required this.avatarInitial,
    required this.photoBase64,
    this.frameId,
    required this.streak,
    required this.notifications,
    required this.onNotificationsTap,
  });

  final AppColors colors;
  final bool isStudent;
  final _Greeting greeting;
  final String firstName;
  final String avatarInitial;
  final String? photoBase64;
  final String? frameId;
  final int streak;
  final int notifications;
  final VoidCallback onNotificationsTap;

  @override
  Widget build(BuildContext context) {
    final side = AppLayout.pagePadding(context, regular: 20);
    return Padding(
      padding: EdgeInsets.fromLTRB(side, 20, side, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(isStudent ? greeting.icon : Icons.explore, size: 16, color: const Color(0xFF14A06E)),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        isStudent ? greeting.text : 'Welcome Back',
                        style: const TextStyle(color: Color(0xFF14A06E), fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(firstName, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: colors.textPrimary)),
              ],
            ),
          ),
          Row(
            children: [
              if (streak > 0) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                  decoration: BoxDecoration(color: colors.warningBackground, borderRadius: BorderRadius.circular(999)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.local_fire_department, size: 15, color: Color(0xFFF5941D)),
                      const SizedBox(width: 4),
                      Text('$streak', style: TextStyle(color: colors.warningText, fontWeight: FontWeight.w800, fontSize: 13)),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
              ],
              GestureDetector(
                onTap: onNotificationsTap,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(color: colors.cardBackground, shape: BoxShape.circle, boxShadow: [
                        BoxShadow(color: colors.shadow, blurRadius: 10, offset: const Offset(0, 4)),
                      ]),
                      child: Icon(Icons.notifications_outlined, size: 19, color: colors.textPrimary),
                    ),
                    if (notifications > 0)
                      Positioned(
                        top: -3,
                        right: -3,
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE0483E),
                            shape: BoxShape.circle,
                            border: Border.all(color: colors.scaffoldBackground, width: 2),
                          ),
                          child: Text(
                            '$notifications',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              FramedAvatar(
                frameId: frameId,
                photoBase64: photoBase64,
                initial: avatarInitial,
                backgroundColor: isStudent ? kBrandGreen : const Color(0xFF245BE8),
                radius: 19,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LevelCard extends StatelessWidget {
  const _LevelCard({
    required this.isStudent,
    required this.stats,
    required this.xpPercent,
    required this.rank,
    required this.onRankTap,
  });

  final bool isStudent;
  final UserStats stats;
  final int xpPercent;

  /// All-time leaderboard place; the chip is hidden while this is null
  /// (guests, still loading, or no entry yet).
  final int? rank;
  final VoidCallback onRankTap;

  @override
  Widget build(BuildContext context) {
    // This card is intentionally the SAME in both light and dark mode --
    // it's already a dark green gradient brand element, not part of the
    // surrounding page chrome, so it doesn't need a theme-dependent
    // variant (same reasoning as the header banner across the app).
    final side = AppLayout.pagePadding(context);
    return Container(
      margin: EdgeInsets.fromLTRB(side, 16, side, 0),
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 30),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.headerGradientStart, AppColors.headerGradientEnd],
        ),
        borderRadius: BorderRadius.circular(26),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: isStudent ? const Color(0xFFF2A93B) : const Color(0xFF3B82F6),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.workspace_premium, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 10),
              // Takes the room left by the chip; wraps instead of overflowing.
              Expanded(
                child: Text('Level ${stats.level} Explorer', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
              ),
              if (rank != null) ...[
                const SizedBox(width: 8),
                _RankChip(rank: rank!, onTap: onRankTap),
              ],
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text('Lvl ${stats.level} Explorer', style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontWeight: FontWeight.w600, fontSize: 13)),
              ),
              const SizedBox(width: 8),
              Text('${stats.xpIntoCurrentLevel}/${stats.xpTargetForCurrentLevel} XP', style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontWeight: FontWeight.w600, fontSize: 13)),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: xpPercent / 100,
              minHeight: 9,
              backgroundColor: Colors.white.withValues(alpha: 0.16),
              valueColor: const AlwaysStoppedAnimation(Color(0xFF22C55E)),
            ),
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(child: _LevelStat(icon: Icons.star, value: '${stats.totalPoints}', label: 'Points')),
              Expanded(child: _LevelStat(icon: Icons.bolt, value: '${stats.questsCompletedCount}', label: 'Quests')),
              Expanded(child: _LevelStat(icon: Icons.military_tech, value: '${stats.badgesEarnedCount}', label: 'Badges')),
            ],
          ),
        ],
      ),
    );
  }
}

/// "Rank #N" on the level card; opens the Ranks tab. The visible pill is
/// small, but the tap area is at least 48 px tall.
class _RankChip extends StatelessWidget {
  const _RankChip({required this.rank, required this.onTap});

  final int rank;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const color = Color(0xFFBAF5D6);
    return Semantics(
      button: true,
      label: 'Rank $rank on the leaderboard. Open Ranks.',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Center(
            widthFactor: 1,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.leaderboard, size: 13, color: color),
                  const SizedBox(width: 5),
                  Text('Rank #$rank', style: const TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12)),
                  const SizedBox(width: 2),
                  const Icon(Icons.chevron_right, size: 15, color: color),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LevelStat extends StatelessWidget {
  const _LevelStat({required this.icon, required this.value, required this.label});
  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, size: 17, color: const Color(0xFFF2C94C)),
        const SizedBox(height: 4),
        Text(value, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
        Text(label, style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 11, fontWeight: FontWeight.w700)),
      ],
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.colors, required this.actions, required this.onTap});
  final AppColors colors;
  final List<_QuickAction> actions;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      // Flexible: the same spacing as before when they fit; on a narrow
      // phone with large text each gets an equal share and its label shrinks.
      children: actions.map((action) {
        return Flexible(
          child: InkWell(
            onTap: () => onTap(action.label),
            borderRadius: BorderRadius.circular(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(color: colors.cardBackgroundSubtle, borderRadius: BorderRadius.circular(18)),
                  child: Icon(action.icon, color: AppColors.brandGreen, size: 22),
                ),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(action.label, maxLines: 1, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: colors.textPrimary)),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _StudentFeaturesCard extends StatelessWidget {
  const _StudentFeaturesCard({required this.colors, required this.unlocked, required this.points, required this.percent});
  final AppColors colors;
  final bool unlocked;
  final int points;
  final int percent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.successBackground,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: colors.cardBackground, borderRadius: BorderRadius.circular(16)),
                child: const Icon(Icons.school, color: Color(0xFF6D5CE8), size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text('Student Features', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: colors.textPrimary)),
                        ),
                        if (unlocked) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                            decoration: BoxDecoration(color: colors.successBackground, borderRadius: BorderRadius.circular(999)),
                            child: Text('Unlocked', style: TextStyle(color: colors.successText, fontWeight: FontWeight.w800, fontSize: 11)),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('Unlock student features at 1,000 points.', style: TextStyle(color: colors.textSecondary, fontSize: 13)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: percent / 100,
                    minHeight: 8,
                    backgroundColor: colors.progressTrack,
                    valueColor: const AlwaysStoppedAnimation(Color(0xFF6D5CE8)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text('$points pts', style: const TextStyle(color: Color(0xFF6D5CE8), fontWeight: FontWeight.w800, fontSize: 13)),
            ],
          ),
        ],
      ),
    );
  }
}

class _DailyChallengeCard extends StatelessWidget {
  const _DailyChallengeCard({required this.completedToday});

  final int completedToday;
  static const int _dailyGoal = 3;

  @override
  Widget build(BuildContext context) {
    // Same principle as _LevelCard -- this is a themed accent card
    // (orange gradient), not page chrome, so it stays consistent between
    // light and dark mode rather than needing its own variant.
    final now = DateTime.now();
    final resetsIn = DateTime(now.year, now.month, now.day + 1).difference(now);
    final resetsLabel = 'Resets ${resetsIn.inHours}h ${resetsIn.inMinutes.remainder(60)}m';
    final progress = (completedToday / _dailyGoal).clamp(0, 1).toDouble();
    final goalReached = completedToday >= _dailyGoal;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFFF7A640), Color(0xFFEE6A3A)]),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.local_fire_department, color: Colors.white, size: 17),
              const SizedBox(width: 7),
              const Expanded(
                child: Text('Daily Challenge', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.22), borderRadius: BorderRadius.circular(999)),
                child: Text(resetsLabel, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            goalReached
                ? 'Nice work -- you completed $_dailyGoal quests today!'
                : 'Complete $_dailyGoal quests today to finish this daily goal.',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.92), fontSize: 13.5, height: 1.4),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 8,
                    backgroundColor: Colors.white.withValues(alpha: 0.28),
                    valueColor: const AlwaysStoppedAnimation(Colors.white),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text('$completedToday/$_dailyGoal', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
            ],
          ),
        ],
      ),
    );
  }
}

class _FeaturedLocationsSection extends StatelessWidget {
  const _FeaturedLocationsSection({
    required this.colors,
    required this.places,
    required this.onOpenMap,
    required this.onOpenPlace,
  });
  final AppColors colors;
  final List<_FeaturedPlace> places;
  final VoidCallback onOpenMap;
  final ValueChanged<String> onOpenPlace;

  @override
  Widget build(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text('Featured Locations', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: colors.textPrimary)),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: onOpenMap,
              style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 0)),
              child: const Text('Open Map →', style: TextStyle(color: Color(0xFF14A06E), fontWeight: FontWeight.w800, fontSize: 13)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          // 92 at normal text size; taller with larger text, so a two-line
          // name still fits.
          height: math.max(92.0, 20 + 24 + textScaler.scale(13) * 1.2 * 2 + textScaler.scale(11) * 1.3 + 4),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: places.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final place = places[index];
              final style = campusThemeStyle(place.theme);
              final questsLabel = place.questCount == 1 ? '1 quest' : '${place.questCount} quests';
              return Semantics(
                button: true,
                label: '${place.name}, $questsLabel. Open on the map.',
                excludeSemantics: true,
                child: Material(
                  borderRadius: BorderRadius.circular(18),
                  clipBehavior: Clip.antiAlias,
                  child: Ink(
                    width: 128,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: style.gradient,
                      ),
                    ),
                    child: InkWell(
                      onTap: () => onOpenPlace(place.locationId),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Align(alignment: Alignment.topRight, child: Icon(style.icon, color: Colors.white.withValues(alpha: 0.85), size: 24)),
                            const Spacer(),
                            Text(
                              place.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13),
                            ),
                            Text(questsLabel, style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 11)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _TodaysQuestsSection extends StatelessWidget {
  const _TodaysQuestsSection({
    required this.colors,
    required this.quests,
    required this.isLoading,
    required this.onOpenQuest,
    required this.onSeeAll,
  });

  final AppColors colors;
  final List<CampusQuest> quests;
  final bool isLoading;
  final ValueChanged<CampusQuest> onOpenQuest;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text('Today\'s Quests', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: colors.textPrimary)),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: onSeeAll,
              style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 0)),
              child: const Text('See All →', style: TextStyle(color: Color(0xFF14A06E), fontWeight: FontWeight.w800, fontSize: 13)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (isLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (quests.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text('No quests yet -- check back soon!', style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w600)),
          )
        else
          ...quests.map((quest) => Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: QuestCard(quest: quest, onTap: () => onOpenQuest(quest)),
              )),
      ],
    );
  }
}
