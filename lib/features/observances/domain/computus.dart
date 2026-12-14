import '../../../core/utils/local_date.dart';

/// Ethiopian Orthodox Easter (Fasika) in Gregorian year [year].
///
/// The Ethiopian Bahire Hasab gives the same date as the Julian-calendar
/// computus used by the other Orthodox churches (Meeus' algorithm), which is
/// then converted from the Julian to the Gregorian calendar.
LocalDate fasika(int year) {
  final a = year % 4;
  final b = year % 7;
  final c = year % 19;
  final d = (19 * c + 15) % 30;
  final e = (2 * a + 4 * b - d + 34) % 7;
  final month = (d + e + 114) ~/ 31;
  final day = (d + e + 114) % 31 + 1;
  return _fromJulianCalendar(year, month, day);
}

/// A date of the Julian calendar as a (Gregorian) [LocalDate].
LocalDate _fromJulianCalendar(int y, int m, int d) {
  final jdn = 367 * y -
      (7 * (y + 5001 + (m - 9) ~/ 7)) ~/ 4 +
      (275 * m) ~/ 9 +
      d +
      1729777;
  return LocalDate(1970, 1, 1).addDays(jdn - 2440588);
}
