import 'package:drift/drift.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../core/database/app_database.dart';
import '../../../core/notifications/notification_gateway.dart';
import '../../../core/utils/calendar_month.dart';
import '../../../core/utils/local_date.dart';
import '../../insights/domain/monthly_achievements.dart';
import '../../tasks/domain/scheduling.dart' show wallClockToUtc;
import '../domain/period_key.dart';
import '../domain/special_day_math.dart';

/// Stores weekly/monthly achievable goals and yearly special days, and keeps
/// OS notifications scheduled for special-day reminders.
class GoalsRepository {
  GoalsRepository(this._db, this._notifications, {DateTime Function()? clock})
      : _clock = clock ?? (() => DateTime.now().toUtc());

  final AppDatabase _db;
  final NotificationGateway _notifications;
  final DateTime Function() _clock;

  Future<String> _userId() async =>
      (await (_db.select(_db.users)..limit(1)).getSingle()).id;

  // ------------------------------------------------------------- period goals

  /// Live stream of goals for [period] and [periodKey]. Unfinished goals come
  /// first, oldest first; completed goals drop below them.
  Stream<List<PeriodGoal>> watchGoals(GoalPeriod period, String periodKey) =>
      (_db.select(_db.periodGoals)
            ..where((g) =>
                g.deletedAt.isNull() &
                g.period.equals(period.name) &
                g.periodKey.equals(periodKey))
            ..orderBy([
              (g) => OrderingTerm.asc(g.createdAt),
            ]))
          .watch()
          .map((rows) {
        final sorted = [...rows]..sort((a, b) {
            final aDone = a.completedAt != null;
            final bDone = b.completedAt != null;
            if (aDone != bDone) return aDone ? 1 : -1;
            return a.createdAt.compareTo(b.createdAt);
          });
        return sorted;
      });

  Future<PeriodGoal> addGoal({
    required GoalPeriod period,
    required String periodKey,
    required String title,
    String? notes,
    String? categoryId,
  }) async {
    final now = _clock();
    return _db.into(_db.periodGoals).insertReturning(
          PeriodGoalsCompanion.insert(
            userId: await _userId(),
            period: period.name,
            periodKey: periodKey,
            title: title.trim(),
            notes: Value(_cleanOptional(notes)),
            categoryId: Value(categoryId),
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        );
  }

  Future<void> updateGoal({
    required String id,
    required String title,
    String? notes,
    String? categoryId,
  }) =>
      (_db.update(_db.periodGoals)..where((g) => g.id.equals(id))).write(
        PeriodGoalsCompanion(
          title: Value(title.trim()),
          notes: Value(_cleanOptional(notes)),
          categoryId: Value(categoryId),
          updatedAt: Value(_clock()),
        ),
      );

  Future<void> toggleGoal(PeriodGoal goal) {
    final now = _clock();
    return (_db.update(_db.periodGoals)..where((g) => g.id.equals(goal.id)))
        .write(PeriodGoalsCompanion(
      completedAt: Value(goal.completedAt == null ? now : null),
      updatedAt: Value(now),
    ));
  }

  Future<void> deleteGoal(String id) {
    final now = _clock();
    return (_db.update(_db.periodGoals)..where((g) => g.id.equals(id))).write(
      PeriodGoalsCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
      ),
    );
  }

  // ------------------------------------------------------------- special days

  Stream<List<SpecialDay>> watchSpecialDays() => (_db.select(_db.specialDays)
        ..where((s) => s.deletedAt.isNull())
        ..orderBy([(s) => OrderingTerm.asc(s.title)]))
      .watch();

  Future<SpecialDay> addSpecialDay({
    required String title,
    required SpecialDayKind kind,
    required bool ethiopian,
    required int month,
    required int day,
    int? startYear,
    required int remindDaysBefore,
    required int remindMinute,
    String? notes,
    tz.Location? location,
  }) async {
    final now = _clock();
    final created = await _db.into(_db.specialDays).insertReturning(
          SpecialDaysCompanion.insert(
            userId: await _userId(),
            title: title.trim(),
            kind: Value(kind.name),
            calendarType: Value(ethiopian ? 'ethiopian' : 'gregorian'),
            month: month,
            day: day,
            startYear: Value(startYear),
            remindDaysBefore: Value(remindDaysBefore),
            remindMinute: Value(remindMinute),
            notes: Value(_cleanOptional(notes)),
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        );
    if (location != null) await syncSpecialDayReminders(location);
    return created;
  }

  Future<void> updateSpecialDay({
    required String id,
    required String title,
    required SpecialDayKind kind,
    required bool ethiopian,
    required int month,
    required int day,
    int? startYear,
    required int remindDaysBefore,
    required int remindMinute,
    String? notes,
    tz.Location? location,
  }) async {
    await (_db.update(_db.specialDays)..where((s) => s.id.equals(id))).write(
      SpecialDaysCompanion(
        title: Value(title.trim()),
        kind: Value(kind.name),
        calendarType: Value(ethiopian ? 'ethiopian' : 'gregorian'),
        month: Value(month),
        day: Value(day),
        startYear: Value(startYear),
        remindDaysBefore: Value(remindDaysBefore),
        remindMinute: Value(remindMinute),
        notes: Value(_cleanOptional(notes)),
        updatedAt: Value(_clock()),
      ),
    );
    if (location != null) await syncSpecialDayReminders(location);
  }

  Future<void> deleteSpecialDay(String id) async {
    final now = _clock();
    await (_db.update(_db.specialDays)..where((s) => s.id.equals(id))).write(
      SpecialDaysCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
      ),
    );
    await _notifications.cancel(specialDayNotificationId(id, slot: 0));
    await _notifications.cancel(specialDayNotificationId(id, slot: 1));
  }

