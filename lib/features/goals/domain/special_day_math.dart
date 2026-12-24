import '../../../core/utils/ethiopian_calendar.dart';
import '../../../core/utils/local_date.dart';

/// Category of a yearly special-day reminder.
enum SpecialDayKind {
  birthday,
  anniversary,
  other;

  static SpecialDayKind parse(String raw) => switch (raw) {
        'birthday' => SpecialDayKind.birthday,
        'anniversary' => SpecialDayKind.anniversary,
        _ => SpecialDayKind.other,
      };
}

/// Resolved upcoming occurrence for a yearly reminder.
class NextSpecialDay {
  const NextSpecialDay({
    required this.date,
    required this.daysUntil,
    required this.occurrenceYear,
    required this.yearsCount,
  });

  /// Gregorian date of the next occurrence (always `>= today`).
  final LocalDate date;

  /// Whole calendar days from `today` (0 = today, 1 = tomorrow, ...).
  final int daysUntil;

  /// Year of this occurrence in the special day's own calendar.
  final int occurrenceYear;

  /// Age or anniversary count when `startYear` is provided and `<= occurrenceYear`.
  final int? yearsCount;
}

/// Computes the next occurrence on or after [today] for a yearly special day.
///
/// Handles leap days safely:
/// - Gregorian Feb 29 falls on Feb 28 in non-leap years.
/// - Ethiopian Pagume 6 falls on Pagume 5 in non-leap years.
NextSpecialDay nextSpecialDayOccurrence({
  required bool ethiopian,
  required int month,
  required int day,
  int? startYear,
  required LocalDate today,
}) {
  if (ethiopian) {
    final todayEt = EthiopianDate.fromGregorian(today);
    LocalDate resolve(int y) {
      final safeMonth = month.clamp(1, 13);
      final safeDay = day.clamp(1, EthiopianDate.daysInMonth(y, safeMonth));
      return EthiopianDate(y, safeMonth, safeDay).toGregorian();
    }

    var occYear = todayEt.year;
    var occ = resolve(occYear);
    if (occ.isBefore(today)) {
      occYear++;
      occ = resolve(occYear);
    }
    return NextSpecialDay(
      date: occ,
      daysUntil: today.daysUntil(occ),
      occurrenceYear: occYear,
      yearsCount:
          startYear != null && startYear <= occYear ? occYear - startYear : null,
    );
  }

  LocalDate resolve(int y) {
    final safeMonth = month.clamp(1, 12);
    final lastDay = DateTime.utc(y, safeMonth + 1, 0).day;
    return LocalDate(y, safeMonth, day.clamp(1, lastDay));
  }

  var occYear = today.year;
  var occ = resolve(occYear);
  if (occ.isBefore(today)) {
    occYear++;
    occ = resolve(occYear);
  }
  return NextSpecialDay(
    date: occ,
    daysUntil: today.daysUntil(occ),
    occurrenceYear: occYear,
    yearsCount:
        startYear != null && startYear <= occYear ? occYear - startYear : null,
  );
}

/// Deterministic positive OS notification id in `900000..999999` for a
/// special day's notification slot (`slot` = 0 for the day itself, 1 for
/// advance notice). Kept well outside [ReminderScheduler]'s sequential ids.
int specialDayNotificationId(String specialDayId, {int slot = 0}) {
  var hash = 0x811c9dc5;
  for (var i = 0; i < specialDayId.length; i++) {
    hash ^= specialDayId.codeUnitAt(i);
    hash = (hash * 0x01000193) & 0x7fffffff;
  }
  return 900000 + ((hash + slot * 50000) % 99000);
}

/// Notification payload prefix so taps open the Special Days tab.
const specialDayPayloadPrefix = 'special:';
