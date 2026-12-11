import '../../../core/utils/ethiopian_calendar.dart';
import '../../../core/utils/local_date.dart';
import 'computus.dart';
import 'hijri.dart';

/// Calendar layers the user can show alongside their tasks.
enum CalendarLayer {
  /// Ethiopian public holidays (civic, Orthodox and Muslim).
  holidays,

  /// Orthodox fasts (Wednesdays and Fridays, Lent, …) and church feasts.
  orthodox,

  /// Ramadan and other Islamic days.
  islamic,

  /// The five daily prayer times.
  prayer;

  static Set<CalendarLayer> parse(String? csv) => {
        for (final name in (csv ?? '').split(','))
          for (final l in values)
            if (l.name == name.trim()) l,
      };

  static String format(Set<CalendarLayer> layers) =>
      [for (final l in values) if (layers.contains(l)) l.name].join(',');
}

enum ObservanceKind { holiday, feast, fast }

/// Something that happens on a date: a holiday, a feast or a fasting day.
class Observance {
  const Observance(this.id, this.kind, {this.dayNumber, this.approximate = false});

  /// Stable key, also used to look up its name (`observanceName`).
  final String id;
  final ObservanceKind kind;

  /// Day of a multi-day period, e.g. day 5 of Ramadan or of Lent.
  final int? dayNumber;

  /// Islamic dates come from the arithmetic calendar; the real date depends
  /// on the moon sighting and can differ by a day.
  final bool approximate;

  @override
  bool operator ==(Object other) =>
      other is Observance && other.id == id && other.dayNumber == dayNumber;

  @override
  int get hashCode => Object.hash(id, dayNumber);

  @override
  String toString() => 'Observance($id${dayNumber == null ? '' : ' #$dayNumber'})';
}

/// The observances on [date] for the chosen [layers], holidays first.
List<Observance> observancesOn(LocalDate date, Set<CalendarLayer> layers) {
  if (layers.isEmpty) return const [];
  final et = EthiopianDate.fromGregorian(date);
  final hijri = HijriDate.fromGregorian(date);
  final sinceFasika = date.epochDay - fasika(date.year).epochDay;
  bool isEt(int month, int day) => et.month == month && et.day == day;
  bool hj(int month, int day) => hijri.month == month && hijri.day == day;

  final orthodoxHolidays = <Observance>[
    if (date.month == 1 && date.day == 7) const Observance('genna', ObservanceKind.holiday),
    if (isEt(5, 11)) const Observance('timket', ObservanceKind.holiday),
    if (isEt(1, 17)) const Observance('meskel', ObservanceKind.holiday),
    if (sinceFasika == -2) const Observance('siklet', ObservanceKind.holiday),
    if (sinceFasika == 0) const Observance('fasika', ObservanceKind.holiday),
  ];
  final muslimHolidays = <Observance>[
    if (hj(10, 1)) const Observance('eidFitr', ObservanceKind.holiday, approximate: true),
    if (hj(12, 10)) const Observance('eidAdha', ObservanceKind.holiday, approximate: true),
    if (hj(3, 12)) const Observance('mawlid', ObservanceKind.holiday, approximate: true),
  ];

  final result = <Observance>{};

  if (layers.contains(CalendarLayer.holidays)) {
    result.addAll([
      if (isEt(1, 1)) const Observance('enkutatash', ObservanceKind.holiday),
      if (isEt(6, 23)) const Observance('adwa', ObservanceKind.holiday),
      if (date.month == 5 && date.day == 1) const Observance('labour', ObservanceKind.holiday),
      if (isEt(8, 27)) const Observance('patriots', ObservanceKind.holiday),
      if (isEt(9, 20)) const Observance('derg', ObservanceKind.holiday),
      ...orthodoxHolidays,
      ...muslimHolidays,
    ]);
  }

  if (layers.contains(CalendarLayer.orthodox)) {
    result.addAll(orthodoxHolidays);
    result.addAll([
      if (sinceFasika == -28) const Observance('debreZeit', ObservanceKind.feast),
      if (sinceFasika == -7) const Observance('hosanna', ObservanceKind.feast),
      if (sinceFasika == 39) const Observance('erget', ObservanceKind.feast),
      if (sinceFasika == 49) const Observance('peraklitos', ObservanceKind.feast),
      if (isEt(12, 13)) const Observance('buhe', ObservanceKind.feast),
      if (isEt(12, 16)) const Observance('filsetaFeast', ObservanceKind.feast),
    ]);
    final fast = _orthodoxFast(date, et, sinceFasika);
    if (fast != null) result.add(fast);
  }

  if (layers.contains(CalendarLayer.islamic)) {
    result.addAll(muslimHolidays);
    result.addAll([
      if (hijri.month == 9)
        Observance('ramadan', ObservanceKind.fast,
            dayNumber: hijri.day, approximate: true),
      if (hj(1, 1)) const Observance('hijriNewYear', ObservanceKind.feast, approximate: true),
      if (hj(1, 10)) const Observance('ashura', ObservanceKind.feast, approximate: true),
      if (hj(12, 9)) const Observance('arafah', ObservanceKind.fast, approximate: true),
    ]);
  }

  return result.toList()..sort((a, b) => a.kind.index.compareTo(b.kind.index));
}

/// The Orthodox fast on [date], if any. Only one is reported per day: a
/// fasting season takes precedence over the weekly Wednesday/Friday fast.
Observance? _orthodoxFast(LocalDate date, EthiopianDate et, int sinceFasika) {
  // Fast of Nineveh: Monday–Wednesday, two weeks before Lent.
  if (sinceFasika >= -69 && sinceFasika <= -67) {
    return Observance('nenewe', ObservanceKind.fast, dayNumber: sinceFasika + 70);
  }
  // Abiy Tsom (Great Lent): the 55 days before Fasika.
  if (sinceFasika >= -55 && sinceFasika <= -1) {
    return Observance('abiyTsom', ObservanceKind.fast, dayNumber: sinceFasika + 56);
  }
  // Fast of the Apostles: from the day after Pentecost to Hamle 4.
  // Hamle 5 in July of the same Gregorian year as Fasika.
  final julyYear = EthiopianDate.fromGregorian(LocalDate(date.year, 7, 1)).year;
  final hamle5 = EthiopianDate(julyYear, 11, 5).toGregorian();
  if (sinceFasika >= 50 && date.isBefore(hamle5)) {
    return Observance('hawaryat', ObservanceKind.fast, dayNumber: sinceFasika - 49);
  }
  // Filseta: Nehase 1–15.
  if (et.month == 12 && et.day <= 15) {
    return Observance('filseta', ObservanceKind.fast, dayNumber: et.day);
  }
  // Advent (Tsome Nebiyat): Hidar 15 – the eve of Genna.
  final isGenna = date.month == 1 && date.day == 7;
  final beforeGenna = !(date.month == 1 && date.day >= 7);
  if ((et.month == 3 && et.day >= 15) || (et.month == 4 && beforeGenna)) {
    return const Observance('nebiyat', ObservanceKind.fast);
  }
  // Gahad: the eve of Timket.
  if (et.month == 5 && et.day == 10) {
    return const Observance('gahad', ObservanceKind.fast);
  }
  // Wednesdays and Fridays, except in the 50 days after Fasika and on Genna
  // or Timket.
  final isTimket = et.month == 5 && et.day == 11;
  if ((date.weekday == 3 || date.weekday == 5) &&
      !(sinceFasika >= 0 && sinceFasika <= 49) &&
      !isGenna &&
      !isTimket) {
    return const Observance('wedFri', ObservanceKind.fast);
  }
  return null;
}
