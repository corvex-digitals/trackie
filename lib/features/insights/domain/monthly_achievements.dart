import '../../../core/database/app_database.dart';
import '../../../core/utils/calendar_month.dart';
import '../../../core/utils/ethiopian_calendar.dart';
import '../../../core/utils/local_date.dart';
import '../../tasks/domain/scheduling.dart';
import 'insights.dart';

/// Reserved notification id and payload prefix for the end-of-month wrap reminder.
const monthlyRecapNotificationId = 999001;
const monthlyRecapPayloadPrefix = 'recap:';

/// Achievement badges unlocked automatically from a month's activity.
enum MonthlyBadge {
  consistent, // >= 10 tasks done
  highCompletion, // completion rate >= 80% with >= 5 tracked tasks
  streakBuilder, // best streak >= 7 days in the month
  deepFocus, // >= 10 hours (600 min) of completed timed tasks
  goalCrusher, // all monthly goals achieved (at least 1)
}

/// Summary of everything achieved during one calendar month.
class MonthlyAchievement {
  const MonthlyAchievement({
    required this.month,
    required this.done,
    required this.skipped,
    required this.missed,
    required this.activeDays,
    required this.bestStreak,
    required this.totalMinutes,
    required this.topCategoryName,
    required this.topCategoryColor,
    required this.topCategoryMinutes,
    required this.goalsDone,
    required this.goalsTotal,
    required this.badges,
  });

  final CalendarMonth month;
  final int done;
  final int skipped;
  final int missed;
  final int activeDays;
  final int bestStreak;
  final int totalMinutes;
  final String? topCategoryName;
  final int? topCategoryColor;
  final int topCategoryMinutes;
  final int goalsDone;
  final int goalsTotal;
  final List<MonthlyBadge> badges;

  double? get completionRate =>
      done + missed == 0 ? null : done / (done + missed);

  bool get isEmpty => done == 0 && skipped == 0 && missed == 0 && goalsTotal == 0;
}

/// True during the last 2 days of the active calendar month (Gregorian or Ethiopian).
bool isEndOfMonthWindow(LocalDate today, {required bool ethiopian}) {
  final month = CalendarMonth.containing(today, ethiopian: ethiopian);
  return today.daysUntil(month.last) <= 1;
}

/// Computes [MonthlyAchievement] for [month] from tracked occurrences and
/// monthly goals belonging to that month.
MonthlyAchievement computeMonthlyAchievement({
  required CalendarMonth month,
  required Iterable<InsightRecord> records,
  required Iterable<PeriodGoal> goals,
}) {
  var done = 0, skipped = 0, missed = 0, totalMinutes = 0;
  final doneByDay = <LocalDate, int>{};
  final missedByDay = <LocalDate, int>{};
  final minutesByCategory = <String?, int>{};
  final categoryInfo = <String?, (String?, int?)>{};

  for (final r in records) {
    if (r.status == OccurrenceStatus.pending) continue;
    if (r.date.isBefore(month.first) || r.date.isAfter(month.last)) continue;
    switch (r.status) {
      case OccurrenceStatus.done:
        done++;
        doneByDay.update(r.date, (v) => v + 1, ifAbsent: () => 1);
        if (r.minutes case final m?) {
          totalMinutes += m;
          if (r.categoryId != null) {
            minutesByCategory.update(r.categoryId, (v) => v + m,
                ifAbsent: () => m);
            categoryInfo[r.categoryId] = (r.categoryName, r.categoryColor);
          }
        }
      case OccurrenceStatus.skipped:
        skipped++;
      case OccurrenceStatus.missed:
        missed++;
        missedByDay.update(r.date, (v) => v + 1, ifAbsent: () => 1);
      case OccurrenceStatus.pending:
        break;
    }
  }

  var bestStreak = 0, run = 0;
  for (var d = month.first; !d.isAfter(month.last); d = d.addDays(1)) {
    final m = missedByDay[d] ?? 0;
    final dn = doneByDay[d] ?? 0;
    if (m > 0 || dn == 0) {
      run = 0;
    } else {
      run++;
    }
    if (run > bestStreak) bestStreak = run;
  }

  String? topName;
  int? topColor;
  var topMin = 0;
  for (final e in minutesByCategory.entries) {
    if (e.value > topMin) {
      topMin = e.value;
      topName = categoryInfo[e.key]?.$1;
      topColor = categoryInfo[e.key]?.$2;
    }
  }

  final goalList = goals.toList();
  final goalsDone = goalList.where((g) => g.completedAt != null).length;
  final goalsTotal = goalList.length;
  final rate = done + missed == 0 ? null : done / (done + missed);

  final badges = <MonthlyBadge>[
    if (rate != null && rate >= 0.8 && done + missed >= 5)
      MonthlyBadge.highCompletion,
    if (bestStreak >= 7) MonthlyBadge.streakBuilder,
    if (goalsTotal > 0 && goalsDone == goalsTotal) MonthlyBadge.goalCrusher,
    if (totalMinutes >= 600) MonthlyBadge.deepFocus,
    if (done >= 10) MonthlyBadge.consistent,
  ];

  return MonthlyAchievement(
    month: month,
    done: done,
    skipped: skipped,
    missed: missed,
    activeDays: doneByDay.length,
    bestStreak: bestStreak,
    totalMinutes: totalMinutes,
    topCategoryName: topName,
    topCategoryColor: topColor,
    topCategoryMinutes: topMin,
    goalsDone: goalsDone,
    goalsTotal: goalsTotal,
    badges: badges,
  );
}

/// Stable file name fragment for a month recap PNG.
String monthlyRecapFileSlug(CalendarMonth month) {
  if (month.ethiopian) {
    final et = EthiopianDate.fromGregorian(month.first);
    return 'et-${et.year}-${et.month.toString().padLeft(2, '0')}';
  }
  return '${month.first.year}-${month.first.month.toString().padLeft(2, '0')}';
}
