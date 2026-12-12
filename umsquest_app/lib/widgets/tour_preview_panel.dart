import 'package:flutter/material.dart';

import '../models/campus_location.dart';
import '../models/campus_quest.dart';
import '../models/localized_text.dart';
import '../services/directions_service.dart';
import '../services/tour_planner.dart';
import '../services/tour_preview.dart';
import '../theme/app_colors.dart';
import '../utils/app_dates.dart';
import 'app_icon.dart';
import 'game_button.dart';
import 'game_stat_tile.dart';
import 'opening_hours_lines.dart';
import 'route_preview_sheet.dart';

export '../services/tour_preview.dart';

/// "45 min", "1 h 20 min".
String formatTourMinutes(double seconds) {
  final minutes = (seconds / 60).round().clamp(1, 1 << 30);
  if (minutes < 60) return '$minutes min';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m == 0 ? tr('$h h', '$h jam') : tr('$h h $m min', '$h jam $m min');
}

/// The flag a tour's own start or end shows on the map (stops show their
/// number).
IconData? tourMarkerIcon(TourMarkerKind kind) => switch (kind) {
      TourMarkerKind.start => Icons.flag_rounded,
      TourMarkerKind.end => Icons.sports_score_rounded,
      TourMarkerKind.stop => null,
    };

/// The tour preview under the map (like the route preview): the tour's
/// totals, anything the player should know, every stop in order with its
/// arrival time and quests, and Start. Removing a stop re-plans at once.
/// Shared by the phone map and both web maps; [onHeightChanged] reports
/// the panel's height so the map keeps the tour above it.
class TourPreviewPanel extends StatefulWidget {
  const TourPreviewPanel({
    super.key,
    required this.preview,
    required this.onStart,
    required this.onCancel,
    this.onHeightChanged,
  });

  final TourPreview preview;

  /// Runs straight from the tap (the web map keeps the screen awake then).
  final VoidCallback onStart;
  final VoidCallback onCancel;
  final ValueChanged<double>? onHeightChanged;

  @override
  State<TourPreviewPanel> createState() => _TourPreviewPanelState();
}

class _TourPreviewPanelState extends State<TourPreviewPanel> {
  TourPreview get _preview => widget.preview;

  @override
  void initState() {
    super.initState();
    _preview.addListener(_changed);
  }

  @override
  void didUpdateWidget(TourPreviewPanel old) {
    super.didUpdateWidget(old);
    if (!identical(old.preview, widget.preview)) {
      old.preview.removeListener(_changed);
      widget.preview.addListener(_changed);
    }
  }

