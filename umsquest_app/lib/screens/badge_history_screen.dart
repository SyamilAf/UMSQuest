import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/campus_badge.dart';
import '../models/user_badge.dart';
import '../services/auth_service.dart';
import '../services/badges_service.dart';
import '../theme/app_colors.dart';
import '../widgets/badge_artwork.dart';
import 'quest_history_screen.dart' show formatHistoryTimestamp;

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
      setState(() => _error = 'Could not load your badges: $error');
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
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [AppColors.headerGradientStart, AppColors.headerGradientEnd]),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 12, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), shape: BoxShape.circle),
                        child: const Icon(Icons.arrow_back, color: Colors.white, size: 20),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(left: 12, top: 4),
                      child: Text('My Badges', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 12, top: 4),
                      child: Text(
                        '${_entries.length} badges earned',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 13),
                      ),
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
                    : _entries.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                'No badges earned yet -- keep questing!',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w600),
                              ),
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: _entries.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 12),
                              itemBuilder: (context, index) => _BadgeHistoryRow(colors: colors, entry: _entries[index]),
                            ),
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

class _BadgeHistoryRow extends StatelessWidget {
  const _BadgeHistoryRow({required this.colors, required this.entry});
  final AppColors colors;
  final _EarnedBadge entry;

  @override
  Widget build(BuildContext context) {
    final badge = entry.badge!;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: colors.cardBackground, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          BadgeArtwork(badge: badge, earned: true, size: 52),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(badge.name, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: colors.textPrimary)),
                const SizedBox(height: 3),
                Text(badge.description, style: TextStyle(color: colors.textSecondary, fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(Icons.access_time, size: 12, color: colors.iconMuted),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text('Earned ${formatHistoryTimestamp(entry.userBadge.earnedAt)}', style: TextStyle(color: colors.successText, fontWeight: FontWeight.w700, fontSize: 12)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
