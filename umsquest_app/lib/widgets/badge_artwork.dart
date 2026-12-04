import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/campus_badge.dart';
import '../models/campus_quest.dart';
import '../services/badges_service.dart';
import '../theme/app_colors.dart';
import 'badge_theme.dart';

/// Ring colour for each rarity set in Badge Management.
Color rarityColor(String rarity) {
  switch (rarity) {
    case 'rare':
      return const Color(0xFF3B82F6);
    case 'epic':
      return const Color(0xFFA855F7);
    case 'legendary':
      return const Color(0xFFF59E0B);
    default:
      return const Color(0xFF94A3B8);
  }
}

String rarityLabel(String rarity) {
  switch (rarity) {
    case 'rare':
      return 'Rare';
    case 'epic':
      return 'Epic';
    case 'legendary':
      return 'Legendary';
    default:
      return 'Common';
  }
}

const ColorFilter _greyscale = ColorFilter.matrix(<double>[
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0, 0, 0, 1, 0, //
]);

/// A badge as players see it: its art (animated badges play once earned)
/// inside a ring in its rarity colour. Locked badges are greyed out with a
/// lock; locked secret badges show only "?".
class BadgeArtwork extends StatelessWidget {
  const BadgeArtwork({
    super.key,
    required this.badge,
    required this.earned,
    this.size = 56,
    this.animate = true,
  });

  final CampusBadge badge;
  final bool earned;
  final double size;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final ring = earned ? rarityColor(badge.rarity) : colors.iconMuted;
    final glow = earned && (badge.rarity == 'epic' || badge.rarity == 'legendary');

    Widget content;
    if (!earned && badge.isSecret) {
      content = Text('?', style: TextStyle(fontSize: size * 0.42, fontWeight: FontWeight.w800, color: colors.iconMuted));
    } else if (badge.hasImage) {
      final thumb = badge.thumbBytes;
      final wantFull = earned && animate && (badge.animated || size > 90);
      Widget still(Uint8List? bytes) => bytes == null
          ? Icon(Icons.military_tech, size: size * 0.5, color: colors.iconMuted)
          : Image.memory(bytes, fit: BoxFit.contain, gaplessPlayback: true);
      content = wantFull
          ? FutureBuilder<Uint8List?>(
              future: BadgesService().fetchBadgeImage(badge.id),
              builder: (context, snapshot) => still(snapshot.data ?? thumb),
            )
          : still(thumb);
      if (!earned) content = Opacity(opacity: 0.5, child: ColorFiltered(colorFilter: _greyscale, child: content));
      content = Padding(padding: EdgeInsets.all(size * 0.08), child: content);
    } else {
      final style = badgeIconStyle(badge.icon);
      content = Container(
        width: size * 0.74,
        height: size * 0.74,
        decoration: BoxDecoration(color: earned ? style.background : colors.progressTrack, shape: BoxShape.circle),
        child: Icon(style.icon, color: earned ? Colors.white : colors.iconMuted, size: size * 0.38),
      );
    }

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: earned ? Colors.white : colors.cardBackgroundSubtle,
              border: Border.all(color: ring, width: size >= 90 ? 4 : 2.5),
              boxShadow: glow ? [BoxShadow(color: ring.withValues(alpha: 0.45), blurRadius: size * 0.22)] : null,
            ),
            child: ClipOval(child: content),
          ),
          if (!earned && !badge.isSecret)
            Positioned(
              right: -1,
              bottom: -1,
              child: Container(
                padding: EdgeInsets.all(size * 0.05),
                decoration: BoxDecoration(color: colors.cardBackground, shape: BoxShape.circle),
                child: Icon(Icons.lock, size: size * 0.2, color: colors.iconMuted),
              ),
            ),
        ],
      ),
    );
  }
}

String _hourLabel(int h) => '${(h + 11) % 12 + 1}${h < 12 ? 'am' : 'pm'}';

