import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/utils/local_date.dart';
import '../../tasks/data/task_repository.dart';
import '../../tasks/domain/recurrence.dart';
import '../../tasks/domain/task_draft.dart';
import '../domain/routine_templates.dart';

/// A routine with its steps in time order.
class RoutineWithSteps {
  RoutineWithSteps(this.routine, this.steps);
  final Routine routine;
  final List<RoutineItem> steps;
}

/// Routines: named sets of steps ("Morning routine") that can be put on the
/// calendar in one go, once or repeating.
class RoutineRepository {
  RoutineRepository(this._db, this._tasks, {DateTime Function()? clock})
      : _clock = clock ?? (() => DateTime.now().toUtc());

  final AppDatabase _db;
  final TaskRepository _tasks;
  final DateTime Function() _clock;

  Stream<List<RoutineWithSteps>> watchAll() {
    final routines = (_db.select(_db.routines)
          ..where((r) => r.deletedAt.isNull())
          ..orderBy([(r) => OrderingTerm.asc(r.createdAt)]))
        .watch();
    return routines.asyncMap((list) async {
      if (list.isEmpty) return const <RoutineWithSteps>[];
      final items = await (_db.select(_db.routineItems)
            ..where((i) =>
                i.deletedAt.isNull() & i.routineId.isIn(list.map((r) => r.id)))
            ..orderBy([
              (i) => OrderingTerm.asc(i.startMinute),
              (i) => OrderingTerm.asc(i.sortOrder),
            ]))
          .get();
      return [
        for (final r in list)
          RoutineWithSteps(r, items.where((i) => i.routineId == r.id).toList()),
      ];
    });
  }

  /// Creates a routine, or replaces the name and steps of [id].
  Future<String> save({
    String? id,
    required String name,
    String? description,
    required List<RoutineStep> steps,
  }) async {
    if (name.trim().isEmpty) throw ArgumentError('Name is required');
    final now = _clock();
    return _db.transaction(() async {
      final userId = (await (_db.select(_db.users)..limit(1)).getSingle()).id;
      final routineId = id ??
          (await _db.into(_db.routines).insertReturning(RoutinesCompanion.insert(
                userId: userId,
                name: name.trim(),
                description: Value(description),
              )))
              .id;
      if (id != null) {
        await (_db.update(_db.routines)..where((r) => r.id.equals(id))).write(
            RoutinesCompanion(
                name: Value(name.trim()),
                description: Value(description),
                updatedAt: Value(now)));
        await (_db.update(_db.routineItems)
              ..where((i) => i.routineId.equals(id) & i.deletedAt.isNull()))
            .write(RoutineItemsCompanion(
                deletedAt: Value(now), updatedAt: Value(now)));
      }
      final sorted = [...steps]
        ..sort((a, b) => a.startMinute.compareTo(b.startMinute));
      for (final (i, step) in sorted.indexed) {
        if (step.title.trim().isEmpty) continue;
        await _db.into(_db.routineItems).insert(RoutineItemsCompanion.insert(
              routineId: routineId,
              title: step.title.trim(),
              startMinute: step.startMinute,
              durationMin: step.durationMin,
              categoryId: Value(step.categoryId),
              sortOrder: Value(i),
            ));
      }
      return routineId;
    });
  }

  Future<void> delete(String id) async {
    final now = _clock();
    await _db.transaction(() async {
      await (_db.update(_db.routines)..where((r) => r.id.equals(id))).write(
          RoutinesCompanion(deletedAt: Value(now), updatedAt: Value(now)));
      await (_db.update(_db.routineItems)..where((i) => i.routineId.equals(id)))
          .write(RoutineItemsCompanion(
              deletedAt: Value(now), updatedAt: Value(now)));
    });
  }

  /// Adds every step of [routine] as a task starting on [date], repeating by
  /// [rule] (null = once). Returns the number of tasks created.
  Future<int> apply(
    RoutineWithSteps routine, {
    required LocalDate date,
    RecurrenceRule? rule,
    required String timezone,
    required List<int> reminderOffsets,
  }) async {
    for (final step in routine.steps) {
      await _tasks.createTask(TaskDraft(
        title: step.title,
        startDate: date,
        startMinute: step.startMinute,
        durationMin: step.durationMin,
        categoryId: step.categoryId,
        timezone: timezone,
        rule: rule,
        reminderOffsets: reminderOffsets,
      ));
    }
    return routine.steps.length;
  }
}
