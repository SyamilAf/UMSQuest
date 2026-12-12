import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/campus_location.dart';
import '../models/campus_quest.dart';
import '../services/directions_service.dart';
import '../services/tour_run.dart';
import '../widgets/navigation_overlays.dart';
import '../widgets/quest_marker.dart';
import '../models/localized_text.dart';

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
    label = tr('View Quest', 'Lihat Misi');
  } else if (playable.length == 1) {
    label = tr('View Quest', 'Lihat Misi');
  } else if (playable.isNotEmpty) {
    label = tr('View ${playable.length} Quests', 'Lihat ${playable.length} Misi');
  } else {
    label = tr('View Place', 'Lihat Tempat');
  }
  return NearbyPlaceCard(
    name: nav.name,
    category: nav.category,
    icon: nav.icon,
    distance: tr('${formatDistance(directMeters ?? 0)} away', '${formatDistance(directMeters ?? 0)} dari sini'),
    description: nav.description,
    thumb: nav.thumb,
    buttonLabel: label,
    onPressed: onPressed,
  );
}

/// Arrived: the "Location Discovered!" celebration. With [bikeOnTo] (the
/// player walked to a bike rental place first), the main button continues
/// by bike to that destination instead. With [tourRun] (a tour stop), it
/// says which stop this is and the main button plays the quest here.
Widget buildWebDiscoveryOverlay(
  WebDiscovery discovery, {
  required VoidCallback onPrimary,
  required VoidCallback onContinue,
  WebNavTarget? bikeOnTo,
  VoidCallback? onBikeOn,
  TourRun? tourRun,
  VoidCallback? onDoQuest,
}) {
  final nav = discovery.target;
  final playable = nav.playableQuests;
  final xp = playable.fold<int>(0, (sum, q) => sum + q.xpReward);
  final allDone = nav.quests.isNotEmpty && nav.quests.every((q) => q.state == 'completed');

  final opening = discovery.firstTime ? tr('You’ve discovered a new place on campus!', 'Anda telah menemui tempat baharu di kampus!') : tr('You’re at ${nav.name}.', 'Anda berada di ${nav.name}.');
  final String follow;
  if (playable.length == 1) {
    follow = tr('A quest is waiting here. Complete it to earn XP, badges and rewards.', 'Satu misi sedang menanti di sini. Selesaikannya untuk meraih XP, lencana dan ganjaran.');
  } else if (playable.isNotEmpty) {
    follow = tr('${playable.length} quests are waiting here. Complete them to earn XP, badges and rewards.', '${playable.length} misi sedang menanti di sini. Selesaikannya untuk meraih XP, lencana dan ganjaran.');
  } else if (allDone) {
    follow = tr('You’ve completed every quest here. Great exploring!', 'Anda telah menyelesaikan semua misi di sini. Hebat, penjelajah!');
  } else {
    follow = tr('Keep exploring to unlock more quests, badges and rewards.', 'Teruskan meneroka untuk membuka lebih banyak misi, lencana dan ganjaran.');
  }

  if (tourRun != null) {
    return DiscoveryOverlay(
      name: nav.name,
      icon: nav.icon,
      thumb: nav.thumb,
      firstTime: discovery.firstTime,
      message: '$opening ${tr('Stop ${tourRun.stopNumber} of ${tourRun.stopCount} on your tour.', 'Hentian ${tourRun.stopNumber} daripada ${tourRun.stopCount} dalam lawatan anda.')}',
      rewardText: xp > 0 ? tr('Up to +$xp XP here', 'Sehingga +$xp XP di sini') : null,
      primaryLabel: playable.isEmpty ? null : (playable.length == 1 ? tr('Do quest', 'Buat misi') : tr('Do quests', 'Buat misi')),
      onPrimary: onDoQuest,
      continueLabel: tr('Continue', 'Teruskan'),
      onContinue: onContinue,
    );
  }

  return DiscoveryOverlay(
    name: nav.name,
    icon: nav.icon,
    thumb: nav.thumb,
    firstTime: discovery.firstTime,
    message: '$opening $follow',
    rewardText: xp > 0 ? tr('Up to +$xp XP here', 'Sehingga +$xp XP di sini') : null,
    primaryLabel: bikeOnTo != null
        ? tr('Continue by bike to ${bikeOnTo.name}', 'Teruskan dengan basikal ke ${bikeOnTo.name}')
        : (playable.isEmpty ? null : (playable.length == 1 || nav.quest != null ? tr('View Quest', 'Lihat Misi') : tr('View Quests', 'Lihat Misi'))),
    onPrimary: bikeOnTo != null ? onBikeOn : onPrimary,
    continueLabel: bikeOnTo != null ? tr('Not now', 'Bukan sekarang') : tr('Continue', 'Teruskan'),
    onContinue: onContinue,
  );
}
