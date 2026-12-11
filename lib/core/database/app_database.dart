import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(tables: [
  Users,
  Categories,
  Tasks,
  RecurrenceRules,
  Occurrences,
  Reminders,
  ScheduledNotifications,
  ActivityLogs,
  Routines,
  RoutineItems,
  SyncState,
  CaregiverContacts,
  CaregiverAlerts,
  LocalPrefs,
  Teams,
  TeamMembers,
  Assignments,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// The on-device database. `shareAcrossIsolates` lets the notification
  /// action handler (which runs in a background isolate) use the same
  /// connection safely.
  factory AppDatabase.open() => AppDatabase(
        driftDatabase(
          name: 'trackie',
          native: const DriftNativeOptions(shareAcrossIsolates: true),
        ),
      );

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => m.createAll(),
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            // v2: Ethiopian clock, calendar layers, caregiver mode.
            await m.addColumn(users, users.clockStyle);
            await m.addColumn(users, users.calendarLayers);
            await m.addColumn(users, users.prayerCity);
            await m.addColumn(tasks, tasks.caregiverAlert);
            await m.createTable(caregiverContacts);
            await m.createTable(caregiverAlerts);
            await m.createTable(localPrefs);
          }
          if (from < 3) {
            // v3: team assignments.
            await m.addColumn(tasks, tasks.assignmentId);
            await m.createTable(teams);
            await m.createTable(teamMembers);
            await m.createTable(assignments);
          }
          if (from == 3) {
            // v4: team members' emails (v3 databases have the table without
            // it; older ones just created it with the column).
            await m.addColumn(teamMembers, teamMembers.email);
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );
}
