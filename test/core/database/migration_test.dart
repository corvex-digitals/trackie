import 'package:drift/drift.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trackie/core/database/app_database.dart';

import '../../generated_migrations/schema.dart';
import '../../generated_migrations/schema_v4.dart' as v4;

/// Upgrades from every schema that shipped in a build (the snapshots in
/// drift_schemas/), checked against the current tables.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  for (final from in GeneratedHelper.versions.where((v) => v < 5)) {
    test('v$from upgrades to the current schema', () async {
      final schema = await verifier.schemaAt(from);
      final db = AppDatabase(schema.newConnection());
      await verifier.migrateAndValidate(db, db.schemaVersion);
      await db.close();
    });
  }

  test('v4 → v5: managers become owners, done becomes approved', () async {
    final schema = await verifier.schemaAt(4);
    final old = v4.DatabaseAtV4(schema.newConnection());
    await old.customStatement(
        "INSERT INTO teams (id, name, role, member_id, last_seq, telegram_linked, joined_at) "
        "VALUES ('t', 'Bole', 'manager', 'm1', 42, 0, '2026-11-01T00:00:00.000Z')");
    Future<void> assignment(String id, String status, String? pending) =>
        old.customStatement(
            'INSERT INTO assignments (id, team_id, assignee_id, assignee_name, '
            'creator_name, title, due_date, duration_min, priority, status, '
            'updated_at, pending_status) VALUES '
            "(?, 't', 'm2', 'Bekele', 'Hana', 'Count', '2026-11-03', 30, 'normal', "
            "?, '2026-11-03T00:00:00.000Z', ?)",
            [id, status, pending]);
    await assignment('finished', 'done', null);
    await assignment('queued-done', 'done', 'done'); // marked done offline
    await assignment('queued-decline', 'declined', 'declined');
    await old.close();

    final db = AppDatabase(schema.newConnection());
    final team = await db.select(db.teams).getSingle();
    expect((team.role, team.lastSeq), ('owner', 0));
    final rows = {
      for (final a in await db.select(db.assignments).get()) a.id: a,
    };
    expect(rows['finished']!.status, 'approved');
    // Not sent yet, and the server now wants a report with it.
    final queued = rows['queued-done']!;
    expect((queued.status, queued.pendingStatus, queued.needsReport),
        ('assigned', null, true));
    expect(rows['queued-decline']!.pendingStatus, 'declined');
    expect(queued.checklist, '[]');
    await db.close();
  });
}