  @override
  void dispose() {
    _preview.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final preview = _preview;
    final plan = preview.plan;
    final loading = preview.loading;
    final empty = preview.isEmpty;

    final panel = Material(
      color: colors.cardBackground,
      elevation: 12,
      shadowColor: Colors.black.withValues(alpha: 0.3),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          // The map above keeps a good part of the screen for the tour.
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.62),
          // Start stays in view; everything above it scrolls.
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 14, 12, 0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Header(preview: preview, colors: colors, onCancel: widget.onCancel),
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SizedBox(height: 14),
                            if (loading)
                              _Planning(colors: colors)
                            else if (empty || plan == null) ...[
                              PanelNote(
                                icon: Icons.info_outline_rounded,
                                text: preview.emptyReason,
                                background: colors.cardBackgroundSubtle,
                                foreground: colors.textSecondary,
                              ),
                            ] else ...[
                              _Totals(plan: plan, setup: preview.setup, colors: colors),
                              ..._notes(colors, plan, preview),
                              const SizedBox(height: 12),
                              ..._stops(colors, plan, preview),
                            ],
                            if (!loading && preview.removedCount > 0)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton.icon(
                                  onPressed: preview.putBack,
                                  icon: const AppIcon(Icons.undo_rounded, size: 18),
                                  label: Text(
                                    preview.removedCount == 1
                                        ? tr('Put back the stop you removed', 'Kembalikan hentian yang dibuang')
                                        : tr('Put back ${preview.removedCount} removed stops', 'Kembalikan ${preview.removedCount} hentian yang dibuang'),
                                    style: const TextStyle(fontWeight: FontWeight.w800),
                                  ),
                                  style: TextButton.styleFrom(
                                    foregroundColor: colors.accentText,
                                    minimumSize: const Size(0, 48),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
                child: GameButton(
                  label: loading ? tr('Planning your tour...', 'Merancang lawatan anda...') : tr('Start tour', 'Mula lawatan'),
                  icon: Icons.navigation_rounded,
                  loading: loading,
                  onPressed: loading || empty ? null : widget.onStart,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final report = widget.onHeightChanged;
    return report == null ? panel : SizeReporter(onHeight: report, child: panel);
  }

  /// What the player should know before setting off, most important first.
  List<Widget> _notes(AppColors colors, TourPlan plan, TourPreview preview) {
    final notes = plan.notes;
    String names(List<TourPlace> places) => places.map((p) => p.location?.name ?? '').where((n) => n.isNotEmpty).join(', ');
    final out = <Widget>[
      if (notes.offline)
        PanelNote(
          icon: Icons.wifi_off_rounded,
          text: tr('Couldn’t reach the map service, so the times are estimates.', 'Perkhidmatan peta tidak dapat dihubungi, jadi masa ini ialah anggaran.'),
          background: colors.errorBackground,
          foreground: colors.errorText,
        )
      else if (notes.estimatedTimes)
        PanelNote(
          icon: Icons.straighten_rounded,
          text: tr('Some times are estimates: part of the way has no mapped path.', 'Sesetengah masa ialah anggaran: sebahagian laluan tiada laluan berpeta.'),
          background: colors.cardBackgroundSubtle,
          foreground: colors.textSecondary,
        ),
      if (notes.notEnoughTimeForHighlights)
        PanelNote(
          icon: Icons.hourglass_bottom_rounded,
          text: tr(
            'Not enough time for all highlights. Left out: ${names(notes.missedMustSee)}.',
            'Masa tidak cukup untuk semua tarikan utama. Tidak termasuk: ${names(notes.missedMustSee)}.',
          ),
          background: colors.warningBackground,
          foreground: colors.warningText,
        ),
      if (notes.closedOnArrival.isNotEmpty)
        PanelNote(
          icon: Icons.schedule_rounded,
          text: tr(
            '${names(notes.closedOnArrival)} may be closed by the time you get there.',
            '${names(notes.closedOnArrival)} mungkin sudah ditutup apabila anda tiba.',
          ),
          background: colors.warningBackground,
          foreground: colors.warningText,
        ),
      if (notes.interestsWidened)
        PanelNote(
          icon: Icons.interests_rounded,
          text: tr(
            'No places match your interests yet, so this tour shows every highlight.',
            'Belum ada tempat yang sepadan dengan minat anda, jadi lawatan ini menunjukkan semua tarikan.',
          ),
          background: colors.infoBackground,
          foreground: colors.infoText,
        ),
      if (notes.closedNow.isNotEmpty)
        PanelNote(
          icon: Icons.door_front_door_rounded,
          text: tr('Closed right now, so left out: ${names(notes.closedNow)}.', 'Ditutup sekarang, jadi tidak termasuk: ${names(notes.closedNow)}.'),
          background: colors.cardBackgroundSubtle,
          foreground: colors.textSecondary,
        ),
      if (notes.hoursUnclear.isNotEmpty)
        PanelNote(
          icon: Icons.help_outline_rounded,
          text: tr(
            'Check the opening hours at ${names(notes.hoursUnclear)}: we couldn’t read them.',
            'Semak waktu dibuka di ${names(notes.hoursUnclear)}: kami tidak dapat membacanya.',
          ),
          background: colors.cardBackgroundSubtle,
          foreground: colors.textSecondary,
        ),
    ];
    return [
      for (final note in out) ...[const SizedBox(height: 10), note],
    ];
  }

  /// The start (when it's somewhere else), each stop with the way to it,
  /// and the end.
  List<Widget> _stops(AppColors colors, TourPlan plan, TourPreview preview) {
    final mode = preview.mode;
    final start = plan.start;
    final approach = plan.approach;
    final rows = <Widget>[];
    if (start != null && approach != null && !(plan.stops.isNotEmpty && plan.stops.first.place.id == start.id)) {
      rows.add(
        _StopRow(
          colors: colors,
          coin: GameCoin(icon: Icons.flag_rounded, gem: AppColors.brandGreen, size: 30),
          title: tr('Start at ${start.location?.name ?? ''}', 'Mula di ${start.location?.name ?? ''}'),
          detail: tr(
            '${formatTourMinutes(approach.seconds)} · ${formatDistance(approach.meters)} from you',
            '${formatTourMinutes(approach.seconds)} · ${formatDistance(approach.meters)} dari anda',
          ),
        ),
      );
    }
    for (var i = 0; i < plan.stops.length; i++) {
      final stop = plan.stops[i];
      final name = stop.place.location?.name ?? '';
      if (rows.isNotEmpty || stop.legIn.meters > 0) rows.add(_LegLine(leg: stop.legIn, mode: mode, colors: colors));
      rows.add(
        _StopRow(
          colors: colors,
          coin: GameCoin(text: '${i + 1}', gem: AppColors.brandGreen, size: 30),
          title: name,
          detail: tr(
            'Arrive ${_clock(stop.arrival)} · ${stop.place.visitMinutes} min here',
            'Tiba ${_clock(stop.arrival)} · ${stop.place.visitMinutes} min di sini',
          ),
          hours: stop.place.location?.hoursLines ?? const [],
          quests: preview.questsAt(stop.place),
          onRemove: preview.canRemove(stop) ? () => preview.remove(stop.place.id) : null,
          removeLabel: tr('Remove $name from the tour', 'Buang $name daripada lawatan'),
        ),
      );
    }
    final finish = plan.finish;
    if (finish != null) {
      final endAt = preview.request().endAt;
      rows
        ..add(_LegLine(leg: finish, mode: mode, colors: colors))
        ..add(
          _StopRow(
            colors: colors,
            coin: GameCoin(icon: Icons.sports_score_rounded, gem: AppColors.brandGreen, size: 30),
            title: endAt == null
                ? tr('Back where you started', 'Kembali ke tempat mula')
                : tr('Finish at ${endAt.location?.name ?? ''}', 'Tamat di ${endAt.location?.name ?? ''}'),
            detail: tr('Arrive ${_clock(plan.finishTime)}', 'Tiba ${_clock(plan.finishTime)}'),
          ),
        );
    }
    return rows;
  }
}

String _clock(DateTime time) {
  final local = time.toLocal();
  return AppDates.clock(local.hour, local.minute);
}

class _Header extends StatelessWidget {
  const _Header({required this.preview, required this.colors, required this.onCancel});

  final TourPreview preview;
  final AppColors colors;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final setup = preview.setup;
    final tour = setup.tour;
    final parts = [
      setup.mode.label,
      if (tour != null) tour.themeLabel else ?setup.budget?.label,
      if (setup.roundTrip && tour == null) tr('Round trip', 'Pergi balik'),
    ];
    return Row(
      children: [
        GameCoin(icon: tour?.themeIcon ?? Icons.route_rounded, gem: AppColors.brandGreen, size: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                setup.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, height: 1.2, color: colors.textPrimary),
              ),
              Text(
                parts.join(' · '),
                maxLines: 2,
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: colors.textSecondary),
              ),
            ],
          ),
        ),
        IconButton(
          onPressed: onCancel,
          tooltip: tr('Cancel', 'Batal'),
          icon: AppIcon(Icons.close_rounded, color: colors.textSecondary),
        ),
      ],
    );
  }
}

