import '../../../core/utils/local_date.dart';

/// A date in the tabular (arithmetic) Islamic calendar.
///
/// Real month starts depend on sighting the new moon and can differ from
/// this by a day or so, so dates shown from it are marked approximate.
class HijriDate {
  const HijriDate(this.year, this.month, this.day);

  final int year;
  final int month; // 1..12 (9 = Ramadan)
  final int day;

  /// JDN of 1 Muharram 1 AH (16 July 622, Julian calendar).
  static const _epoch = 1948440;

  static int _toJdn(int y, int m, int d) =>
      d +
      (29.5 * (m - 1)).ceil() +
      (y - 1) * 354 +
      (3 + 11 * y) ~/ 30 +
      _epoch -
      1;

  factory HijriDate.fromGregorian(LocalDate date) {
    final jdn = date.julianDay;
    final y = (30 * (jdn - _epoch) + 10646) ~/ 10631;
    final m = ((jdn - (29 + _toJdn(y, 1, 1))) / 29.5).ceil() + 1;
    final month = m.clamp(1, 12);
    final day = jdn - _toJdn(y, month, 1) + 1;
    return HijriDate(y, month, day);
  }

  LocalDate toGregorian() =>
      LocalDate(1970, 1, 1).addDays(_toJdn(year, month, day) - 2440588);

  @override
  bool operator ==(Object other) =>
      other is HijriDate &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() => 'HijriDate($year-$month-$day)';
}
