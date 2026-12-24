import 'package:flutter_test/flutter_test.dart';
import 'package:trackie/core/utils/local_date.dart';
import 'package:trackie/features/insights/domain/insights.dart';
import 'package:trackie/features/tasks/domain/scheduling.dart';

void main() {
  final today = LocalDate(2026, 12, 10);

  InsightRecord rec(
    int daysAgo,
    OccurrenceStatus status, {
    String task = 't1',
    String? category,
    int? minutes = 30,
  }) => InsightRecord(
    date: today.addDays(-daysAgo),
    status: status,
    taskId: task,
    taskTitle: 'Task $task',
    categoryId: category,
    categoryName: category == null ? null : 'Cat $category',
    minutes: minutes,
  );

  const done = OccurrenceStatus.done;
  const skipped = OccurrenceStatus.skipped;
  const missed = OccurrenceStatus.missed;
  const pending = OccurrenceStatus.pending;

  Insights compute(List<InsightRecord> r, {int period = 7}) =>
      computeInsights(r, today: today, periodDays: period);

  test('empty history', () {
    final i = compute([]);
    expect(i.isEmpty, isTrue);
    expect(i.completionRate, isNull);
    expect(i.currentStreak, 0);
    expect(i.lastWeek, hasLength(7));
    expect(i.lastWeek.last.date, today);
  });

  test('completion rate ignores skipped and pending, and only the period', () {
    final i = compute([
      rec(0, done),
      rec(1, done),
      rec(2, done),
      rec(3, missed),
      rec(4, skipped),
      rec(0, pending),
      rec(10, missed), // before the 7-day period
    ]);
    expect((i.done, i.skipped, i.missed), (3, 1, 1));
    expect(i.completionRate, 0.75);
  });

  group('streak', () {
    test('counts days in a row with something done', () {
      final i = compute([rec(0, done), rec(1, done), rec(2, done)]);
      expect(i.currentStreak, 3);
      expect(i.bestStreak, 3);
    });

    test('a missed task breaks it, even today', () {
      expect(
        compute([rec(2, done), rec(1, missed), rec(0, done)]).currentStreak,
        1,
      );
      final i = compute([rec(1, done), rec(0, missed)]);
      expect(i.currentStreak, 0);
      expect(i.bestStreak, 1);
    });

    test('empty and skip-only past days break the streak', () {
      expect(compute([rec(4, done), rec(2, skipped), rec(1, done)]).currentStreak, 1);
      expect(compute([rec(2, done)]).currentStreak, 0);
      expect(compute([rec(2, done)]).bestStreak, 1);
    });

    test('today with nothing done yet keeps yesterday\'s streak', () {
      expect(compute([rec(1, done), rec(0, pending)]).currentStreak, 1);
      expect(compute([rec(2, done), rec(1, done)]).currentStreak, 2);
    });

    test('looks back beyond the period', () {
      final i = compute([for (var d = 0; d < 20; d++) rec(d, done)]);
      expect(i.currentStreak, 20);
      expect(i.done, 7);
    });

    test('best streak is remembered after a break', () {
      final i = compute([
        rec(6, done), rec(5, done), rec(4, done), // 3
        rec(3, missed),
        rec(1, done), // 1
      ]);
      expect(i.bestStreak, 3);
      expect(i.currentStreak, 1);
    });
  });

  test('time by category: done only, largest first, all-day left out', () {
    final i = compute([
      rec(0, done, category: 'a', minutes: 30),
      rec(1, done, category: 'a', minutes: 30),
      rec(0, done, category: 'b', minutes: 90),
      rec(0, done, minutes: 15),
      rec(0, done, category: 'c', minutes: null), // all-day
      rec(0, missed, category: 'd'),
    ]);
    expect(
      [for (final c in i.timeByCategory) (c.categoryId, c.minutes)],
      [('b', 90), ('a', 60), (null, 15)],
    );
  });

  test('most missed: top three by count', () {
    final i = compute([
      rec(0, missed, task: 'x'),
      rec(1, missed, task: 'x'),
      rec(0, missed, task: 'y'),
      rec(1, missed, task: 'z'),
      rec(2, missed, task: 'z'),
      rec(3, missed, task: 'z'),
      rec(0, missed, task: 'w'),
    ]);
    expect(
      [for (final t in i.mostMissed) (t.taskId, t.count)],
      [('z', 3), ('x', 2), ('w', 1)],
    );
  });

  test('last week per day', () {
    final i = compute([rec(0, done), rec(0, missed), rec(6, skipped)]);
    expect(i.lastWeek.first.total, 1);
    expect((i.lastWeek.last.done, i.lastWeek.last.total), (1, 2));
  });
}
