import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:trackie/core/database/app_database.dart';
import 'package:trackie/core/notifications/reminder_scheduler.dart';
import 'package:trackie/core/utils/local_date.dart';
import 'package:trackie/features/routines/data/routine_repository.dart';
import 'package:trackie/features/routines/domain/routine_templates.dart';
import 'package:trackie/features/tasks/data/task_repository.dart';
import 'package:trackie/features/tasks/domain/recurrence.dart';

import '../../support/fake_notification_gateway.dart';

const zone = 'Africa/Addis_Ababa';

void main() {
  setUpAll(tzdata.initializeTimeZones);

  late AppDatabase db;
  late TaskRepository tasks;
  late RoutineRepository routines;
  final now = DateTime.utc(2026, 11, 3, 3); // 06:00 in Addis Ababa

  setUp(() async {
    db = AppDatabase(DatabaseConnection(NativeDatabase.memory(),
        closeStreamsSynchronously: true));
    tasks = TaskRepository(db, ReminderScheduler(db, FakeNotificationGateway()),
        clock: () => now);
    routines = RoutineRepository(db, tasks, clock: () => now);
    await tasks.ensureLocalUser(zone);
  });

  tearDown(() => db.close());

  test('saves steps in time order and replaces them on edit', () async {
    final id = await routines.save(name: 'Morning', steps: const [
      RoutineStep(title: 'Breakfast', startMinute: 7 * 60, durationMin: 20),
      RoutineStep(title: 'Pray', startMinute: 6 * 60, durationMin: 15),
      RoutineStep(title: '  ', startMinute: 8 * 60, durationMin: 15),
    ]);
    var all = await routines.watchAll().first;
    expect(all.single.steps.map((s) => s.title), ['Pray', 'Breakfast']);

    await routines.save(id: id, name: 'Morning 2', steps: const [
      RoutineStep(title: 'Run', startMinute: 6 * 60, durationMin: 30),
    ]);
    all = await routines.watchAll().first;
    expect(all.single.routine.name, 'Morning 2');
    expect(all.single.steps.map((s) => s.title), ['Run']);
  });

  test('applying creates one task per step, repeating if asked', () async {
    await routines.save(name: 'Study', steps: const [
      RoutineStep(title: 'Study', startMinute: 9 * 60, durationMin: 50),
      RoutineStep(title: 'Break', startMinute: 9 * 60 + 50, durationMin: 10),
    ]);
    final routine = (await routines.watchAll().first).single;
    final count = await routines.apply(routine,
        date: LocalDate(2026, 11, 3),
        rule: RecurrenceRule.weekdays(),
        timezone: zone,
        reminderOffsets: const [5]);
    expect(count, 2);

    final created = await db.select(db.tasks).get();
    expect(created.map((t) => t.title).toSet(), {'Study', 'Break'});
    final rules = await db.select(db.recurrenceRules).get();
    expect(rules, hasLength(2));
    expect(rules.first.byWeekdays, '1,2,3,4,5');
    final day = await tasks
        .watchDay(LocalDate(2026, 11, 3), tz.getLocation(zone))
        .first;
    expect(day.map((o) => o.task.title), ['Study', 'Break']);
  });

  test('deleting hides the routine', () async {
    final id = await routines.save(name: 'X', steps: const [
      RoutineStep(title: 'A', startMinute: 60, durationMin: 10),
    ]);
    await routines.delete(id);
    expect(await routines.watchAll().first, isEmpty);
  });
}
