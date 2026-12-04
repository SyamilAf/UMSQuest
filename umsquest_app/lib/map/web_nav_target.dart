import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/campus_location.dart';
import '../models/campus_quest.dart';
import '../services/directions_service.dart';
import '../widgets/navigation_overlays.dart';
import '../widgets/quest_marker.dart';

// Web maps only (CampusMapWebScreen and its flat fallback): where
// navigation is heading, and the cards shown near and at the destination.
// The same as the phone map's.

/// A place (with its quests) or a quest's own spot when it isn't at any
/// listed place.
class WebNavTarget {
  WebNavTarget({
    required this.id,
    required this.name,
    required this.lat,
    required this.lng,
    required this.category,
    required this.icon,
    required this.description,
    this.thumb,
    this.location,
    this.quest,
    this.quests = const [],
  });

  factory WebNavTarget.forLocation(CampusLocation location, List<CampusQuest> quests) => WebNavTarget(
        id: 'location_${location.id}',
        name: location.name,
        lat: location.latitude,
        lng: location.longitude,
        category: location.categoryInfo.label,
        icon: location.categoryInfo.icon,
        description: location.description,
        thumb: location.coverThumbBytes,
        location: location,
        quests: quests,
      );

  factory WebNavTarget.forQuest(CampusQuest quest) => WebNavTarget(
        id: 'quest_${quest.id}',
        name: quest.name,
        lat: quest.latitude,
        lng: quest.longitude,
        category: questCategoryLabel(quest.mode),
        icon: questCategoryIcon(quest.mode),
        description: quest.description,
        quest: quest,
        quests: [quest],
      );

  /// The key DiscoveryService remembers (the same as the phone app's).
  final String id;
  final String name;
  final double lat;
  final double lng;
  final String category;
  final IconData icon;
  final String description;
  final Uint8List? thumb;
  final CampusLocation? location;
  final CampusQuest? quest;
  final List<CampusQuest> quests;

  /// Quests here the player can play now.
  List<CampusQuest> get playableQuests => quests.where((q) => q.state != 'completed' && q.state != 'locked').toList();
}

/// Arrived: which place, and whether it's the player's first time there.
class WebDiscovery {
  const WebDiscovery(this.target, this.firstTime);
  final WebNavTarget target;
  final bool firstTime;
}

/// Close to the destination: what's there and a button to see it.
Widget buildWebNearbyCard(WebNavTarget nav, {required double? directMeters, required VoidCallback onPressed}) {
  final playable = nav.playableQuests;
  final String label;
  if (nav.quest != null) {
    label = 'View Quest';
  } else if (playable.length == 1) {
    label = 'View Quest';
  } else if (playable.isNotEmpty) {
    label = 'View ${playable.length} Quests';
  } else {
    label = 'View Place';
  }
  return NearbyPlaceCard(
    name: nav.name,
    category: nav.category,
    icon: nav.icon,
    distance: '${formatDistance(directMeters ?? 0)} away',
    description: nav.description,
    thumb: nav.thumb,
    buttonLabel: label,
    onPressed: onPressed,
  );
}

/// Arrived: the "Location Discovered!" celebration. With [bikeOnTo] (the
/// player walked to a bike rental place first), the main button continues
/// by bike to that destination instead.
Widget buildWebDiscoveryOverlay(
  WebDiscovery discovery, {
  required VoidCallback onPrimary,
  required VoidCallback onContinue,
  WebNavTarget? bikeOnTo,
  VoidCallback? onBikeOn,
}) {
  final nav = discovery.target;
  final playable = nav.playableQuests;
  final xp = playable.fold<int>(0, (sum, q) => sum + q.xpReward);
  final allDone = nav.quests.isNotEmpty && nav.quests.every((q) => q.state == 'completed');

  final opening = discovery.firstTime ? 'You’ve discovered a new place on campus!' : 'You’re at ${nav.name}.';
  final String follow;
  if (playable.length == 1) {
    follow = 'A quest is waiting here. Complete it to earn XP, badges and rewards.';
  } else if (playable.isNotEmpty) {
    follow = '${playable.length} quests are waiting here. Complete them to earn XP, badges and rewards.';
  } else if (allDone) {
    follow = 'You’ve completed every quest here. Great exploring!';
  } else {
    follow = 'Keep exploring to unlock more quests, badges and rewards.';
  }

  return DiscoveryOverlay(
    name: nav.name,
    icon: nav.icon,
    thumb: nav.thumb,
    firstTime: discovery.firstTime,
    message: '$opening $follow',
    rewardText: xp > 0 ? 'Up to +$xp XP here' : null,
    primaryLabel: bikeOnTo != null
        ? 'Continue by bike to ${bikeOnTo.name}'
        : (playable.isEmpty ? null : (playable.length == 1 || nav.quest != null ? 'View Quest' : 'View Quests')),
    onPrimary: bikeOnTo != null ? onBikeOn : onPrimary,
    continueLabel: bikeOnTo != null ? 'Not now' : 'Continue',
    onContinue: onContinue,
  );
}
