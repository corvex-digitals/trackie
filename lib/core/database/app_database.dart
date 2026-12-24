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
  PeriodGoals,
  SpecialDays,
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
  int get schemaVersion => 6;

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
          if (from >= 3 && from < 5) {
            // v5: Trackie Pro review flow. Databases older than v3 created
            // these tables above with every column already.
            await m.addColumn(teamMembers, teamMembers.department);
            await m.addColumn(teamMembers, teamMembers.pending);
            await m.addColumn(assignments, assignments.report);
            await m.addColumn(assignments, assignments.reviewNote);
            await m.addColumn(assignments, assignments.reviewerName);
            await m.addColumn(assignments, assignments.approvedAt);
            await m.addColumn(assignments, assignments.checklist);
            await m.addColumn(assignments, assignments.photos);
            await m.addColumn(assignments, assignments.needsReport);
            await m.addColumn(assignments, assignments.pendingTicks);
            // The server turned teams into organizations: managers became
            // owners and finished tasks approved ones. Fetch everything
            // again so the new fields arrive.
            await customStatement(
                "UPDATE teams SET role = 'owner' WHERE role = 'manager'");
            await customStatement('UPDATE teams SET last_seq = 0');
            // A "done" still waiting to be sent now needs a report first.
            await customStatement(
                "UPDATE assignments SET status = 'assigned', needs_report = 1, "
                "pending_status = NULL, pending_note = NULL "
                "WHERE pending_status = 'done'");
            await customStatement(
                "UPDATE assignments SET status = 'approved' WHERE status = 'done'");
            await customStatement(
                "UPDATE assignments SET pending_status = NULL, pending_note = NULL "
                "WHERE pending_status IS NOT NULL AND pending_status NOT IN "
                "('assigned', 'declined')");
          }
          if (from < 6) {
            // v6: weekly/monthly achievable goals and yearly special days.
            await m.createTable(periodGoals);
            await m.createTable(specialDays);
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );
}
