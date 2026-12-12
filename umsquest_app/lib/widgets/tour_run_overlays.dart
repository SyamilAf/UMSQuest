import 'package:flutter/material.dart';

import '../models/campus_location.dart';
import '../models/campus_quest.dart';
import '../models/localized_text.dart';
import '../screens/quest_detail_screen.dart';
import '../services/badges_service.dart';
import '../services/directions_service.dart';
import '../services/locations_service.dart';
import '../services/quest_progress_service.dart';
import '../services/tour_run.dart';
import '../theme/app_colors.dart';
import 'app_icon.dart';
import 'badge_artwork.dart';
import 'game_button.dart';
import 'game_pressable.dart';
import 'game_progress_bar.dart';
import 'game_stat_tile.dart';
import 'location_info_card.dart';
import 'map_card.dart';
import 'reward_moment.dart';
import 'tour_preview_panel.dart' show formatTourMinutes;

export '../services/tour_run.dart';

// The tour while it's played, the same on the phone map and both web maps:
// the tour bar under the navigation banner, the stop card once the player
// is at a stop, the Resume button and sheet for a paused tour, the question
// before the stops are put in another order, and the finish.

/// The place a tour target is at, or what it is ("Tour start", "Back
/// where you started").
String tourTargetName(TourTarget? target, List<CampusLocation> locations) {
  final location = TourRun.locationOf(target, locations);
  if (location != null) return location.name;
  return switch (target?.kind) {
    TourTargetKind.start => tr('Tour start', 'Permulaan lawatan'),
    TourTargetKind.end => target?.locationId == null ? tr('Back where you started', 'Kembali ke tempat mula') : tr('Tour finish', 'Penamat lawatan'),
    _ => tr('Tour stop', 'Hentian lawatan'),
  };
}

IconData tourTargetIcon(TourTarget? target) => switch (target?.kind) {
      TourTargetKind.start => Icons.flag_rounded,
      TourTargetKind.end => Icons.sports_score_rounded,
      _ => Icons.place_rounded,
    };

/// "Stop 2 of 5", or what the leg leads to.
String tourTargetKicker(TourRun run) => switch (run.current?.kind) {
      TourTargetKind.start => tr('Head to the tour start', 'Menuju ke permulaan lawatan'),
      TourTargetKind.end => tr('Last leg', 'Bahagian terakhir'),
      _ => tr('Stop ${run.stopNumber} of ${run.stopCount}', 'Hentian ${run.stopNumber} daripada ${run.stopCount}'),
    };

String _stopsDone(TourRun run) => tr('${run.stopsDone} of ${run.stopCount} stops done', '${run.stopsDone} daripada ${run.stopCount} hentian selesai');

/// The coin for the current target: its stop number, or a flag.
Widget _targetCoin(TourRun run, {double size = 34}) {
  final target = run.current;
  final isStop = target?.kind == TourTargetKind.stop;
  return GameCoin(
    text: isStop ? '${run.stopNumber}' : null,
    icon: isStop ? null : tourTargetIcon(target),
    gem: AppColors.brandGreen,
    size: size,
  );
}

/// Under the navigation banner while heading for a stop: which stop, how
/// far through the tour, Skip and Pause.
class TourBar extends StatelessWidget {
  const TourBar({super.key, required this.run, required this.locations, required this.onSkip, required this.onPause});

