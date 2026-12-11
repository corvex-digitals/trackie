import 'package:flutter_test/flutter_test.dart';
import 'package:trackie/core/utils/local_date.dart';
import 'package:trackie/features/tasks/domain/quick_add_parser.dart';
import 'package:trackie/features/tasks/domain/recurrence.dart';
import 'package:trackie/features/tasks/domain/task_draft.dart';

void main() {
  // Tuesday 2026-11-03, 08:00.
  final today = LocalDate(2026, 11, 3);
  QuickAddResult parse(String s, {int now = 8 * 60}) =>
      QuickAddParser(today: today, nowMinute: now).parse(s);

  group('English', () {
    test('title, date and am/pm time', () {
      final r = parse('Gym tomorrow 7pm');
      expect(r.title, 'Gym');
      expect(r.date, LocalDate(2026, 11, 4));
      expect(r.dateGiven, isTrue);
      expect(r.startMinute, 19 * 60);
    });

    test('24-hour time with "at" and a duration', () {
      final r = parse('Team meeting at 14:30 for 45 min');
      expect(r.title, 'Team meeting');
      expect(r.startMinute, 14 * 60 + 30);
      expect(r.durationMin, 45);
      expect(r.date, today);
    });

    test('"at 3" means the afternoon, hours and decimals in durations', () {
      final r = parse('call mom at 3 for 1.5h');
      expect(r.title, 'call mom');
      expect(r.startMinute, 15 * 60);
      expect(r.durationMin, 90);
    });

    test('a past time without a date moves to tomorrow', () {
      final r = parse('Read 7am', now: 10 * 60);
      expect(r.date, LocalDate(2026, 11, 4));
      expect(r.dateGiven, isFalse);
    });

    test('weekday names: coming day, and "next" on the same weekday', () {
      expect(parse('Dentist friday').date, LocalDate(2026, 11, 6));
      expect(parse('Dentist tue').date, today);
      expect(parse('Dentist next tuesday').date, LocalDate(2026, 11, 10));
      expect(parse('Dentist friday').title, 'Dentist');
    });

    test('month dates roll to next year once past', () {
      expect(parse('Party dec 25').date, LocalDate(2026, 12, 25));
      expect(parse('Party 2nd of march').date, LocalDate(2027, 3, 2));
    });

    test('recurrence', () {
      expect(parse('Water plants every day').rule!.frequency, Frequency.daily);
      expect(parse('Run every other day').rule!.interval, 2);
      expect(parse('Standup weekdays 9am').rule!.byWeekdays, {1, 2, 3, 4, 5});
      final r = parse('Gym every mon, wed and fri at 6pm');
      expect(r.rule!.byWeekdays, {1, 3, 5});
      expect(r.title, 'Gym');
      expect(r.startMinute, 18 * 60);
      expect(parse('Rent monthly').rule!.frequency, Frequency.monthly);
    });

    test('priority markers', () {
      final r = parse('Pay bill ! tomorrow');
      expect(r.priority, Priority.high);
      expect(r.title, 'Pay bill');
      expect(parse('Pay bill urgent').priority, Priority.high);
    });

    test('tonight defaults to 20:00, noon to 12:00', () {
      expect(parse('Movie tonight').startMinute, 20 * 60);
      expect(parse('Lunch at noon').startMinute, 12 * 60);
    });

    test('text with nothing to parse is the whole title', () {
      final r = parse('Buy injera');
      expect(r.title, 'Buy injera');
      expect(r.startMinute, isNull);
      expect(r.rule, isNull);
      expect(r.date, today);
    });
  });

  group('Amharic', () {
    test('Ethiopian clock with a part of the day', () {
      final r = parse('ነገ ጠዋት 3 ሰዓት ጂም');
      expect(r.title, 'ጂም');
      expect(r.date, LocalDate(2026, 11, 4));
      expect(r.startMinute, 9 * 60);
    });

    test('evening hours and half past', () {
      expect(parse('እራት ማታ 2 ሰዓት').startMinute, 20 * 60);
      expect(parse('ስብሰባ 3 ሰዓት ተኩል').startMinute, 9 * 60 + 30);
      expect(parse('ስብሰባ ከቀኑ በ7:15 ሰዓት').startMinute, 13 * 60 + 15);
    });

    test('a time without a part of the day is read in daylight', () {
      expect(parse('ቡና በ11 ሰዓት').startMinute, 17 * 60);
      expect(parse('ቡና በ12 ሰዓት').startMinute, 6 * 60);
    });

    test('weekdays, including ማክሰኞ not read as ሰኞ', () {
      expect(parse('ስብሰባ ማክሰኞ').date, today);
      expect(parse('ስብሰባ በሰኞ').date, LocalDate(2026, 11, 9));
      expect(parse('ስብሰባ በሰኞ').title, 'ስብሰባ');
    });

    test('recurrence and duration', () {
      final r = parse('ጸሎት በየቀኑ ጠዋት 12 ሰዓት ለ30 ደቂቃ');
      expect(r.rule!.frequency, Frequency.daily);
      expect(r.startMinute, 6 * 60);
      expect(r.durationMin, 30);
      expect(r.title, 'ጸሎት');
      expect(parse('ሥራ በሥራ ቀናት').rule!.byWeekdays, {1, 2, 3, 4, 5});
      expect(parse('ገበያ በየቅዳሜው').rule!.byWeekdays, {6});
      expect(parse('ጥናት ለ1 ሰዓት').durationMin, 60);
    });

    test('Ethiopian calendar dates', () {
      // Tahsas 29, 2019 E.C. = 2027-01-07 (Genna).
      expect(parse('ገና ታኅሣሥ 29').date, LocalDate(2027, 1, 7));
      // 2019 E.C. is a leap year (6-day Pagume), so Meskel 2020 is Sept 28.
      expect(parse('Meskel Meskerem 17').date, LocalDate(2027, 9, 28));
    });

    test('day after tomorrow and urgency', () {
      final r = parse('ሪፖርት ከነገ ወዲያ አስቸኳይ');
      expect(r.date, LocalDate(2026, 11, 5));
      expect(r.priority, Priority.high);
      expect(r.title, 'ሪፖርት');
    });
  });
}