class _Planning extends StatelessWidget {
  const _Planning({required this.colors});

  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 52,
      decoration: BoxDecoration(color: colors.cardBackgroundSubtle, borderRadius: BorderRadius.circular(14)),
      alignment: Alignment.center,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.brandGreen)),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              tr('Finding the best order from where you are...', 'Mencari susunan terbaik dari lokasi anda...'),
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: colors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tour time (in Time Violet), distance and when it ends.
class _Totals extends StatelessWidget {
  const _Totals({required this.plan, required this.setup, required this.colors});

  final TourPlan plan;
  final TourSetup setup;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    final budget = setup.budget;
    Widget cell(String value, String label, Color ink) => Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
            child: Column(
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(value, maxLines: 1, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: ink)),
                ),
                const SizedBox(height: 2),
                // Wraps rather than clipping a word ("daripada Separuh hari").
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: colors.textSecondary),
                ),
              ],
            ),
          ),
        );
    final divider = Container(width: 1, height: 30, color: colors.cardBorder);
    final stops = plan.stops.length;
    return Semantics(
      container: true,
      child: Container(
        decoration: BoxDecoration(color: colors.cardBackgroundSubtle, borderRadius: BorderRadius.circular(16)),
        child: Row(
          children: [
            cell(
              formatTourMinutes(plan.totalSeconds),
              budget == null ? tr('Tour time', 'Masa lawatan') : tr('of ${budget.label}', 'daripada ${budget.label}'),
              colors.timeText,
            ),
            divider,
            cell(formatDistance(plan.totalMeters), stops == 1 ? tr('1 stop', '1 hentian') : tr('$stops stops', '$stops hentian'), colors.textPrimary),
            divider,
            cell(_clock(plan.finishTime), tr('Ends about', 'Tamat kira-kira'), colors.textPrimary),
          ],
        ),
      ),
    );
  }
}

