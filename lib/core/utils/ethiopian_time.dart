/// Part of the day in the Ethiopian way of telling time.
///
/// The Ethiopian clock counts hours from sunrise (6:00) and sunset (18:00),
/// so 7:00 is "1 o'clock in the morning" and 19:00 is "1 o'clock in the
/// evening". Spoken time names the part of the day, e.g. "ጠዋት 3 ሰዓት"
/// for 9:00.
enum EthiopianPeriod {
  /// 0:00–5:59 (ሌሊት), Ethiopian hours 6–11.
  night,

  /// 6:00–11:59 (ጠዋት), Ethiopian hours 12, 1–5.
  morning,

  /// 12:00–17:59 (ከሰዓት), Ethiopian hours 6–11.
  afternoon,

  /// 18:00–23:59 (ምሽት), Ethiopian hours 12, 1–5.
  evening;

  /// Day-half periods (6:00–17:59) count from sunrise; the others from
  /// sunset.
  bool get isDaylight => this == morning || this == afternoon;

  static EthiopianPeriod ofHour(int hour24) => switch (hour24) {
        < 6 => night,
        < 12 => morning,
        < 18 => afternoon,
        _ => evening,
      };

  String label({required bool amharic}) => amharic
      ? const ['ሌሊት', 'ጠዋት', 'ከሰዓት', 'ምሽት'][index]
      : const ['night', 'morning', 'afternoon', 'evening'][index];
}

/// A time of day on the Ethiopian clock.
class EthiopianTime {
  const EthiopianTime(this.hour, this.minute, this.period)
      : assert(hour >= 1 && hour <= 12),
        assert(minute >= 0 && minute < 60);

  /// 1..12, where 12 is sunrise (6:00) or sunset (18:00).
  final int hour;
  final int minute;
  final EthiopianPeriod period;

  /// From minutes since local midnight (0..1439).
  factory EthiopianTime.fromMinuteOfDay(int minuteOfDay) {
    final h24 = (minuteOfDay ~/ 60) % 24;
    final h = (h24 + 6) % 12;
    return EthiopianTime(
        h == 0 ? 12 : h, minuteOfDay % 60, EthiopianPeriod.ofHour(h24));
  }

  /// Minutes since local midnight.
  int toMinuteOfDay() =>
      hour24(hour, daylight: period.isDaylight) * 60 + minute;

  /// The 24-hour clock hour for Ethiopian [hour] (1..12) in the daylight half
  /// (6:00–17:59) or the dark half (18:00–5:59) of the day.
  static int hour24(int hour, {required bool daylight}) {
    final fromBase = hour % 12; // 12 → 0
    return daylight ? fromBase + 6 : (fromBase + 18) % 24;
  }

  /// "ጠዋት 3:00" in Amharic, "3:00 morning" in English.
  String format({required bool amharic}) {
    final clock = '$hour:${minute.toString().padLeft(2, '0')}';
    final part = period.label(amharic: amharic);
    return amharic ? '$part $clock' : '$clock $part';
  }

  @override
  bool operator ==(Object other) =>
      other is EthiopianTime &&
      other.hour == hour &&
      other.minute == minute &&
      other.period == period;

  @override
  int get hashCode => Object.hash(hour, minute, period);

  @override
  String toString() => 'EthiopianTime($hour:$minute ${period.name})';
}
