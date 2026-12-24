import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:trackie/core/database/app_database.dart';
import 'package:trackie/core/utils/ethiopian_calendar.dart';
import 'package:trackie/core/utils/local_date.dart';
import 'package:trackie/features/goals/data/goals_repository.dart';
import 'package:trackie/features/goals/domain/period_key.dart';
import 'package:trackie/features/goals/domain/special_day_math.dart';

import '../../support/fake_notification_gateway.dart';

const zone = 'Africa/Addis_Ababa';

void main() {
  setUpAll(tzdata.initializeTimeZones);

  group('PeriodKeys', () {
    test('week keys align to ISO Monday', () {
      // 2026-12-24 is a Thursday; Monday of that week is 2026-12-21.
      expect(PeriodKeys.weekKey(LocalDate(2026, 12, 24)), '2026-12-21');
      expect(PeriodKeys.shiftWeek(LocalDate(2026, 12, 24), 1),
          LocalDate(2026, 12, 28));
    });

    test('month keys support Gregorian and Ethiopian calendars', () {
      final date = LocalDate(2026, 12, 24);
      expect(PeriodKeys.monthKey(date, ethiopian: false), '2026-12');
      final et = EthiopianDate.fromGregorian(date);
      expect(
        PeriodKeys.monthKey(date, ethiopian: true),
        'ET-${et.year.toString().padLeft(4, '0')}-${et.month.toString().padLeft(2, '0')}',
      );
      // Pagume (month 13) + 1 rolls to Meskerem (month 1) of the next year.
      final pagume = EthiopianDate(2018, 13, 1).toGregorian();
      final next = PeriodKeys.shiftMonth(pagume, 1, ethiopian: true);
      expect(EthiopianDate.fromGregorian(next), const EthiopianDate(2019, 1, 1));
    });
  });

  group('nextSpecialDayOccurrence', () {
    test('past Gregorian date rolls to next year with age', () {
      final next = nextSpecialDayOccurrence(
        ethiopian: false,
        month: 3,
        day: 10,
        startYear: 1995,
        today: LocalDate(2026, 12, 24),
      );
      expect(next.date, LocalDate(2027, 3, 10));
      expect(next.occurrenceYear, 2027);
      expect(next.yearsCount, 32);
    });

    test('Gregorian Feb 29 falls back to Feb 28 on non-leap years', () {
      final next = nextSpecialDayOccurrence(
        ethiopian: false,
        month: 2,
        day: 29,
        today: LocalDate(2026, 1, 1),
      );
      expect(next.date, LocalDate(2026, 2, 28));
    });

    test('Ethiopian Pagume 6 falls back to Pagume 5 on non-leap years', () {
      // 2018 EC is not a leap year (2018 % 4 == 2).
      final today = EthiopianDate(2018, 12, 1).toGregorian();
      final next = nextSpecialDayOccurrence(
        ethiopian: true,
        month: 13,
        day: 6,
        today: today,
      );
      expect(EthiopianDate.fromGregorian(next.date), const EthiopianDate(2018, 13, 5));
    });
  });

  group('GoalsRepository', () {
    late AppDatabase db;
    late FakeNotificationGateway notifications;
    late GoalsRepository repo;
    final now = DateTime.utc(2026, 12, 24, 6);
    late tz.Location location;

    setUp(() async {
      location = tz.getLocation(zone);
      db = AppDatabase(DatabaseConnection(NativeDatabase.memory(),
          closeStreamsSynchronously: true));
      notifications = FakeNotificationGateway();
      repo = GoalsRepository(db, notifications, clock: () => now);
      await db.into(db.users).insert(UsersCompanion.insert(timezone: zone));
    });

    tearDown(() => db.close());

    test('weekly goals toggle and sort unfinished before completed', () async {
      final key = PeriodKeys.weekKey(LocalDate(2026, 12, 24));
      final a = await repo.addGoal(
          period: GoalPeriod.week, periodKey: key, title: 'Read 50 pages');
      final b = await repo.addGoal(
          period: GoalPeriod.week, periodKey: key, title: 'Call family');
      await repo.toggleGoal(a);

      final list = await repo.watchGoals(GoalPeriod.week, key).first;
      expect(list.map((g) => g.id).toList(), [b.id, a.id]);
      expect(list.last.completedAt, isNotNull);

      await repo.deleteGoal(b.id);
      final afterDelete = await repo.watchGoals(GoalPeriod.week, key).first;
      expect(afterDelete.map((g) => g.id).toList(), [a.id]);
    });

    test('special days schedule on-day and advance notifications and cancel on delete',
        () async {
      final day = await repo.addSpecialDay(
        title: "Mom's birthday",
        kind: SpecialDayKind.birthday,
        ethiopian: false,
        month: 12,
        day: 30,
        startYear: 1970,
        remindDaysBefore: 3,
        remindMinute: 9 * 60,
        location: location,
      );

      expect(notifications.active, hasLength(2));
      expect(
        notifications.active.values.map((n) => n.payload).toSet(),
        {'$specialDayPayloadPrefix${day.id}'},
      );
      expect(
        notifications.active[specialDayNotificationId(day.id, slot: 0)]?.body,
        'Turns 56',
      );
      expect(
        notifications.active[specialDayNotificationId(day.id, slot: 1)]?.body,
        'In 3 days · Turns 56',
      );

      await repo.deleteSpecialDay(day.id);
      expect(notifications.active, isEmpty);
    });
  });
}