/// The way between two rows: "6 min · 450 m" under the mode's icon.
class _LegLine extends StatelessWidget {
  const _LegLine({required this.leg, required this.mode, required this.colors});

  final TourLeg leg;
  final TravelMode mode;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 30,
            child: Center(child: Container(width: 2, height: 22, color: colors.cardBorder)),
          ),
          const SizedBox(width: 12),
          AppIcon(mode.icon, size: 15, color: colors.textSecondary),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              leg.meters <= 0 ? tr('Right here', 'Di sini') : '${formatTourMinutes(leg.seconds)} · ${formatDistance(leg.meters)}',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: colors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

class _StopRow extends StatelessWidget {
  const _StopRow({
    required this.colors,
    required this.coin,
    required this.title,
    required this.detail,
    this.hours = const [],
    this.quests = const [],
    this.onRemove,
    this.removeLabel,
  });

  final AppColors colors;
  final Widget coin;
  final String title;
  final String detail;

  /// All of the stop's opening hours.
  final List<LocationHours> hours;
  final List<CampusQuest> quests;
  final VoidCallback? onRemove;
  final String? removeLabel;

  @override
  Widget build(BuildContext context) {
    final playable = quests.where((q) => q.state != 'completed' && q.state != 'locked').length;
    final allDone = quests.isNotEmpty && quests.every((q) => q.state == 'completed');
    // Next to a list of hours, the number and the button stay by the name.
    final tall = hours.length > 1;
    return Row(
      crossAxisAlignment: tall ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        tall ? Padding(padding: const EdgeInsets.only(top: 7), child: coin) : coin,
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, height: 1.25, color: colors.textPrimary),
                ),
                Text(detail, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: colors.textSecondary)),
                if (hours.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  OpeningHoursLines(lines: hours, colors: colors, fontSize: 12.5),
                ],
                if (playable > 0 || allDone) ...[
                  const SizedBox(height: 4),
                  _QuestBadge(
                    colors: colors,
                    done: playable == 0,
                    text: playable == 0
                        ? tr('Quests done', 'Misi selesai')
                        : (playable == 1 ? tr('1 quest here', '1 misi di sini') : tr('$playable quests here', '$playable misi di sini')),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (onRemove != null)
          IconButton(
            onPressed: onRemove,
            tooltip: removeLabel,
            icon: AppIcon(Icons.remove_circle_outline_rounded, color: colors.textSecondary),
          )
        else
          const SizedBox(width: 8),
      ],
    );
  }
}

/// The quests at a stop: how many can be played there, or that they're done.
class _QuestBadge extends StatelessWidget {
  const _QuestBadge({required this.colors, required this.done, required this.text});

  final AppColors colors;
  final bool done;
  final String text;

  @override
  Widget build(BuildContext context) {
    final background = done ? colors.cardBackgroundSubtle : colors.successBackground;
    final foreground = done ? colors.textSecondary : colors.successText;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(done ? Icons.check_rounded : Icons.flag_rounded, size: 13, color: foreground),
          const SizedBox(width: 4),
          Flexible(
            child: Text(text, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: foreground)),
          ),
        ],
      ),
    );
  }
}
