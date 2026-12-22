import 'package:drift/drift.dart' show DatabaseConnection, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:trackie/core/database/app_database.dart';
import 'package:trackie/core/notifications/reminder_scheduler.dart';
import 'package:trackie/core/utils/local_date.dart';
import 'package:trackie/features/caregiver/data/caregiver_relay.dart';
import 'package:trackie/features/caregiver/data/caregiver_service.dart';
import 'package:trackie/features/tasks/data/task_repository.dart';
import 'package:trackie/features/tasks/domain/task_draft.dart';

import '../../support/fake_notification_gateway.dart';

const zone = 'Africa/Addis_Ababa';

class FakeRelay implements CaregiverRelay {
  int registrations = 0;
  bool online = true;
  final linked = <String>{};
  final sent = <Map<String, String>>[];
  final removed = <String>[];

  void _check() {
    if (!online) throw const RelayException('offline');
  }

  @override
  Future<RelayDevice> registerDevice() async {
    _check();
    registrations++;
    return const RelayDevice('dev-1', 's3cret');
  }

  @override
  Future<RelayPairing> createPairing(RelayDevice device,
      {required String contactName}) async {
    _check();
    return RelayPairing('c-$contactName', 'https://t.me/bot?start=$contactName');
  }

  @override
  Future<bool> isLinked(RelayDevice device, String contactId) async {
    _check();
    return linked.contains(contactId);
  }

  @override
  Future<void> removeContact(RelayDevice device, String contactId) async {
    _check();
    removed.add(contactId);
  }

  @override
  Future<void> sendMissed(RelayDevice device,
      {required String alertId,
      required String userName,
      required String taskTitle,
      required String time,
      required String language}) async {
    _check();
    sent.add({'id': alertId, 'user': userName, 'task': taskTitle, 'time': time});
  }
}

void main() {
  setUpAll(tzdata.initializeTimeZones);

  late AppDatabase db;
  late TaskRepository tasks;
  late FakeRelay relay;
  late CaregiverService caregiver;
  // 2026-11-03 07:00 in Addis Ababa.
  var now = DateTime.utc(2026, 11, 3, 4);

  setUp(() async {
    now = DateTime.utc(2026, 11, 3, 4);
    db = AppDatabase(DatabaseConnection(NativeDatabase.memory(),
        closeStreamsSynchronously: true));
    tasks = TaskRepository(db, ReminderScheduler(db, FakeNotificationGateway()),
        clock: () => now);
    relay = FakeRelay();
    caregiver = CaregiverService(db, relay, clock: () => now);
    await tasks.ensureLocalUser(zone);
    await caregiver.setDisplayName('Almaz');
  });

  tearDown(() => db.close());

  Future<void> addTask(String title, {required bool alert}) => tasks.createTask(
        TaskDraft(
          title: title,
          startDate: LocalDate(2026, 11, 3),
          startMinute: 8 * 60, // 08:00–08:30
          timezone: zone,
          caregiverAlert: alert,
        ),
      );

  Future<void> linkAbebe() async {
    await caregiver.addContact('Abebe');
    relay.linked.add('c-Abebe');
    await caregiver.refreshLinks();
  }

  test('pairing registers once and marks the contact linked', () async {
    final contact = await caregiver.addContact('Abebe');
    expect(contact.linked, isFalse);
    expect(contact.pairingLink, contains('start=Abebe'));
    await caregiver.addContact('Sara');
    expect(relay.registrations, 1);

    relay.linked.add('c-Abebe');
    await caregiver.refreshLinks();
    final contacts = await caregiver.watchContacts().first;
    expect({for (final c in contacts) c.name: c.linked},
        {'Abebe': true, 'Sara': false});
  });

  test('a missed flagged task is sent once; unflagged ones are not', () async {
    await linkAbebe();
    await addTask('Blood pressure pill', alert: true);
    await addTask('Water plants', alert: false);

    now = DateTime.utc(2026, 11, 3, 6, 5); // 09:05, past the 30-min grace
    await tasks.runMaintenance();
    await caregiver.process();
    expect(relay.sent, hasLength(1));
    expect(relay.sent.single['task'], 'Blood pressure pill');
    expect(relay.sent.single['user'], 'Almaz');
    expect(relay.sent.single['time'], '08:00');

    await caregiver.process();
    expect(relay.sent, hasLength(1), reason: 'not sent twice');
  });

  test('nothing is sent without a linked caregiver', () async {
    await caregiver.addContact('Abebe'); // never opened the link
    await addTask('Pill', alert: true);
    now = DateTime.utc(2026, 11, 3, 6, 5);
    await tasks.runMaintenance();
    await caregiver.process();
    expect(relay.sent, isEmpty);
    expect(await caregiver.nextCheckAt(), isNull);
  });

  test('offline alerts wait in the outbox and go out later', () async {
    await linkAbebe();
    await addTask('Pill', alert: true);
    now = DateTime.utc(2026, 11, 3, 6, 5);
    await tasks.runMaintenance();

    relay.online = false;
    await caregiver.process();
    expect(relay.sent, isEmpty);
    expect(await caregiver.nextCheckAt(), now.add(CaregiverService.retryDelay));

    relay.online = true;
    await caregiver.process();
    expect(relay.sent, hasLength(1));
  });

  test('the next check is just after the next flagged task is missed', () async {
    await linkAbebe();
    await addTask('Pill', alert: true);
    // Ends 08:30 Addis = 05:30 UTC; missed at 06:00 UTC; check one minute on.
    expect(await caregiver.nextCheckAt(), DateTime.utc(2026, 11, 3, 6, 1));
  });

  test('old misses are not reported when the feature is turned on', () async {
    await addTask('Pill', alert: true);
    now = DateTime.utc(2026, 11, 5, 6); // two days later
    await tasks.runMaintenance();
    await linkAbebe();
    await caregiver.process();
    expect(relay.sent, isEmpty);
  });

  test('refreshLinks ignores offline device registration errors', () async {
    await db.into(db.caregiverContacts).insert(
          CaregiverContactsCompanion.insert(
            name: 'Abebe',
            relayContactId: const Value('c-Abebe'),
          ),
        );
    relay.online = false;
    await caregiver.refreshLinks();
    final contacts = await caregiver.watchContacts().first;
    expect(contacts.single.linked, isFalse);
  });
}
