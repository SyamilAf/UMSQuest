import 'package:flutter_test/flutter_test.dart';
import 'package:umsquest_app/services/opening_hours.dart';

/// An instant given in campus time (Malaysia, UTC+8).
/// 7 December 2026 is a Monday.
DateTime campus(int day, int hour, [int minute = 0]) =>
    DateTime.utc(2026, 12, day, hour, minute).subtract(const Duration(hours: 8));

OpenState at(String hours, int day, int hour, [int minute = 0]) => OpeningHours.parse(hours).stateAt(campus(day, hour, minute));

void main() {
  test('campus clock is Malaysia time whatever the phone zone', () {
    final t = campusClock(DateTime.utc(2026, 12, 7, 1)); // 01:00 UTC
    expect((t.weekday, t.hour), (DateTime.monday, 9));
  });

  test('the portal presets', () {
    expect(at('Open 24 hours', 13, 3), OpenState.open);
    expect(at('Daily, 8:00 AM – 5:00 PM', 7, 9), OpenState.open);
    expect(at('Daily, 8:00 AM – 5:00 PM', 13, 7, 59), OpenState.closed);
    expect(at('Daily, 8:00 AM – 5:00 PM', 7, 17), OpenState.closed);
    expect(at('Mon – Fri, 8:00 AM – 5:00 PM', 11, 16, 59), OpenState.open); // Friday
    expect(at('Mon – Fri, 8:00 AM – 5:00 PM', 12, 10), OpenState.closed); // Saturday
  });

  test('split days, lunch breaks and closed days', () {
    const hours = 'Mon – Thu 8am – 1pm, 2pm – 5pm; Fri 8am – 12pm; Sat, Sun: Closed';
    expect(at(hours, 7, 13, 30), OpenState.closed); // lunch
    expect(at(hours, 7, 14, 30), OpenState.open);
    expect(at(hours, 11, 12, 30), OpenState.closed); // Friday afternoon
    expect(at(hours, 13, 10), OpenState.closed); // Sunday
  });

  test('am/pm shorthand, 24-hour clock and overnight', () {
    expect(at('8 - 5pm', 8, 8, 30), OpenState.open);
    expect(at('8 - 5pm', 8, 18), OpenState.closed);
    expect(at('Weekdays 08:00-17:00', 9, 16), OpenState.open);
    expect(at('Weekdays 08:00-17:00', 12, 16), OpenState.closed);
    expect(at('Daily 10 PM – 2 AM', 8, 1), OpenState.open); // Monday night, after midnight
    expect(at('Daily 10 PM – 2 AM', 8, 3), OpenState.closed);
  });

  test('no hours vs unreadable hours', () {
    expect(at('', 7, 3), OpenState.noHours);
    expect(at('Ask the guard at the gate', 7, 10), OpenState.unknown);
  });

  test('several sets of hours: open or closed only when they all agree', () {
    const semester = 'Mon – Fri, 8:00 AM – 10:00 PM';
    const semesterBreak = 'Mon – Fri, 9:00 AM – 4:00 PM';
    OpenState all(List<String> hours, int day, int hour) => OpeningHours.stateOfAll(hours, campus(day, hour));
    expect(all([semester, semesterBreak], 7, 10), OpenState.open);
    expect(all([semester, semesterBreak], 7, 20), OpenState.varies);
    expect(all([semester, semesterBreak], 7, 23), OpenState.closed);
    expect(all([semester, semesterBreak, 'Closed'], 7, 10), OpenState.varies); // public holidays
    expect(all([semester, 'Ask the guard'], 7, 10), OpenState.unknown);
    expect(all([semester], 7, 10), OpenState.open);
    expect(all(['', ''], 7, 10), OpenState.noHours);
  });
}
