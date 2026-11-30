import 'package:flutter/material.dart';

import '../models/leaderboard_event.dart';
import '../theme/app_colors.dart';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String _day(DateTime d) => '${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}';

String clockText(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'am' : 'pm'}';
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
    return '$h ${h == 1 ? 'hour' : 'hours'}';
  }
  final days = (minutes / (24 * 60)).round();
  return '$days ${days == 1 ? 'day' : 'days'}';
}

/// "Ends in 3 days", "Starts in 5 hours", "Ended 2 days ago".
String eventWhenText(LeaderboardEvent e, DateTime now) {
  switch (e.phaseAt(now)) {
    case EventPhase.upcoming:
      return 'Starts in ${spanText(e.startAt.difference(now))}';
    case EventPhase.live:
      return 'Ends in ${spanText(e.endAt.difference(now))}';
    case EventPhase.ended:
      final ago = now.difference(e.endAt);
      return ago.inDays > 7 ? 'Ended ${e.endAt.day} ${_months[e.endAt.month - 1]} ${e.endAt.year}' : 'Ended ${spanText(ago)} ago';
  }
}

String agoText(DateTime t, DateTime now) {
  final d = now.difference(t);
  if (d.inMinutes < 1) return 'just now';
  if (d.inDays >= 7) return 'on ${t.day} ${_months[t.month - 1]}';
  return '${spanText(d)} ago';
}

/// "This week · Mon 19 – Sun 25 Oct" / "October 2026".
String weekCaption(DateTime now) {
  final monday = DateTime(now.year, now.month, now.day - (now.weekday - 1));
  final sunday = DateTime(monday.year, monday.month, monday.day + 6);
  final sameMonth = monday.month == sunday.month;
  final from = sameMonth ? '${_weekdays[0]} ${monday.day}' : _day(monday);
  return 'This week · $from – ${_day(sunday)} · resets Monday';
}

String monthCaption(DateTime now) => '${_monthNames[now.month - 1]} ${now.year} · resets on the 1st';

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
        gradient: const LinearGradient(colors: [Color(0xFFFFF8E1), Color(0xFFFFECCC)]),
        borderRadius: BorderRadius.circular(size * 0.3),
        border: Border.all(color: const Color(0xFFF6E2B5)),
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
      EventPhase.live => ('Live', colors.successBackground, colors.successText),
      EventPhase.upcoming => ('Upcoming', const Color(0xFFE8F0FF), const Color(0xFF2952CC)),
      EventPhase.ended => ('Ended', colors.cardBackgroundSubtle, colors.textSecondary),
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
          Icon(icon, size: 12, color: colors.textSecondary),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(color: colors.textSecondary, fontSize: 11, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