/// What a badge asks for, in the same words as the admin portal.
String badgeRequirementText(CampusBadge badge, Map<String, CampusQuest> questsById) {
  final n = badge.criteriaThreshold;
  String plural(String word) => '$n $word${n == 1 ? '' : 's'}';
  switch (badge.criteriaType) {
    case 'questCount':
      return 'Complete ${plural('quest')}';
    case 'points':
      return 'Earn $n points';
    case 'level':
      return 'Reach level $n';
    case 'uniqueLocations':
      return 'Visit $n different location${n == 1 ? '' : 's'}';
    case 'specificLocation':
      final place = questsById.values
          .where((q) => q.locationId == badge.criteriaLocationId && q.locationName.isNotEmpty)
          .map((q) => q.locationName)
          .firstOrNull;
      return place != null ? 'Complete a quest at $place' : 'Complete a quest at a special location';
    case 'specificQuest':
      final quest = questsById[badge.criteriaQuestId];
      return quest != null ? 'Complete "${quest.name}"' : badge.description;
    case 'modeCount':
      const nouns = {'gps': 'GPS check-in', 'photo': 'photo challenge', 'explore': 'exploration quest', 'quiz': 'quiz'};
      final noun = nouns[badge.criteriaMode] ?? 'quest';
      return 'Complete $n ${n == 1 ? noun : (noun == 'quiz' ? 'quizzes' : '${noun}s')}';
    case 'categoryCount':
      const labels = {
        'nature': 'Nature',
        'culture': 'Culture & Heritage',
        'education': 'Education',
        'landmark': 'Landmark',
        'sports': 'Sports & Wellness',
        'food': 'Food & Social',
        'eco': 'EcoCampus',
      };
      return 'Complete ${plural('${labels[badge.criteriaCategory] ?? 'category'} quest')}';
    case 'streak':
      return 'Complete a quest $n day${n == 1 ? '' : 's'} in a row';
    case 'timeOfDay':
      if (badge.criteriaBeforeHour != null) return 'Complete a quest before ${_hourLabel(badge.criteriaBeforeHour!)}';
      if (badge.criteriaAfterHour != null) return 'Complete a quest after ${_hourLabel(badge.criteriaAfterHour!)}';
      return badge.description;
    case 'badgeCount':
      return 'Earn ${plural('other badge')}';
    case 'eventPrize':
      return 'Finish at the top of a seasonal leaderboard';
    default:
      return badge.description;
  }
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// A badge's details: big art (animated if earned), rarity, what it's for
/// and how to earn it, with progress when there is a count to show.
Future<void> showBadgeDetailSheet(
  BuildContext context, {
  required CampusBadge badge,
  required bool earned,
  DateTime? earnedAt,
  required String requirement,
  (int, int)? progress,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (sheetContext) {
      final colors = AppColors.of(sheetContext);
      final hidden = !earned && badge.isSecret;
      final color = rarityColor(badge.rarity);
      final p = progress;
      // Scrolls and stays under 85% of the screen, for short phones,
      // landscape and large text.
      return SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.85),
          child: Container(
            decoration: BoxDecoration(
              color: colors.cardBackground,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 20),
                    decoration: BoxDecoration(color: colors.divider, borderRadius: BorderRadius.circular(2)),
                  ),
                  BadgeArtwork(badge: badge, earned: earned, size: 128),
                  const SizedBox(height: 16),
                  Text(
                    hidden ? 'Secret badge' : badge.name,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: colors.textPrimary),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${rarityLabel(badge.rarity)} · ${badgeCategoryLabel(badge.category)}${badge.isStudentOnly ? ' · Students' : ''}',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: color),
                  ),
                  const SizedBox(height: 12),
                  if (!hidden && badge.description.isNotEmpty)
                    Text(
                      badge.description,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, height: 1.4, color: colors.textPrimary),
                    ),
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: earned ? colors.successBackground : colors.cardBackgroundSubtle,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          earned
                              ? 'Earned${earnedAt != null ? ' on ${earnedAt.day} ${_months[earnedAt.month - 1]} ${earnedAt.year}' : ''}'
                              : (hidden ? 'Keep exploring to discover this badge.' : requirement),
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                            color: earned ? colors.successText : colors.textPrimary,
                          ),
                        ),
                        if (!earned && !hidden && p != null && p.$2 > 0) ...[
                          const SizedBox(height: 10),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: (p.$1 / p.$2).clamp(0, 1).toDouble(),
                              minHeight: 7,
                              backgroundColor: colors.progressTrack,
                              valueColor: AlwaysStoppedAnimation(color),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${p.$1 > p.$2 ? p.$2 : p.$1} / ${p.$2}',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: colors.textSecondary),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// "Badge unlocked!" -- one celebration card per new badge, in turn.
Future<void> showBadgesUnlocked(BuildContext context, List<CampusBadge> badges) async {
  for (var i = 0; i < badges.length; i++) {
    if (!context.mounted) return;
    final badge = badges[i];
    final isLast = i == badges.length - 1;
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close',
      barrierColor: Colors.black.withValues(alpha: 0.72),
      transitionDuration: const Duration(milliseconds: 320),
      transitionBuilder: (context, animation, _, child) {
        final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutBack);
        return FadeTransition(opacity: animation, child: ScaleTransition(scale: curved, child: child));
      },
      pageBuilder: (dialogContext, _, __) {
        final colors = AppColors.of(dialogContext);
        final color = rarityColor(badge.rarity);
        // Scrolls when taller than the screen (landscape, large text) and
        // keeps to a phone-card width.
        return SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Material(
                  color: colors.cardBackground,
                  borderRadius: BorderRadius.circular(26),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(22, 26, 22, 20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'BADGE UNLOCKED!',
                          style: TextStyle(color: AppColors.brandGreen, fontWeight: FontWeight.w800, fontSize: 12.5, letterSpacing: 1.2),
                        ),
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(colors: [color.withValues(alpha: 0.35), color.withValues(alpha: 0)]),
                          ),
                          child: BadgeArtwork(badge: badge, earned: true, size: 140),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          badge.name,
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: colors.textPrimary),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${rarityLabel(badge.rarity)} · ${badgeCategoryLabel(badge.category)}',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: color),
                        ),
                        if (badge.description.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(
                            badge.description,
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13.5, height: 1.4, color: colors.textSecondary),
                          ),
                        ],
                        const SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: () => Navigator.of(dialogContext).pop(),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.brandGreen,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            child: Text(
                              isLast ? 'Awesome!' : 'Next (${badges.length - i - 1} more)',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