  final TourRun run;
  final List<CampusLocation> locations;
  final VoidCallback onSkip;
  final VoidCallback onPause;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final target = run.current;
    final total = run.stopCount;
    // The text gets the card's full width (long place names, Malay at
    // large text); Skip and Pause sit at the end of the progress row.
    return MapCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 0),
      radius: 18,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              children: [
                _targetCoin(run),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tourTargetKicker(run),
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: colors.accentText),
                      ),
                      Text(
                        tourTargetName(target, locations),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, height: 1.2, color: colors.textPrimary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Row(
            children: [
              Expanded(
                child: GameProgressBar(
                  value: total == 0 ? 0 : run.stopsDone / total,
                  color: AppColors.brandGreen,
                  slim: true,
                  semanticsLabel: _stopsDone(run),
                ),
              ),
              const SizedBox(width: 4),
              if (target?.kind == TourTargetKind.stop)
                IconButton(
                  onPressed: onSkip,
                  tooltip: tr('Skip this stop', 'Langkau hentian ini'),
                  color: colors.textSecondary,
                  icon: const AppIcon(Icons.skip_next_rounded),
                ),
              IconButton(
                onPressed: onPause,
                tooltip: tr('Pause tour', 'Jeda lawatan'),
                color: colors.textSecondary,
                icon: const AppIcon(Icons.pause_rounded),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// At a stop, after the celebration: its quests, then on to the next stop
/// (or the finish).
class TourStopCard extends StatelessWidget {
  const TourStopCard({
    super.key,
    required this.run,
    required this.locations,
    required this.quests,
    required this.onDoQuest,
    required this.onNext,
    required this.onPause,
    this.busy = false,
  });

  final TourRun run;
  final List<CampusLocation> locations;

  /// The quests at this stop (as the map shows them to this player).
  final List<CampusQuest> quests;
  final VoidCallback onDoQuest;
  final VoidCallback onNext;
  final VoidCallback onPause;

  /// Working out the next leg.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final playable = quests.where((q) => q.state != 'completed' && q.state != 'locked').toList();
    final ahead = run.stopsAhead;
    final String nextLabel;
    final IconData nextIcon;
    if (!run.onLastStop) {
      nextLabel = tr('Next stop', 'Hentian seterusnya');
      nextIcon = Icons.arrow_forward_rounded;
    } else if (run.hasEnd) {
      nextLabel = tr('Head to the finish', 'Menuju ke penamat');
      nextIcon = Icons.sports_score_rounded;
    } else {
      nextLabel = tr('Finish tour', 'Tamatkan lawatan');
      nextIcon = Icons.sports_score_rounded;
    }
    final String questLine;
    if (playable.length == 1) {
      questLine = tr('1 quest here', '1 misi di sini');
    } else if (playable.isNotEmpty) {
      questLine = tr('${playable.length} quests here', '${playable.length} misi di sini');
    } else if (quests.isNotEmpty) {
      questLine = tr('You’ve done the quests here', 'Anda telah menyelesaikan misi di sini');
    } else {
      questLine = tr('No quest here. Enjoy the place.', 'Tiada misi di sini. Nikmati tempat ini.');
    }
    final nextLine = ahead.isEmpty
        ? (run.hasEnd ? tr('Then: ${tourTargetName(run.targets.last, locations)}', 'Kemudian: ${tourTargetName(run.targets.last, locations)}') : tr('This is the last stop', 'Ini hentian terakhir'))
        : tr('Next: ${tourTargetName(ahead.first, locations)}', 'Seterusnya: ${tourTargetName(ahead.first, locations)}');

    return MapCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _targetCoin(run, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Stop ${run.stopNumber} of ${run.stopCount} · You’re here', 'Hentian ${run.stopNumber} daripada ${run.stopCount} · Anda di sini'),
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: colors.accentText),
                    ),
                    Text(
                      tourTargetName(run.current, locations),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, height: 1.2, color: colors.textPrimary),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onPause,
                tooltip: tr('Pause tour', 'Jeda lawatan'),
                color: colors.textSecondary,
                icon: const AppIcon(Icons.pause_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Line(
                  icon: playable.isNotEmpty ? Icons.extension_rounded : (quests.isNotEmpty ? Icons.check_circle_rounded : Icons.photo_camera_rounded),
                  text: questLine,
                  color: playable.isNotEmpty || quests.isNotEmpty ? colors.successText : colors.textSecondary,
                  bold: playable.isNotEmpty,
                ),
                const SizedBox(height: 4),
                _Line(icon: Icons.route_rounded, text: nextLine, color: colors.textSecondary),
                const SizedBox(height: 12),
                if (playable.isNotEmpty) ...[
                  GameButton(
                    label: playable.length == 1 ? tr('Do quest', 'Buat misi') : tr('Do quests', 'Buat misi'),
                    icon: Icons.play_arrow_rounded,
                    onPressed: busy ? null : onDoQuest,
                  ),
                  const SizedBox(height: 8),
                  GameButton.secondary(label: nextLabel, icon: nextIcon, onPressed: busy ? null : onNext, loading: busy),
                ] else
                  GameButton(label: nextLabel, icon: nextIcon, onPressed: busy ? null : onNext, loading: busy),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.text, required this.color, this.bold = false});

  final IconData icon;
  final String text;
  final Color color;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: AppIcon(icon, size: 16, color: color)),
        const SizedBox(width: 6),
        Expanded(
          child: Text(text, style: TextStyle(fontSize: 13, height: 1.3, fontWeight: bold ? FontWeight.w800 : FontWeight.w600, color: color)),
        ),
      ],
    );
  }
}

