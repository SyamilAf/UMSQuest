import 'package:flutter/material.dart';

/// Icon + background color per reward icon name, looked up by
/// CampusReward's `icon` field. A locked (not-yet-affordable) reward
/// always renders as a plain gray lock icon regardless of this lookup
/// (see RewardCard) -- these colors only apply once a reward is
/// affordable/claimed, same visual language as badges.
class RewardIconStyle {
  final IconData icon;
  final Color background;
  const RewardIconStyle(this.icon, this.background);
}

const Map<String, RewardIconStyle> rewardIconStyles = {
  'certificate': RewardIconStyle(Icons.description, Color(0xFFEA580C)),
  'frame': RewardIconStyle(Icons.image, Color(0xFF14A06E)),
  'access': RewardIconStyle(Icons.lock_open, Color(0xFF2563EB)),
  'album': RewardIconStyle(Icons.photo_album, Color(0xFF7C3AED)),
  'theme': RewardIconStyle(Icons.palette, Color(0xFFDB2777)),
};

RewardIconStyle rewardIconStyle(String icon) => rewardIconStyles[icon] ?? rewardIconStyles['certificate']!;
