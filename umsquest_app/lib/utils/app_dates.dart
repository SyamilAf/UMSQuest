import '../models/localized_text.dart';

/// Month and weekday names and clock times in the app's language, for the
/// dates the app writes out itself ("5 Jun 2026", "Mon", "5:00 PM").
class AppDates {
  AppDates._();

  static const _monthsShortEn = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  static const _monthsShortMs = ['Jan', 'Feb', 'Mac', 'Apr', 'Mei', 'Jun', 'Jul', 'Ogo', 'Sep', 'Okt', 'Nov', 'Dis'];
  static const _monthsEn = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
  static const _monthsMs = ['Januari', 'Februari', 'Mac', 'April', 'Mei', 'Jun', 'Julai', 'Ogos', 'September', 'Oktober', 'November', 'Disember'];
  static const _weekdaysShortEn = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _weekdaysShortMs = ['Isn', 'Sel', 'Rab', 'Kha', 'Jum', 'Sab', 'Ahd'];

  /// [month] 1–12: "Jan" / "Jan", "Aug" / "Ogo".
  static String monthShort(int month) => (AppLanguage.isMalay ? _monthsShortMs : _monthsShortEn)[month - 1];

  /// [month] 1–12: "August" / "Ogos".
  static String monthLong(int month) => (AppLanguage.isMalay ? _monthsMs : _monthsEn)[month - 1];

  /// [weekday] as DateTime.weekday (1 = Monday): "Mon" / "Isn".
  static String weekdayShort(int weekday) => (AppLanguage.isMalay ? _weekdaysShortMs : _weekdaysShortEn)[weekday - 1];

  /// "5 Jun 2026" / "5 Jun 2026", "5 Aug 2026" / "5 Ogo 2026".
  static String dayMonthYear(DateTime date) => '${date.day} ${monthShort(date.month)} ${date.year}';

  /// "5 August 2026" / "5 Ogos 2026".
  static String dayMonthYearLong(DateTime date) => '${date.day} ${monthLong(date.month)} ${date.year}';

  /// "5:00 PM" / "5:00 PTG" (PG = pagi, PTG = petang, as Malaysian
  /// clocks write it).
  static String clock(int hour, int minute) {
    final h = hour % 12 == 0 ? 12 : hour % 12;
    final suffix = hour < 12 ? tr('AM', 'PG') : tr('PM', 'PTG');
    return '$h:${minute.toString().padLeft(2, '0')} $suffix';
  }
}