/// On the map while a tour is paused, where the Tours button usually is.
class MapResumeTourButton extends StatelessWidget {
  const MapResumeTourButton({super.key, required this.run, required this.onPressed});

  final TourRun run;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return GamePressable(
      onTap: onPressed,
      semanticLabel: '${tr('Resume tour', 'Sambung lawatan')}. ${_stopsDone(run)}',
      builder: (context, pressed) => MapCard.pill(
        padding: const EdgeInsets.fromLTRB(5, 5, 14, 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            GameCoin(icon: Icons.play_arrow_rounded, gem: AppColors.brandGreen, size: 34),
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('Resume tour', 'Sambung lawatan'),
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: colors.textPrimary),
                  ),
                  Text(
                    _stopsDone(run),
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: colors.textSecondary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum TourPausedChoice { resume, end }

/// A paused tour: how far it got, then Resume or End.
Future<TourPausedChoice?> showTourPausedSheet(BuildContext context, TourRun run, List<CampusLocation> locations) {
  return showModalBottomSheet<TourPausedChoice>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.read(context).cardBackground,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (sheetContext) {
      final colors = AppColors.of(sheetContext);
      final distance = run.distanceMeters >= 10 ? ' · ${formatDistance(run.distanceMeters)}' : '';
      final time = run.activeTime.inMinutes >= 1 ? ' · ${formatTourMinutes(run.activeTime.inSeconds.toDouble())}' : '';
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: colors.cardBorder, borderRadius: BorderRadius.circular(999)),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  GameCoin(icon: Icons.route_rounded, gem: AppColors.brandGreen, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(run.title, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: colors.textPrimary)),
                        Text(
                          '${tr('Paused', 'Dijeda')} · ${_stopsDone(run)}$distance$time',
                          style: TextStyle(fontSize: 13, height: 1.35, color: colors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _Line(
                icon: tourTargetIcon(run.current),
                text: run.atStop
                    ? tr('You were at ${tourTargetName(run.current, locations)}', 'Anda berada di ${tourTargetName(run.current, locations)}')
                    : tr('Next: ${tourTargetName(run.current, locations)}', 'Seterusnya: ${tourTargetName(run.current, locations)}'),
                color: colors.textPrimary,
                bold: true,
              ),
              const SizedBox(height: 20),
              GameButton(
                label: tr('Resume tour', 'Sambung lawatan'),
                icon: Icons.play_arrow_rounded,
                onPressed: () => Navigator.of(sheetContext).pop(TourPausedChoice.resume),
              ),
              const SizedBox(height: 8),
              GameButton.secondary(
                label: tr('End tour', 'Tamatkan lawatan'),
                icon: Icons.close_rounded,
                onPressed: () => Navigator.of(sheetContext).pop(TourPausedChoice.end),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Before putting more than one stop in another order: the new order, the
/// time it saves, and the choice.
Future<bool> askTourReorder(BuildContext context, {required List<String> names, required int savedMinutes}) async {
  final yes = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.read(context).cardBackground,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (sheetContext) {
      final colors = AppColors.of(sheetContext);
      return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: colors.cardBorder, borderRadius: BorderRadius.circular(999)),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              tr('A quicker order from here', 'Susunan lebih cepat dari sini'),
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: colors.textPrimary),
            ),
            const SizedBox(height: 4),
            Text(
              tr('Visiting the stops in this order saves about $savedMinutes min.', 'Melawat hentian mengikut susunan ini menjimatkan kira-kira $savedMinutes min.'),
              style: TextStyle(fontSize: 13.5, height: 1.35, color: colors.textSecondary),
            ),
            const SizedBox(height: 14),
            for (var i = 0; i < names.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    GameCoin(text: '${i + 1}', gem: AppColors.brandGreen, size: 28),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(names[i], style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: colors.textPrimary)),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            GameButton(
              label: tr('Use this order', 'Guna susunan ini'),
              icon: Icons.route_rounded,
              onPressed: () => Navigator.of(sheetContext).pop(true),
            ),
            const SizedBox(height: 8),
            GameButton.secondary(
              label: tr('Keep my order', 'Kekalkan susunan saya'),
              onPressed: () => Navigator.of(sheetContext).pop(false),
            ),
          ],
        ),
      ),
    );
    },
  );
  return yes ?? false;
}

