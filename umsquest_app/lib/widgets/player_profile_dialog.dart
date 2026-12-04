import 'package:flutter/material.dart';

import '../models/campus_badge.dart';
import '../models/leaderboard_entry.dart';
import '../models/user_badge.dart';
import '../services/badges_service.dart';
import '../theme/app_colors.dart';
import '../widgets/badge_artwork.dart';
import '../widgets/framed_avatar.dart';

Color _rankColor(int? rank) {
  switch (rank) {
    case 1:
      return const Color(0xFFF2A93B); // gold
    case 2:
      return const Color(0xFF9CA3AF); // silver
    case 3:
      return const Color(0xFFC2793D); // bronze
    default:
      return const Color(0xFF22C55E);
  }
}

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
      ]);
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
    final rankColor = _rankColor(widget.rank);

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
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(colors: [rankColor, rankColor.withValues(alpha: 0.5)]),
                      ),
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(shape: BoxShape.circle, color: colors.cardBackground),
                        child: _isPublic
                            ? FramedAvatar(
                                frameId: entry.frameId,
                                photoBase64: entry.photoBase64,
                                initial: entry.displayName.isNotEmpty ? entry.displayName[0].toUpperCase() : '?',
                                backgroundColor: AppColors.headerGradientStart,
                                radius: 40,
                              )
                            : CircleAvatar(
                                radius: 40,
                                backgroundColor: colors.progressTrack,
                                child: Icon(Icons.lock, color: colors.iconMuted, size: 32),
                              ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(entry.displayName, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
                    if (_isPublic) ...[
                      const SizedBox(height: 8),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999)),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.workspace_premium, size: 13, color: Color(0xFFF2A93B)),
                                const SizedBox(width: 4),
                                Text('Lvl ${entry.level}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
                              ],
                            ),
                          ),
                          if (widget.rank != null) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999)),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.emoji_events, size: 13, color: rankColor),
                                  const SizedBox(width: 4),
                                  Text('Rank #${widget.rank}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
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
            Expanded(child: _StatChip(colors: colors, icon: Icons.star, value: '${entry.totalPoints}', label: 'Points')),
            const SizedBox(width: 10),
            Expanded(child: _StatChip(colors: colors, icon: Icons.military_tech, value: '${_badges.length}', label: 'Badges')),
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

class _StatChip extends StatelessWidget {
  const _StatChip({required this.colors, required this.icon, required this.value, required this.label});
  final AppColors colors;
  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(color: colors.cardBackgroundSubtle, borderRadius: BorderRadius.circular(14)),
      child: Column(
        children: [
          Icon(icon, size: 18, color: AppColors.brandGold),
          const SizedBox(height: 4),
          Text(value, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: colors.textPrimary)),
          Text(label, style: TextStyle(color: colors.textSecondary, fontSize: 11, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
