import 'package:flutter_test/flutter_test.dart';
import 'package:trackie/core/database/app_database.dart';
import 'package:trackie/core/utils/calendar_month.dart';
import 'package:trackie/core/utils/ethiopian_calendar.dart';
import 'package:trackie/core/utils/local_date.dart';
import 'package:trackie/features/insights/domain/insights.dart';
import 'package:trackie/features/insights/domain/monthly_achievements.dart';
import 'package:trackie/features/tasks/domain/scheduling.dart';

void main() {
  test('isEndOfMonthWindow matches last two days in Gregorian and Ethiopian', () {
    expect(isEndOfMonthWindow(LocalDate(2026, 12, 29), ethiopian: false), isFalse);
    expect(isEndOfMonthWindow(LocalDate(2026, 12, 30), ethiopian: false), isTrue);
    expect(isEndOfMonthWindow(LocalDate(2026, 12, 31), ethiopian: false), isTrue);

    final day28 = EthiopianDate(2019, 1, 28).toGregorian();
    final day29 = EthiopianDate(2019, 1, 29).toGregorian();
    final day30 = EthiopianDate(2019, 1, 30).toGregorian();
    expect(isEndOfMonthWindow(day28, ethiopian: true), isFalse);
    expect(isEndOfMonthWindow(day29, ethiopian: true), isTrue);
    expect(isEndOfMonthWindow(day30, ethiopian: true), isTrue);
  });

  test('computeMonthlyAchievement summarizes records, goals, and badges', () {
    final month = CalendarMonth.containing(LocalDate(2026, 12, 15), ethiopian: false);
    final now = DateTime.utc(2026, 12, 15);
    final records = [
      for (var d = 1; d <= 10; d++)
        InsightRecord(
          date: LocalDate(2026, 12, d),
          status: OccurrenceStatus.done,
          taskId: 't1',
          taskTitle: 'Deep work',
          categoryId: 'cat-1',
          categoryName: 'Study',
          categoryColor: 0xFF3D7BE0,
          minutes: 60,
        ),
      InsightRecord(
        date: LocalDate(2026, 12, 11),
        status: OccurrenceStatus.missed,
        taskId: 't1',
        taskTitle: 'Deep work',
      ),
      // Outside the month — ignored.
      InsightRecord(
        date: LocalDate(2026, 11, 30),
        status: OccurrenceStatus.done,
        taskId: 't1',
        taskTitle: 'Old',
        minutes: 120,
      ),
    ];
    final goals = [
      PeriodGoal(
        id: 'g1',
        createdAt: now,
        updatedAt: now,
        userId: 'u1',
        title: 'Finish course',
        period: 'month',
        periodKey: '2026-12',
        completedAt: now,
      ),
    ];

    final a = computeMonthlyAchievement(
      month: month,
      records: records,
      goals: goals,
    );
    expect(a.done, 10);
    expect(a.missed, 1);
    expect(a.activeDays, 10);
    expect(a.bestStreak, 10);
    expect(a.totalMinutes, 600);
    expect(a.topCategoryName, 'Study');
    expect((a.goalsDone, a.goalsTotal), (1, 1));
    expect(
      a.badges,
      containsAll([
        MonthlyBadge.highCompletion,
        MonthlyBadge.streakBuilder,
        MonthlyBadge.goalCrusher,
        MonthlyBadge.deepFocus,
        MonthlyBadge.consistent,
      ]),
    );
  });
}