  /// Schedules the next upcoming reminder (plus optional advance notice) for
  /// every active special day. Safe to call repeatedly.
  Future<void> syncSpecialDayReminders(tz.Location location) async {
    final nowUtc = _clock();
    final today = LocalDate.fromDateTime(tz.TZDateTime.from(nowUtc, location));
    final user = await (_db.select(_db.users)..limit(1)).getSingleOrNull();
    final am = user?.language == 'am';

    final days = await (_db.select(_db.specialDays)
          ..where((s) => s.deletedAt.isNull()))
        .get();

    for (final s in days) {
      final onDayId = specialDayNotificationId(s.id, slot: 0);
      final beforeId = specialDayNotificationId(s.id, slot: 1);
      await _notifications.cancel(onDayId);
      await _notifications.cancel(beforeId);

      final next = nextSpecialDayOccurrence(
        ethiopian: s.calendarType == 'ethiopian',
        month: s.month,
        day: s.day,
        startYear: s.startYear,
        today: today,
      );
      final payload = '$specialDayPayloadPrefix${s.id}';
      final kind = SpecialDayKind.parse(s.kind);
      final detail = _milestoneText(kind, next.yearsCount, am: am);

      final onDayFire = wallClockToUtc(next.date, s.remindMinute, location);
      if (onDayFire.isAfter(nowUtc)) {
        await _notifications.schedule(
          id: onDayId,
          fireAtUtc: onDayFire,
          title: s.title,
          body: detail ?? (am ? 'ዛሬ ልዩ ቀን ነው' : 'Today'),
          payload: payload,
        );
      }

      if (s.remindDaysBefore > 0) {
        final advanceDate = next.date.addDays(-s.remindDaysBefore);
        final advanceFire =
            wallClockToUtc(advanceDate, s.remindMinute, location);
        if (advanceFire.isAfter(nowUtc)) {
          final when = am
              ? 'በ${s.remindDaysBefore} ቀን ውስጥ'
              : (s.remindDaysBefore == 1
                  ? 'Tomorrow'
                  : 'In ${s.remindDaysBefore} days');
          await _notifications.schedule(
            id: beforeId,
            fireAtUtc: advanceFire,
            title: s.title,
            body: detail == null ? when : '$when · $detail',
            payload: payload,
          );
        }
      }
    }
  }

  static String? _milestoneText(SpecialDayKind kind, int? years,
      {required bool am}) {
    if (years == null || years <= 0) return null;
    if (am) {
      return switch (kind) {
        SpecialDayKind.birthday => '$yearsኛ ዓመት ልደት',
        SpecialDayKind.anniversary => '$yearsኛ ዓመት መታሰቢያ',
        SpecialDayKind.other => '$yearsኛ ዓመት',
      };
    }
    return switch (kind) {
      SpecialDayKind.birthday => 'Turns $years',
      SpecialDayKind.anniversary => 'Year $years anniversary',
      SpecialDayKind.other => 'Year $years',
    };
  }

  static String? _cleanOptional(String? text) {
    final trimmed = text?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  // ------------------------------------------------------- monthly recap prompt

  static const _dismissedRecapKey = 'monthly_recap_dismissed_month';

  Stream<String?> watchDismissedRecapMonth() => (_db.select(_db.localPrefs)
        ..where((p) => p.key.equals(_dismissedRecapKey)))
      .watchSingleOrNull()
      .map((r) => r?.value);

  Future<void> dismissRecapPrompt(String slug) =>
      _db.into(_db.localPrefs).insertOnConflictUpdate(
            LocalPrefsCompanion.insert(key: _dismissedRecapKey, value: slug),
          );

  /// Schedules a single end-of-month reminder at 20:00 on the last day of the
  /// active calendar month so users are prompted to view & share their wrap.
  Future<void> syncMonthlyRecapReminder(tz.Location location) async {
    await _notifications.cancel(monthlyRecapNotificationId);
    final nowUtc = _clock();
    final today = LocalDate.fromDateTime(tz.TZDateTime.from(nowUtc, location));
    final user = await (_db.select(_db.users)..limit(1)).getSingleOrNull();
    final ethiopian = user?.calendarType == 'ethiopian';
    final am = user?.language == 'am';

    var month = CalendarMonth.containing(today, ethiopian: ethiopian);
    var fire = wallClockToUtc(month.last, 20 * 60, location);
    if (!fire.isAfter(nowUtc)) {
      month = month.next;
      fire = wallClockToUtc(month.last, 20 * 60, location);
    }
    await _notifications.schedule(
      id: monthlyRecapNotificationId,
      fireAtUtc: fire,
      title: am ? 'የወሩ ስኬቶችዎ ዝግጁ ናቸው!' : 'Your monthly achievements are ready!',
      body: am
          ? 'ለማየት እና በInstagram Story ለማጋራት ይንኩ።'
          : 'Tap to view your wrap and share it to Instagram Stories.',
      payload: '$monthlyRecapPayloadPrefix${monthlyRecapFileSlug(month)}',
    );
  }
}
