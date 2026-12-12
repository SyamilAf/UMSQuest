/// Reads a location's opening hours, as typed in the admin portal, well
/// enough to tell whether the place is open at a given time.
///
/// The portal suggests "Open 24 hours", "Daily, 8:00 AM – 5:00 PM" and
/// "Mon – Fri, 8:00 AM – 5:00 PM", but admins can type anything, e.g.
/// "Mon – Thu 8am – 1pm, 2pm – 5pm; Fri 8am – 12pm; Sat, Sun: Closed".
/// Only the English text is read (the Malay is a translation of it).
/// Anything it can't make sense of is [OpenState.unknown]: the planner keeps
/// such a place and says its hours are unclear.
library;

/// Whether a place is open at a moment.
enum OpenState {
  open,
  closed,

  /// There's text, but it couldn't be read.
  unknown,

  /// No opening hours at all (outdoor places, landmarks): treated as open.
  noHours,

  /// Several sets of hours (semester, semester break...) that disagree: open
  /// by one, closed by another. Nothing says which applies today, so the
  /// planner keeps the place (the preview shows all of its hours).
  varies,
}

/// The campus clock: Malaysia time (UTC+8, no daylight saving), whatever the
/// phone's own time zone is. Read its weekday/hour/minute fields only.
DateTime campusClock(DateTime instant) => instant.toUtc().add(const Duration(hours: 8));

class OpeningHours {
  const OpeningHours._({required this.text, required this.readable, required this.alwaysOpen, required this.byWeekday});

  /// The text as typed.
  final String text;

  /// False when there's text that couldn't be read.
  final bool readable;

  final bool alwaysOpen;

  /// Opening ranges per weekday (1 = Monday ... 7 = Sunday), in minutes
  /// after midnight; an end above 1440 runs past midnight.
  final Map<int, List<(int, int)>> byWeekday;

  static const _minutesPerDay = 24 * 60;

  /// Whether the place is open at [instant] (campus time is used).
  OpenState stateAt(DateTime instant) {
    if (text.trim().isEmpty) return OpenState.noHours;
    if (!readable) return OpenState.unknown;
    if (alwaysOpen) return OpenState.open;
    final t = campusClock(instant);
    final minute = t.hour * 60 + t.minute;
    for (final (start, end) in byWeekday[t.weekday] ?? const <(int, int)>[]) {
      if (minute >= start && minute < end) return OpenState.open;
    }
    // Yesterday's ranges that run past midnight.
    final yesterday = t.weekday == 1 ? 7 : t.weekday - 1;
    for (final (_, end) in byWeekday[yesterday] ?? const <(int, int)>[]) {
      if (end > _minutesPerDay && minute < end - _minutesPerDay) return OpenState.open;
    }
    return OpenState.closed;
  }

  /// The state of a place with several sets of hours: closed (or open) only
  /// when all of them say so.
  static OpenState stateOfAll(Iterable<String> texts, DateTime instant) {
    final states = {
      for (final t in texts)
        if (t.trim().isNotEmpty) parse(t).stateAt(instant),
    };
    if (states.isEmpty) return OpenState.noHours;
    if (states.length == 1) return states.single;
    return states.contains(OpenState.unknown) ? OpenState.unknown : OpenState.varies;
  }

  static final _cache = <String, OpeningHours>{};

  static OpeningHours parse(String text) => _cache.putIfAbsent(text, () => _parse(text));

  static OpeningHours _parse(String original) {
    OpeningHours unreadable() =>
        OpeningHours._(text: original, readable: false, alwaysOpen: false, byWeekday: const {});
    final text = _normalise(original);
    if (text.isEmpty) return OpeningHours._(text: original, readable: true, alwaysOpen: false, byWeekday: const {});

    final byWeekday = <int, List<(int, int)>>{};
    final explicitDays = <int>{};
    var anyDaySpec = false;
    var anyInfo = false;

    for (final segment in text.split(RegExp(r'[;\n|]+'))) {
      final s = segment.trim();
      if (s.isEmpty) continue;
      final ranges = <(int, int)>[];
      final firstTime = _timeRange.firstMatch(s);
      final allDay = _allDay.hasMatch(s);
      for (final m in _timeRange.allMatches(s)) {
        final range = _range(m);
        if (range == null) return unreadable();
        ranges.add(range);
      }
      if (allDay) ranges.add((0, _minutesPerDay));
      final closed = ranges.isEmpty && s.contains('closed');
      if (ranges.isEmpty && !closed) continue;

      // The days are named before the first time (or anywhere when closed).
      final dayText = firstTime != null ? s.substring(0, firstTime.start) : s;
      final days = _days(dayText);
      if (days == null) return unreadable();
      if (days.isNotEmpty) anyDaySpec = true;
      final applies = days.isEmpty ? {1, 2, 3, 4, 5, 6, 7} : days;
      anyInfo = true;
      for (final d in applies) {
        if (closed) {
          byWeekday[d] = [];
          explicitDays.add(d);
        } else {
          byWeekday.putIfAbsent(d, () => []).addAll(ranges);
          explicitDays.add(d);
        }
      }
    }

    if (!anyInfo) return unreadable();
    final always = !anyDaySpec &&
        byWeekday.length == 7 &&
        byWeekday.values.every((r) => r.any((x) => x.$1 == 0 && x.$2 >= _minutesPerDay));
    // A schedule that names days is closed on the days it leaves out.
    if (anyDaySpec) {
      for (var d = 1; d <= 7; d++) {
        if (!explicitDays.contains(d)) byWeekday[d] = [];
      }
    }
    return OpeningHours._(text: original, readable: true, alwaysOpen: always, byWeekday: byWeekday);
  }

