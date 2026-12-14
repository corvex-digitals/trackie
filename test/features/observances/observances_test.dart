import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:trackie/core/utils/local_date.dart';
import 'package:trackie/features/observances/domain/cities.dart';
import 'package:trackie/features/observances/domain/computus.dart';
import 'package:trackie/features/observances/domain/hijri.dart';
import 'package:trackie/features/observances/domain/observances.dart';
import 'package:trackie/features/observances/domain/prayer_times.dart';

void main() {
  setUpAll(tzdata.initializeTimeZones);

  test('Fasika matches published Ethiopian Orthodox Easter dates', () {
    expect(fasika(2023), LocalDate(2023, 4, 16));
    expect(fasika(2024), LocalDate(2024, 5, 5));
    expect(fasika(2025), LocalDate(2025, 4, 20));
    expect(fasika(2026), LocalDate(2026, 4, 12));
    expect(fasika(2027), LocalDate(2027, 5, 2));
  });

  group('Hijri (arithmetic)', () {
    void near(LocalDate actual, LocalDate expected) => expect(
        (actual.epochDay - expected.epochDay).abs(), lessThanOrEqualTo(1),
        reason: '$actual vs $expected');

    test('Ramadan and Eid dates within a day of the announced ones', () {
      near(const HijriDate(1447, 9, 1).toGregorian(), LocalDate(2026, 2, 18));
      near(const HijriDate(1446, 10, 1).toGregorian(), LocalDate(2025, 3, 30));
      near(const HijriDate(1446, 12, 10).toGregorian(), LocalDate(2025, 6, 6));
    });

    test('round-trips', () {
      for (var d = LocalDate(2024, 1, 1);
          d.isBefore(LocalDate(2028, 1, 1));
          d = d.addDays(17)) {
        expect(HijriDate.fromGregorian(d).toGregorian(), d);
      }
    });
  });

  group('observances', () {
    List<String> ids(LocalDate d, Set<CalendarLayer> layers) =>
        observancesOn(d, layers).map((o) => o.id).toList();
    const all = {CalendarLayer.holidays, CalendarLayer.orthodox, CalendarLayer.islamic};

    test('public holidays', () {
      const h = {CalendarLayer.holidays};
      expect(ids(LocalDate(2026, 9, 11), h), ['enkutatash']);
      expect(ids(LocalDate(2026, 9, 27), h), ['meskel']);
      expect(ids(LocalDate(2027, 1, 7), h), ['genna']);
      expect(ids(LocalDate(2026, 1, 19), h), ['timket']);
      expect(ids(LocalDate(2026, 3, 2), h), ['adwa']);
      expect(ids(LocalDate(2026, 4, 10), h), ['siklet']);
      expect(ids(LocalDate(2026, 4, 12), h), ['fasika']);
      expect(ids(LocalDate(2026, 5, 28), h), ['derg']);
    });

    test('Lent, the Wednesday/Friday fast and the fast-free 50 days', () {
      const o = {CalendarLayer.orthodox};
      final lentDay1 = observancesOn(LocalDate(2026, 2, 16), o).single;
      expect(lentDay1.id, 'abiyTsom');
      expect(lentDay1.dayNumber, 1);
      expect(ids(LocalDate(2026, 4, 11), o), ['abiyTsom']);
      expect(ids(LocalDate(2026, 4, 15), o), isEmpty); // Wednesday after Fasika
      expect(ids(LocalDate(2026, 11, 4), o), ['wedFri']);
      expect(ids(LocalDate(2026, 11, 3), o), isEmpty); // Tuesday
      expect(ids(LocalDate(2026, 11, 25), o), ['nebiyat']);
      expect(ids(LocalDate(2026, 6, 1), o), ['hawaryat']);
      expect(ids(LocalDate(2026, 7, 12), o), isEmpty); // Hamle 5, a Sunday
      expect(ids(LocalDate(2026, 8, 7), o), ['filseta']);
      // Genna on a Wednesday or Friday is not a fasting day.
      expect(ids(LocalDate(2028, 1, 7), o), ['genna']);
    });

    test('Ramadan days are numbered and marked approximate', () {
      final r = observancesOn(const HijriDate(1447, 9, 5).toGregorian(),
              {CalendarLayer.islamic})
          .firstWhere((o) => o.id == 'ramadan');
      expect(r.dayNumber, 5);
      expect(r.approximate, isTrue);
    });

    test('a holiday in two layers is listed once', () {
      expect(ids(LocalDate(2026, 4, 12), all), ['fasika']);
    });

    test('layers round-trip through the stored text', () {
      expect(CalendarLayer.parse(CalendarLayer.format(all)), all);
      expect(CalendarLayer.parse(''), isEmpty);
      expect(CalendarLayer.parse('prayer,bogus'), {CalendarLayer.prayer});
    });
  });

  test('prayer times in Addis Ababa are in order and plausible', () {
    final addis = prayerCityById('addis_ababa')!;
    final location = tz.getLocation('Africa/Addis_Ababa');
    for (final date in [LocalDate(2026, 3, 21), LocalDate(2026, 7, 1), LocalDate(2026, 12, 21)]) {
      final t = PrayerTimes.calculate(date,
          latitude: addis.latitude, longitude: addis.longitude).times;
      final local = {
        for (final e in t.entries) e.key: tz.TZDateTime.from(e.value, location),
      };
      final order = Prayer.values.map((p) => t[p]!).toList();
      for (var i = 1; i < order.length; i++) {
        expect(order[i].isAfter(order[i - 1]), isTrue);
      }
      double hours(Prayer p) => local[p]!.hour + local[p]!.minute / 60;
      expect(hours(Prayer.dhuhr), inInclusiveRange(12.1, 12.6), reason: '$date dhuhr');
      expect(hours(Prayer.fajr), inInclusiveRange(4.7, 5.5), reason: '$date fajr');
      expect(hours(Prayer.sunrise), inInclusiveRange(5.9, 6.6), reason: '$date sunrise');
      expect(hours(Prayer.maghrib), inInclusiveRange(18.0, 18.9), reason: '$date maghrib');
      expect(local[Prayer.dhuhr]!.day, date.day);
    }
  });
}
