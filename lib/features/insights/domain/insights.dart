import '../../../core/utils/local_date.dart';
import '../../tasks/domain/scheduling.dart';

/// One tracked occurrence, reduced to what the statistics need (FR-17).
class InsightRecord {
  const InsightRecord({
    required this.date,
    required this.status,
    required this.taskId,
    required this.taskTitle,
    this.categoryId,
    this.categoryName,
    this.categoryColor,
    this.minutes,
  });

  /// Local date the occurrence was scheduled on.
  final LocalDate date;
  final OccurrenceStatus status;
  final String taskId;
  final String taskTitle;
  final String? categoryId;
  final String? categoryName;
  final int? categoryColor;

  /// Planned length; null for all-day tasks, which are left out of time
  /// totals so one all-day item does not dwarf everything else.
  final int? minutes;
}

class CategoryTime {
  const CategoryTime(this.categoryId, this.name, this.color, this.minutes);

  /// Null groups tasks without a category.
  final String? categoryId;
  final String? name;
  final int? color;
  final int minutes;
}

class MissedTask {
  const MissedTask(this.taskId, this.title, this.count);
  final String taskId;
  final String title;
  final int count;
}

class DayStat {
  const DayStat(this.date, {required this.done, required this.total});
  final LocalDate date;
  final int done;

  /// Done, skipped and missed occurrences (pending ones are not counted).
  final int total;
}

class Insights {
  const Insights({
    required this.done,
    required this.skipped,
    required this.missed,
    required this.currentStreak,
    required this.bestStreak,
    required this.lastWeek,
    required this.timeByCategory,
    required this.mostMissed,
  });

  final int done;
  final int skipped;
  final int missed;

  /// Days in a row, up to today, with at least one task done and none
  /// missed. See [computeInsights] for the exact rule.
  final int currentStreak;
  final int bestStreak;

  /// The 7 days ending today, oldest first.
  final List<DayStat> lastWeek;

  /// Planned minutes of completed tasks per category, largest first.
  final List<CategoryTime> timeByCategory;

  /// Up to three tasks with the most missed occurrences in the period.
  final List<MissedTask> mostMissed;

  /// done / (done + missed). Skipped occurrences were a deliberate choice,
  /// so they don't lower the rate. Null when nothing was due.
  double? get completionRate =>
      done + missed == 0 ? null : done / (done + missed);

  bool get isEmpty => done + skipped + missed == 0;
}

/// Statistics for the [periodDays] days ending on [today] (inclusive).
///
/// [records] may reach further back than the period: streaks use all of
/// them, everything else only the period. Pending records are ignored.
///
/// Streak rule, per local calendar day:
/// * a day with at least one task done and none missed extends the streak;
/// * a day with a missed task breaks the streak (including today);
/// * a past day with nothing done (empty or skipped-only) breaks the streak;
/// * today with nothing done and nothing missed keeps yesterday's streak
///   alive until the day ends.
Insights computeInsights(
  Iterable<InsightRecord> records, {
  required LocalDate today,
  required int periodDays,
}) {
  final periodStart = today.addDays(1 - periodDays);
  final weekStart = today.addDays(-6);

  var done = 0, skipped = 0, missed = 0;
  final doneByDay = <LocalDate, int>{};
  final missedByDay = <LocalDate, int>{};
  final totalByDay = <LocalDate, int>{};
  final minutesByCategory = <String?, int>{};
  final categoryInfo = <String?, (String?, int?)>{};
  final missedByTask = <String, int>{};
  final titles = <String, String>{};

  for (final r in records) {
    if (r.status == OccurrenceStatus.pending || r.date.isAfter(today)) continue;
    totalByDay.update(r.date, (v) => v + 1, ifAbsent: () => 1);
    if (r.status == OccurrenceStatus.done) {
      doneByDay.update(r.date, (v) => v + 1, ifAbsent: () => 1);
    } else if (r.status == OccurrenceStatus.missed) {
      missedByDay.update(r.date, (v) => v + 1, ifAbsent: () => 1);
    }

    if (r.date.isBefore(periodStart)) continue;
    switch (r.status) {
      case OccurrenceStatus.done:
        done++;
        if (r.minutes case final m?) {
          minutesByCategory.update(
            r.categoryId,
            (v) => v + m,
            ifAbsent: () => m,
          );
          categoryInfo[r.categoryId] = (r.categoryName, r.categoryColor);
        }
      case OccurrenceStatus.skipped:
        skipped++;
      case OccurrenceStatus.missed:
        missed++;
        missedByTask.update(r.taskId, (v) => v + 1, ifAbsent: () => 1);
        titles[r.taskId] = r.taskTitle;
      case OccurrenceStatus.pending:
        break;
    }
  }

  // Streaks: walk every calendar day from the earliest record to today.
  var current = 0, best = 0, run = 0;
  final dates = totalByDay.keys.toList()..sort((a, b) => a.compareTo(b));
  if (dates.isNotEmpty) {
    for (var d = dates.first; !d.isAfter(today); d = d.addDays(1)) {
      final m = missedByDay[d] ?? 0;
      final dn = doneByDay[d] ?? 0;
      if (m > 0) {
        run = 0;
      } else if (dn > 0) {
        run++;
      } else if (d != today) {
        run = 0;
      }
      if (run > best) best = run;
    }
    current = run;
  }

  final lastWeek = [
    for (var d = weekStart; !d.isAfter(today); d = d.addDays(1))
      DayStat(d, done: doneByDay[d] ?? 0, total: totalByDay[d] ?? 0),
  ];

  final timeByCategory = [
    for (final e in minutesByCategory.entries)
      CategoryTime(
        e.key,
        categoryInfo[e.key]?.$1,
        categoryInfo[e.key]?.$2,
        e.value,
      ),
  ]..sort((a, b) => b.minutes.compareTo(a.minutes));

  final mostMissed =
      [
        for (final e in missedByTask.entries)
          MissedTask(e.key, titles[e.key]!, e.value),
      ]..sort(
        (a, b) => b.count != a.count
            ? b.count.compareTo(a.count)
            : a.title.compareTo(b.title),
      );

  return Insights(
    done: done,
    skipped: skipped,
    missed: missed,
    currentStreak: current,
    bestStreak: best,
    lastWeek: lastWeek,
    timeByCategory: timeByCategory,
    mostMissed: mostMissed.take(3).toList(),
  );
}
