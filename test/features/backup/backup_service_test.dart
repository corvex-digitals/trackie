import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' show DatabaseConnection, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:trackie/core/database/app_database.dart';
import 'package:trackie/core/notifications/reminder_scheduler.dart';
import 'package:trackie/core/utils/local_date.dart';
import 'package:trackie/features/backup/data/backup_service.dart';
import 'package:trackie/features/categories/data/category_repository.dart';
import 'package:trackie/features/tasks/data/task_repository.dart';
import 'package:trackie/features/tasks/domain/recurrence.dart';
import 'package:trackie/features/tasks/domain/task_draft.dart';

import '../../support/fake_notification_gateway.dart';

const zone = 'Africa/Addis_Ababa';

void main() {
  setUpAll(tzdata.initializeTimeZones);

  late AppDatabase db;
  late TaskRepository tasks;
  late BackupService backup;
  var restored = 0;
  final now = DateTime.utc(2026, 11, 3, 5);

  setUp(() async {
    restored = 0;
    db = AppDatabase(DatabaseConnection(NativeDatabase.memory(),
        closeStreamsSynchronously: true));
    tasks = TaskRepository(db, ReminderScheduler(db, FakeNotificationGateway()),
        clock: () => now);
    backup = BackupService(db,
        iterations: 10000, afterRestore: () async => restored++);
    await tasks.ensureLocalUser(zone);
    await db.update(db.users).write(const UsersCompanion(
        language: Value('am'), calendarType: Value('ethiopian')));
    final cat = await CategoryRepository(db).create(
        name: 'Health', color: 0xFF2FB37A, icon: 'favorite');
    await tasks.createTask(TaskDraft(
      title: 'Medicine',
      startDate: LocalDate(2026, 11, 3),
      startMinute: 8 * 60,
      timezone: zone,
      categoryId: cat,
      rule: RecurrenceRule(frequency: Frequency.daily),
      reminderOffsets: const [0, 10],
    ));
    await db.into(db.caregiverContacts).insert(CaregiverContactsCompanion.insert(
        name: 'Abebe',
        relayContactId: const Value('c-1'),
        linked: const Value(true)));
  });

  tearDown(() => db.close());

  test('a backup restores the same data after everything is erased', () async {
    final file = await backup.export('correct horse');
    expect(utf8.decode(file), isNot(contains('Medicine')), reason: 'encrypted');

    final occurrencesBefore = await db.select(db.occurrences).get();
    await tasks.deleteAllData();
    expect(await db.select(db.tasks).get(), isEmpty);

    final summary = await backup.restore(file, 'correct horse');
    expect(summary.tasks, 1);
    expect(restored, 1);

    final user = await db.select(db.users).getSingle();
    expect(user.language, 'am');
    expect(user.calendarType, 'ethiopian');
    expect(user.onboardingCompleted, isTrue);
    expect((await db.select(db.tasks).getSingle()).title, 'Medicine');
    expect((await db.select(db.categories).get()).map((c) => c.name),
        contains('Health'));
    expect(await db.select(db.reminders).get(), hasLength(2));
    expect((await db.select(db.occurrences).get()).length,
        occurrencesBefore.length);

    // Caregiver links belong to the old phone.
    final contact = await db.select(db.caregiverContacts).getSingle();
    expect(contact.name, 'Abebe');
    expect(contact.linked, isFalse);
    expect(contact.relayContactId, isNull);
  });

  test('the wrong password is rejected and nothing changes', () async {
    final file = await backup.export('correct horse');
    await expectLater(
      backup.restore(file, 'wrong'),
      throwsA(isA<BackupException>()
          .having((e) => e.error, 'error', BackupError.wrongPassword)),
    );
    expect(await db.select(db.tasks).get(), hasLength(1));
    expect(restored, 0);
  });

  test('a tampered file is rejected', () async {
    final file = await backup.export('pw123456');
    final json = jsonDecode(utf8.decode(file)) as Map<String, dynamic>;
    final data = base64Decode(json['data'] as String);
    data[0] ^= 1;
    json['data'] = base64Encode(data);
    await expectLater(
      backup.inspect(Uint8List.fromList(utf8.encode(jsonEncode(json))), 'pw123456'),
      throwsA(isA<BackupException>()
          .having((e) => e.error, 'error', BackupError.wrongPassword)),
    );
  });

  test('other files are not backups', () async {
    await expectLater(
      backup.inspect(Uint8List.fromList(utf8.encode('hello')), 'x'),
      throwsA(isA<BackupException>()
          .having((e) => e.error, 'error', BackupError.notABackup)),
    );
  });
}