  static String _normalise(String text) => text
      .toLowerCase()
      .replaceAll(RegExp(r'[–—−]'), '-')
      .replaceAll(RegExp(r'\s+to\s+'), ' - ')
      .replaceAll(RegExp(r'\s+until\s+'), ' - ')
      .replaceAll('a.m.', 'am')
      .replaceAll('p.m.', 'pm')
      .replaceAll('noon', '12:00 pm')
      .replaceAll('midnight', '12:00 am')
      .trim();

  static final _allDay = RegExp(r'24\s*(hours|hrs|h\b)|24/7|all day');

  static final _timeRange = RegExp(
    r'(\d{1,2})(?:[:.](\d{2}))?\s*(am|pm)?\s*-\s*(\d{1,2})(?:[:.](\d{2}))?\s*(am|pm)?',
  );

  /// Minutes after midnight for a matched range, or null when it's not a time.
  static (int, int)? _range(RegExpMatch m) {
    var startH = int.parse(m.group(1)!);
    final startM = int.tryParse(m.group(2) ?? '') ?? 0;
    var startAp = m.group(3);
    var endH = int.parse(m.group(4)!);
    final endM = int.tryParse(m.group(5) ?? '') ?? 0;
    final endAp = m.group(6);
    if (startH > 24 || endH > 24 || startM > 59 || endM > 59) return null;

    int to24(int h, String? ap) {
      if (ap == null) return h;
      if (ap == 'am') return h == 12 ? 0 : h;
      return h == 12 ? 12 : h + 12;
    }

    int start;
    int end;
    if (startAp == null && endAp != null) {
      // "8 - 5pm": the start takes the end's am/pm unless that puts it after the end.
      startAp = to24(startH, endAp) * 60 + startM <= to24(endH, endAp) * 60 + endM ? endAp : 'am';
    }
    if (startAp == null && endAp == null) {
      // 24-hour clock ("08:00 - 17:00"), or "8 - 5" meaning 8 am to 5 pm.
      start = startH * 60 + startM;
      end = endH * 60 + endM;
      if (end <= start && endH < 12 && startH < 12) end += 12 * 60;
    } else {
      start = to24(startH, startAp) * 60 + startM;
      end = to24(endH, endAp ?? startAp) * 60 + endM;
    }
    if (end == 0) end = _minutesPerDay; // "... - 12 am" = midnight
    if (end <= start) end += _minutesPerDay; // runs past midnight
    return (start, end);
  }

  static const _dayNames = {
    'mon': 1,
    'tue': 2,
    'wed': 3,
    'thu': 4,
    'fri': 5,
    'sat': 6,
    'sun': 7,
  };

  static final _dayWord = RegExp(r'\b(mon|tue|wed|thu|fri|sat|sun)[a-z]*\.?');

  /// The weekdays named in [text] ({} when it names none), or null when it
  /// names something unreadable.
  static Set<int>? _days(String text) {
    final t = text.replaceAll(RegExp(r'[,:&/]|\band\b'), ' ').trim();
    if (t.isEmpty) return {};
    if (RegExp(r'\b(daily|every\s*day|everyday|all\s*week|open)\b').hasMatch(t) && !_dayWord.hasMatch(t)) {
      return {};
    }
    final days = <int>{};
    if (RegExp(r'\bweekdays?\b').hasMatch(t)) days.addAll({1, 2, 3, 4, 5});
    if (RegExp(r'\bweekends?\b').hasMatch(t)) days.addAll({6, 7});
    // Ranges first ("mon - fri"), then single days.
    var rest = t;
    for (final m in RegExp(r'\b(mon|tue|wed|thu|fri|sat|sun)[a-z]*\.?\s*-\s*(mon|tue|wed|thu|fri|sat|sun)[a-z]*\.?').allMatches(t)) {
      final from = _dayNames[m.group(1)]!;
      final to = _dayNames[m.group(2)]!;
      var d = from;
      while (true) {
        days.add(d);
        if (d == to) break;
        d = d == 7 ? 1 : d + 1;
      }
      rest = rest.replaceFirst(m.group(0)!, ' ');
    }
    for (final m in _dayWord.allMatches(rest)) {
      days.add(_dayNames[m.group(1)]!);
    }
    if (days.isEmpty) {
      // Words that aren't days ("public holidays", "open", "hours") name no days;
      // anything else with letters is unreadable.
      final leftover = t.replaceAll(RegExp(r'\b(daily|every|day|open|hours?|closed|except|public|holidays?|only|from|on|is|are)\b'), ' ');
      return RegExp(r'[a-z]{3,}').hasMatch(leftover) ? null : {};
    }
    return days;
  }
}
