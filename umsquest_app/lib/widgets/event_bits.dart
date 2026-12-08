import 'package:flutter/material.dart';

import '../models/leaderboard_event.dart';
import '../theme/app_colors.dart';
import 'app_icon.dart';
import '../utils/app_dates.dart';
import '../models/localized_text.dart';

/// "Mon 26 Oct" / "Isn 26 Okt".
String _day(DateTime d) => '${AppDates.weekdayShort(d.weekday)} ${d.day} ${AppDates.monthShort(d.month)}';

/// "5:30 pm" / "5:30 PTG".
String clockText(DateTime d) {
  final clock = AppDates.clock(d.hour, d.minute);
  return AppLanguage.isMalay ? clock : clock.toLowerCase();
}

bool _isMidnight(DateTime d) => d.hour == 0 && d.minute == 0;

/// "Mon 26 Oct – Sun 1 Nov 2026". The end is exclusive, so a leaderboard
/// ending at midnight shows the day before as its last day.
String eventDateRange(DateTime start, DateTime end) {
  final last = end.subtract(const Duration(minutes: 1));
  if (_isMidnight(start) && _isMidnight(end)) {
    if (start.year == last.year && start.month == last.month && start.day == last.day) {
      return '${_day(start)} ${start.year}';
    }
    final startYear = start.year == last.year ? '' : ' ${start.year}';
    return '${_day(start)}$startYear – ${_day(last)} ${last.year}';
  }
  return '${_day(start)}, ${clockText(start)} – ${_day(last)}, ${clockText(last)}';
}

String spanText(Duration d) {
  final minutes = d.inMinutes.abs();
  if (minutes < 60) return '${minutes < 1 ? 1 : minutes} min';
  if (minutes < 24 * 60) {
    final h = (minutes / 60).round();
    return tr('$h ${h == 1 ? 'hour' : 'hours'}', '$h jam');
  }
  final days = (minutes / (24 * 60)).round();
  return tr('$days ${days == 1 ? 'day' : 'days'}', '$days hari');
}

/// "Ends in 3 days", "Starts in 5 hours", "Ended 2 days ago".
String eventWhenText(LeaderboardEvent e, DateTime now) {
  switch (e.phaseAt(now)) {
    case EventPhase.upcoming:
      return tr('Starts in ${spanText(e.startAt.difference(now))}', 'Bermula dalam ${spanText(e.startAt.difference(now))}');
    case EventPhase.live:
      return tr('Ends in ${spanText(e.endAt.difference(now))}', 'Berakhir dalam ${spanText(e.endAt.difference(now))}');
    case EventPhase.ended:
      final ago = now.difference(e.endAt);
      return ago.inDays > 7
          ? tr('Ended ${AppDates.dayMonthYear(e.endAt)}', 'Berakhir ${AppDates.dayMonthYear(e.endAt)}')
          : tr('Ended ${spanText(ago)} ago', 'Berakhir ${spanText(ago)} yang lalu');
  }
}

String agoText(DateTime t, DateTime now) {
  final d = now.difference(t);
  if (d.inMinutes < 1) return tr('just now', 'baru sahaja');
  if (d.inDays >= 7) return tr('on ${t.day} ${AppDates.monthShort(t.month)}', 'pada ${t.day} ${AppDates.monthShort(t.month)}');
  return tr('${spanText(d)} ago', '${spanText(d)} yang lalu');
}

/// "This week · Mon 19 – Sun 25 Oct" / "October 2026".
String weekCaption(DateTime now) {
  final monday = DateTime(now.year, now.month, now.day - (now.weekday - 1));
  final sunday = DateTime(monday.year, monday.month, monday.day + 6);
  final sameMonth = monday.month == sunday.month;
  final from = sameMonth ? '${AppDates.weekdayShort(1)} ${monday.day}' : _day(monday);
  return tr('This week · $from – ${_day(sunday)} · resets Monday', 'Minggu ini · $from – ${_day(sunday)} · set semula hari Isnin');
}

String monthCaption(DateTime now) =>
    tr('${AppDates.monthLong(now.month)} ${now.year} · resets on the 1st', '${AppDates.monthLong(now.month)} ${now.year} · set semula pada 1hb');

/// A score unit key ('pts' or 'quests') as shown beside a score.
String unitLabel(String unit) => switch (unit) {
      'pts' => tr('pts', 'mata'),
      'quests' => tr('quests', 'misi'),
      _ => unit,
    };

/// The same unit spelt out, for screen readers.
String unitWord(String unit) => unit == 'pts' ? tr('points', 'mata') : unitLabel(unit);

String formatCount(int n) {
  final s = n.abs().toString();
  final out = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
    out.write(s[i]);
  }
  return '${n < 0 ? '-' : ''}$out';
}

/// The event's emoji on a soft gold tile.
class EventIconTile extends StatelessWidget {
  const EventIconTile({super.key, required this.icon, this.size = 48});

  final String icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.of(context).warningBackground,
        borderRadius: BorderRadius.circular(size * 0.3),
        border: Border.all(color: AppColors.of(context).warningBorder),
      ),
      child: Text(icon, style: TextStyle(fontSize: size * 0.5)),
    );
  }
}

/// Live / Upcoming / Ended pill.
class EventPhaseChip extends StatelessWidget {
  const EventPhaseChip({super.key, required this.phase});

  final EventPhase phase;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final (label, bg, fg) = switch (phase) {
      EventPhase.live => (tr('Live', 'Berlangsung'), colors.successBackground, colors.successText),
      EventPhase.upcoming => (tr('Upcoming', 'Akan Datang'), colors.infoBackground, colors.infoText),
      EventPhase.ended => (tr('Ended', 'Tamat'), colors.cardBackgroundSubtle, colors.textSecondary),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (phase == EventPhase.live) ...[
            Container(width: 6, height: 6, decoration: BoxDecoration(color: fg, shape: BoxShape.circle)),
            const SizedBox(width: 5),
          ],
          Text(label, style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}

/// Small grey label with an icon, e.g. "🎁 Top 3 win a prize".
class EventInfoPill extends StatelessWidget {
  const EventInfoPill({super.key, required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: colors.cardBackgroundSubtle, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(icon, size: 12, color: colors.textSecondary),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(color: colors.textSecondary, fontSize: 11, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
