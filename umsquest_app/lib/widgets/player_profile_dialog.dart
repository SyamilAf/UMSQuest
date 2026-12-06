import 'package:flutter/material.dart';

import '../models/campus_badge.dart';
import '../models/campus_title.dart';
import '../models/leaderboard_entry.dart';
import '../models/user_badge.dart';
import '../services/badges_service.dart';
import '../theme/app_colors.dart';
import '../widgets/badge_artwork.dart';
import 'stat_chip.dart';
import 'player_identity.dart';

/// Shows a Clash Royale-style player card popup for a leaderboard entry --
/// a centered overlay, not a full-screen navigation. Respects the target
/// player's own Public/Private choice (see ProfileVisibilityScreen):
/// Private shows only their username; Public shows everything (photo,
/// level, badges, bio). Enforced client-side here, not by Firestore
/// rules -- a deliberate, reasonable trade-off for a cosmetic social
/// setting rather than sensitive data.
Future<void> showPlayerProfileDialog(BuildContext context, LeaderboardEntry entry, {int? rank}) {
  return showDialog(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.6),
    builder: (_) => PlayerProfileDialog(entry: entry, rank: rank),
  );
}

class PlayerProfileDialog extends StatefulWidget {
  const PlayerProfileDialog({super.key, required this.entry, this.rank});

  final LeaderboardEntry entry;
  final int? rank;

  @override
  State<PlayerProfileDialog> createState() => _PlayerProfileDialogState();
}

class _PlayerProfileDialogState extends State<PlayerProfileDialog> {
  final BadgesService _badgesService = BadgesService();

  bool _isLoadingBadges = true;
  List<CampusBadge> _badges = [];
  List<CampusTitle> _titles = const [];

  bool get _isPublic => widget.entry.profileVisibility != 'private';

  @override
  void initState() {
    super.initState();
    if (_isPublic) {
      _loadBadges();
    } else {
      _isLoadingBadges = false;
    }
  }

  Future<void> _loadBadges() async {
    try {
      final results = await Future.wait([
        _badgesService.fetchAllBadges(),
        _badgesService.getUserBadges(widget.entry.userId),
        _badgesService.fetchTitlesCached(),
      ]);
      if (mounted) setState(() => _titles = results[2] as List<CampusTitle>);
      final allBadges = results[0] as List<CampusBadge>;
      final earnedIds = (results[1] as List<UserBadge>).map((b) => b.badgeId).toSet();

      if (!mounted) return;
      setState(() => _badges = allBadges.where((b) => earnedIds.contains(b.id)).toList());
    } catch (_) {
      // Non-fatal -- the card still shows everything else fine without
      // the badge row.
    } finally {
      if (mounted) setState(() => _isLoadingBadges = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final entry = widget.entry;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28),
      child: Container(
        decoration: BoxDecoration(
          color: colors.cardBackground,
          borderRadius: BorderRadius.circular(28),
          boxShadow: [BoxShadow(color: colors.shadow, blurRadius: 30, offset: const Offset(0, 12))],
        ),
        clipBehavior: Clip.antiAlias,
        // Scrolls when the card is taller than the screen (landscape,
        // large text, a long bio).
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Banner + avatar frame -- the "game card" part.
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [AppColors.headerGradientStart, AppColors.headerGradientEnd]),
                ),
                child: _isPublic
                    ? PlayerIdentity.centered(
                        isStudent: entry.userType == 'student',
                        level: entry.level,
                        title: CampusTitle.nameFor(_titles, entry.totalPoints),
                        name: entry.displayName,
                        initial: entry.displayName.isNotEmpty ? entry.displayName[0].toUpperCase() : '?',
                        photoBase64: entry.photoBase64,
                        frameId: entry.frameId,
                        rank: widget.rank,
                        ringColor: AppColors.rankMedal(widget.rank),
                      )
                    // Private: only their name, with a locked avatar.
                    : Column(
                        children: [
                          CircleAvatar(
                            radius: 44,
                            backgroundColor: Colors.white.withValues(alpha: 0.16),
                            child: const Icon(Icons.lock, color: Colors.white, size: 32),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            entry.displayName,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900),
                          ),
                        ],
                      ),
              ),

              // Body
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                child: _isPublic ? _buildPublicBody(colors) : _buildPrivateBody(colors),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPublicBody(AppColors colors) {
    final entry = widget.entry;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(child: StatChip(icon: Icons.star, value: '${entry.totalPoints}', label: 'Points', tone: StatTone.points, boxed: true)),
            const SizedBox(width: 10),
            Expanded(child: StatChip(icon: Icons.military_tech, value: '${_badges.length}', label: 'Badges', boxed: true)),
          ],
        ),
        if (entry.bio != null && entry.bio!.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: colors.cardBackgroundSubtle, borderRadius: BorderRadius.circular(14)),
            child: Text(entry.bio!, style: TextStyle(fontSize: 13, height: 1.4, color: colors.textPrimary)),
          ),
        ],
        const SizedBox(height: 14),
        if (_isLoadingBadges)
          const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: CircularProgressIndicator(strokeWidth: 2))
        else if (_badges.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _badges.take(8).map((badge) => BadgeArtwork(badge: badge, earned: true, size: 40)).toList(),
            ),
          )
        else
          Text('No badges earned yet.', style: TextStyle(color: colors.textSecondary, fontSize: 12.5)),
        const SizedBox(height: 18),
        _buildCloseButton(colors),
      ],
    );
  }

  Widget _buildPrivateBody(AppColors colors) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.lock_outline, size: 30, color: colors.iconMuted),
        const SizedBox(height: 10),
        Text(
          'This explorer keeps their journey private.',
          textAlign: TextAlign.center,
          style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w700, fontSize: 13.5),
        ),
        const SizedBox(height: 18),
        _buildCloseButton(colors),
      ],
    );
  }

  Widget _buildCloseButton(AppColors colors) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        onPressed: () => Navigator.of(context).pop(),
        style: OutlinedButton.styleFrom(
          side: BorderSide(color: colors.cardBorder),
          padding: const EdgeInsets.symmetric(vertical: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        child: Text('Close', style: TextStyle(color: colors.textSecondary, fontWeight: FontWeight.w800)),
      ),
    );
  }
}