/// Before heading on: the stops ahead in the fastest order from [here].
/// One stop moving happens quietly; more than one asks the player first.
Future<void> reorderTourIfQuicker(BuildContext context, TourRun run, RoutePoint? here, List<CampusLocation> locations) async {
  if (here == null) return;
  final better = run.betterOrder(here);
  if (better == null) return;
  final after = [for (final t in better.order) t.locationId];
  if (TourRun.movesAtMostOne(run.orderOfAhead(), after)) {
    run.applyOrder(better.order);
    return;
  }
  final yes = await askTourReorder(
    context,
    names: [for (final t in better.order) tourTargetName(t, locations)],
    savedMinutes: better.savedMinutes,
  );
  if (yes) run.applyOrder(better.order);
}

/// "Do quest": the stop's one quest straight away, or its place card to
/// pick one. Returns the quests at the stop with this player's progress
/// read again (so the card knows what's done), or null when nothing was
/// opened.
Future<List<CampusQuest>?> playTourStopQuests(
  BuildContext context, {
  required CampusLocation location,
  required List<CampusQuest> quests,
  required String? userId,
  LocationsService? locationsService,
}) async {
  final playable = quests.where((q) => q.state != 'completed' && q.state != 'locked').toList();
  CampusQuest? chosen;
  if (playable.length == 1) {
    chosen = playable.first;
  } else {
    chosen = await showModalBottomSheet<CampusQuest>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => LocationInfoCard(
        location: location,
        quests: quests,
        locationsService: locationsService,
        onQuestTap: (quest) => Navigator.of(sheetContext).pop(quest),
      ),
    );
  }
  if (chosen == null || !context.mounted) return null;
  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => QuestDetailScreen(quest: chosen!)));
  try {
    return await QuestProgressService().questsForPlayer(userId, quests, force: true);
  } catch (_) {
    return null;
  }
}

/// [all] with the quests in [fresh] swapped in.
List<CampusQuest> withFreshQuests(List<CampusQuest> all, List<CampusQuest> fresh) {
  final byId = {for (final q in fresh) q.id: q};
  return [for (final q in all) byId[q.id] ?? q];
}

/// The finish: the tour's reward moment, then any badge it unlocked (the
/// toursCompleted badges count it). A tour with every stop skipped only
/// says it ended.
Future<void> celebrateTourEnd(BuildContext context, TourRun run, {required bool isStudent}) async {
  final userId = run.userId;
  if (!run.finished) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(tr('Tour ended. Every stop was skipped, so it doesn’t count as finished.', 'Lawatan tamat. Semua hentian dilangkau, jadi ia tidak dikira selesai.'))),
    );
    return;
  }
  // The record first, so the badge check counts this tour.
  await TourRunStore.saveRemote(run);
  final badges = userId == null
      ? Future.value(const <Never>[])
      : BadgesService().checkAndAwardBadges(userId, isStudent: isStudent).catchError((Object _) => const <Never>[]);
  if (!context.mounted) return;

  final visited = run.visited.length;
  final total = run.stopCount;
  final distance = run.distanceMeters >= 10 ? formatDistance(run.distanceMeters) : null;
  final minutes = run.activeTime.inSeconds;
  final skipped = run.skipped.length;
  await showRewardMoment(
    context,
    eyebrow: tr('TOUR COMPLETE!', 'LAWATAN SELESAI!'),
    title: run.title,
    subtitle: [
      tr('$visited of $total stops', '$visited daripada $total hentian'),
      ?distance,
      if (minutes >= 60) formatTourMinutes(minutes.toDouble()),
    ].join(' · '),
    body: skipped == 0
        ? tr('You saw every stop. Great exploring!', 'Anda melihat semua hentian. Hebat, penjelajah!')
        : tr('You can visit the ${skipped == 1 ? 'stop' : 'stops'} you skipped any time from the map.', 'Anda boleh melawat hentian yang dilangkau bila-bila masa dari peta.'),
    art: const TourMedal(size: 132),
  );
  final newly = await badges;
  if (newly.isNotEmpty && context.mounted) await showBadgesUnlocked(context, newly);
}

/// A finished tour, on a treasure-gold medallion (gold: an achievement).
class TourMedal extends StatelessWidget {
  const TourMedal({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.07),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.treasureGoldLight, AppColors.treasureGoldDeep],
        ),
      ),
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.treasureInk.withValues(alpha: 0.35), width: 2),
        ),
        alignment: Alignment.center,
        child: AppIcon(Icons.sports_score_rounded, color: AppColors.treasureInk, size: size * 0.46),
      ),
    );
  }
}
