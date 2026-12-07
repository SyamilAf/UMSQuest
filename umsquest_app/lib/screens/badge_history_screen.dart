import 'package:flutter/material.dart';
import '../widgets/campus_artwork.dart';
import '../widgets/parchment_card.dart';
import '../widgets/game_entrance.dart';
import 'package:provider/provider.dart';

import '../models/campus_badge.dart';
import '../models/user_badge.dart';
import '../services/auth_service.dart';
import '../services/badges_service.dart';
import '../theme/app_colors.dart';
import '../widgets/badge_artwork.dart';
import '../widgets/game_header.dart';
import '../widgets/game_empty_state.dart';
import '../widgets/game_error_state.dart';
import 'quest_history_screen.dart' show formatHistoryTimestamp;
import '../utils/friendly_error.dart';
import 'quests_screen.dart';

/// A personal record of badges THIS user has actually earned and when --
/// unlike the Badges tab in Rewards (which shows the full catalog,
/// including locked ones you haven't earned yet), this is purely
/// historical: only badges you genuinely have, each with the real date
/// BadgesService recorded when its criteria was met.
class BadgeHistoryScreen extends StatefulWidget {
  const BadgeHistoryScreen({super.key});

  @override
  State<BadgeHistoryScreen> createState() => _BadgeHistoryScreenState();
}

class _BadgeHistoryScreenState extends State<BadgeHistoryScreen> {
  final BadgesService _badgesService = BadgesService();

  /// Rows that already arrived during this visit (GameEntrance).
  final Set<Object> _arrived = {};

  bool _isLoading = true;
  String? _error;
  List<_EarnedBadge> _entries = [];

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
      final results = await Future.wait([
        _badgesService.fetchAllBadges(),
        _badgesService.getUserBadges(userId),
      ]);

      final allBadges = results[0] as List<CampusBadge>;
      final badgesById = {for (final badge in allBadges) badge.id: badge};
      final userBadges = results[1] as List<UserBadge>;

      final entries = userBadges
          .map((ub) => _EarnedBadge(userBadge: ub, badge: badgesById[ub.badgeId]))
          .where((e) => e.badge != null)
          .toList()
        ..sort((a, b) => b.userBadge.earnedAt.compareTo(a.userBadge.earnedAt));

      if (!mounted) return;
      setState(() => _entries = entries);
    } catch (error) {
      setState(() => _error = 'Could not load your badges. ${friendlyError(error)}');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Scaffold(
      backgroundColor: colors.scaffoldBackground,
      body: Column(
        children: [
          GameHeader(
            title: 'My Badges',
            onBack: () => Navigator.of(context).pop(),
            subtitle: '${_entries.length} ${_entries.length == 1 ? 'badge' : 'badges'} earned',
          ),
          Expanded(
            child: Stack(
              children: [
                // The trail-map lines of the game board, faint, behind the list.
                Positioned.fill(child: CampusContours(seed: 57, color: AppColors.brandGreen.withValues(alpha: 0.06))),
                Positioned.fill(
                  child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? GameErrorState(message: _error!, onRetry: _load)
                    : _entries.isEmpty
                        ? GameEmptyState(
                            icon: Icons.military_tech_rounded,
                            tone: AppColors.brandGold,
                            title: 'No badges earned yet',
                            message: 'Complete quests to earn badges. Each one you win lands here with the day you got it.',
                            actionLabel: 'Find a quest',
                            actionIcon: Icons.explore_rounded,
                            onAction: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const QuestsScreen())),
                          )
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
                              itemCount: _entries.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 16),
                              itemBuilder: (context, index) => GameEntrance(
                                index: index,
                                id: _entries[index].userBadge.badgeId,
                                played: _arrived,
                                child: _BadgeHistoryRow(colors: colors, entry: _entries[index]),
                              ),
                            ),
                          ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EarnedBadge {
  final UserBadge userBadge;
  final CampusBadge? badge;
  const _EarnedBadge({required this.userBadge, required this.badge});
}

/// One earned badge on parchment (DESIGN.md, "Badge history"): the badge
/// on a medallion glowing in its rarity colour, its name, rarity, what it
/// was for and when it was won. Opens the badge's details.
class _BadgeHistoryRow extends StatelessWidget {
  const _BadgeHistoryRow({required this.colors, required this.entry});
  final AppColors colors;
  final _EarnedBadge entry;

  @override
  Widget build(BuildContext context) {
    final badge = entry.badge!;
    final rarity = rarityColor(badge.rarity);
    final rarityInk = AppColors.readableOn(rarity, colors.panelWarm);
    final earned = formatHistoryTimestamp(entry.userBadge.earnedAt);
    final openInk = AppColors.readableOn(AppColors.brandGreen, colors.panelWarm, minContrast: 3);
    return ParchmentCard(
      glow: rarity,
      padding: const EdgeInsets.fromLTRB(12, 14, 10, 14),
      semanticLabel: '${badge.name}, ${rarityLabel(badge.rarity)}. ${badge.description}. Earned $earned. Open details',
      onTap: () => showBadgeDetailSheet(
        context,
        badge: badge,
        earned: true,
        earnedAt: entry.userBadge.earnedAt,
        requirement: badgeRequirementText(badge, const {}),
      ),
      child: Row(
        children: [
          // The medallion: a soft disc in the rarity colour under the art.
          Container(
            width: 66,
            height: 66,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [rarity.withValues(alpha: colors.isDark ? 0.34 : 0.26), rarity.withValues(alpha: 0)],
              ),
            ),
            child: BadgeArtwork(badge: badge, earned: true, size: 54),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  badge.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, height: 1.2, letterSpacing: -0.1, color: colors.textPrimary),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: rarity.withValues(alpha: colors.isDark ? 0.2 : 0.12),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: rarity.withValues(alpha: 0.45)),
                  ),
                  child: Text(
                    rarityLabel(badge.rarity),
                    style: TextStyle(color: rarityInk, fontWeight: FontWeight.w900, fontSize: 11.5),
                  ),
                ),
                if (badge.description.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    badge.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: colors.textSecondary, fontSize: 12.5, height: 1.3),
                  ),
                ],
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.fromLTRB(6, 3, 9, 3),
                  decoration: BoxDecoration(
                    color: colors.successBackground,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: colors.successBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.schedule_rounded, size: 13, color: colors.successText),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          'Earned $earned',
                          style: TextStyle(color: colors.successText, fontWeight: FontWeight.w800, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.brandGreen.withValues(alpha: colors.isDark ? 0.22 : 0.12),
              border: Border.all(color: openInk.withValues(alpha: 0.35)),
            ),
            child: Icon(Icons.chevron_right_rounded, size: 20, color: openInk),
          ),
        ],
      ),
    );
  }
}
