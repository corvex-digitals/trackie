import '../../../core/utils/ethiopian_calendar.dart';
import '../../../core/utils/local_date.dart';

/// Whether a goal belongs to a week or a month.
enum GoalPeriod {
  week,
  month;

  static GoalPeriod parse(String raw) =>
      raw == 'month' ? GoalPeriod.month : GoalPeriod.week;
}

/// Canonical period key helpers for weekly and monthly goals.
abstract final class PeriodKeys {
  /// ISO Monday date `YYYY-MM-DD` for the week containing [date].
  static String weekKey(LocalDate date) => date.startOfWeek.toIso();

  /// Month key for the month containing [date].
  /// Gregorian: `YYYY-MM`. Ethiopian: `ET-YYYY-MM`.
  static String monthKey(LocalDate date, {required bool ethiopian}) {
    if (ethiopian) {
      final et = EthiopianDate.fromGregorian(date);
      return 'ET-${et.year.toString().padLeft(4, '0')}-${et.month.toString().padLeft(2, '0')}';
    }
    return '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}';
  }

  /// Shifts a week anchor date by [step] weeks.
  static LocalDate shiftWeek(LocalDate anchor, int step) =>
      anchor.startOfWeek.addDays(7 * step);

  /// Shifts a month anchor date by [step] whole months in the active calendar.
  static LocalDate shiftMonth(LocalDate anchor, int step,
      {required bool ethiopian}) {
    if (!ethiopian) {
      final target = DateTime.utc(anchor.year, anchor.month + step, 1);
      return LocalDate(target.year, target.month, 1);
    }
    final et = EthiopianDate.fromGregorian(anchor);
    // Ethiopian calendar has 13 months per year (Pagume is month 13).
    final zeroBased = et.year * 13 + (et.month - 1) + step;
    final year = zeroBased ~/ 13;
    final month = (zeroBased % 13) + 1;
    return EthiopianDate(year, month, 1).toGregorian();
  }

  /// Inclusive `(start, end)` Gregorian dates for the week of [anchor].
  static (LocalDate, LocalDate) weekRange(LocalDate anchor) {
    final start = anchor.startOfWeek;
    return (start, start.addDays(6));
  }
}
