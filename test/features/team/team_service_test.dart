import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:caregiver_relay/relay.dart';
import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:trackie/core/database/app_database.dart';
import 'package:trackie/core/notifications/reminder_scheduler.dart';
import 'package:trackie/core/server/trackie_server.dart';
import 'package:trackie/core/utils/local_date.dart';
import 'package:trackie/features/tasks/data/task_repository.dart';
import 'package:trackie/features/tasks/domain/scheduling.dart';
import 'package:trackie/features/team/data/team_client.dart';
import 'package:trackie/features/team/data/team_service.dart';
import 'package:trackie/features/team/domain/team_stats.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../support/fake_notification_gateway.dart';

const zone = 'Africa/Addis_Ababa';

/// The real Trackie server (server/caregiver_relay), in this process, so the
/// app is tested against the API it will actually talk to.
class TestServer {
  TestServer(this.clock);

  final DateTime Function() clock;
  final mail = _Inbox();
  late final HttpServer _http;
  late final Uri base;

  /// While false, every phone behaves as if it had no connection.
  bool online = true;

  Future<void> start() async {
    final relay = Relay(
      await RelayStore.open(null),
      _NoTelegram(),
      const RelayConfig(
        botUsername: 'TrackieBot',
        maxRegistrationsPerIpPerHour: 1000,
        maxLoginEmailsPerIpPerHour: 1000,
        maxJoinAttemptsPerIpPerHour: 1000,
        secureCookies: false,
      ),
      mailer: mail,
      photos: MemoryPhotoStore(),
      clock: clock,
    );
    _http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _http.listen(relay.handle);
    base = Uri.parse('http://127.0.0.1:${_http.port}/');
  }

  Future<void> stop() => _http.close(force: true);
}

class _Inbox implements Mailer {
  final _codes = <String, String>{};

  String codeFor(String email) => _codes[email.toLowerCase()]!;

  @override
  Future<void> send(
      {required String to, required String subject, required String text}) async {
    _codes[to] = RegExp(r'\b(\d{6})\b').firstMatch(text)![1]!;
  }
}

class _NoTelegram implements TelegramApi {
  @override
  Future<List<TelegramMessage>> getUpdates(int offset) async => const [];

  @override
  Future<void> sendMessage(int chatId, String text) async {}
}

/// [HttpTeamClient] that fails like a phone without a connection while the
/// server is "offline".
class _Switchable implements TeamClient {
  _Switchable(this._server) : _real = HttpTeamClient(_server.base.toString());

  final TestServer _server;
  final HttpTeamClient _real;

  Future<T> _go<T>(Future<T> Function(HttpTeamClient c) f) {
    if (!_server.online) throw const RelayException('offline');
    return f(_real);
  }

  @override
  Future<RelayDevice> registerDevice() => _go((c) => c.registerDevice());
  @override
  Future<void> requestLoginCode(RelayDevice d,
          {required String email, required String language}) =>
      _go((c) => c.requestLoginCode(d, email: email, language: language));
  @override
  Future<Map<String, Object?>> verifyLoginCode(RelayDevice d,
          {required String email, required String code}) =>
      _go((c) => c.verifyLoginCode(d, email: email, code: code));
  @override
  Future<Map<String, Object?>> me(RelayDevice d) => _go((c) => c.me(d));
  @override
  Future<void> logout(RelayDevice d) => _go((c) => c.logout(d));
  @override
  Future<void> deleteAccount(RelayDevice d) => _go((c) => c.deleteAccount(d));
  @override
  Future<Map<String, Object?>> createOrg(RelayDevice d,
          {required String name, required String displayName, required String language}) =>
      _go((c) => c.createOrg(d, name: name, displayName: displayName, language: language));
  @override
  Future<Map<String, Object?>> joinOrg(RelayDevice d,
          {required String code, required String displayName, required String language}) =>
      _go((c) => c.joinOrg(d, code: code, displayName: displayName, language: language));
  @override
  Future<Map<String, Object?>> getOrg(RelayDevice d, String o) => _go((c) => c.getOrg(d, o));
  @override
  Future<void> deleteOrg(RelayDevice d, String o) => _go((c) => c.deleteOrg(d, o));
  @override
  Future<String> rotateInvite(RelayDevice d, String o) => _go((c) => c.rotateInvite(d, o));
  @override
  Future<void> removeMember(RelayDevice d, String o, String m) =>
      _go((c) => c.removeMember(d, o, m));
  @override
  Future<String> telegramLink(RelayDevice d, String o) => _go((c) => c.telegramLink(d, o));
  @override
  Future<Map<String, Object?>> createAssignment(
          RelayDevice d, String o, Map<String, Object?> a) =>
      _go((c) => c.createAssignment(d, o, a));
  @override
  Future<Map<String, Object?>> assignments(RelayDevice d, String o, {required int since}) =>
      _go((c) => c.assignments(d, o, since: since));
  @override
  Future<Map<String, Object?>> setStatus(RelayDevice d, String o, String a,
          {required String status, String? note}) =>
      _go((c) => c.setStatus(d, o, a, status: status, note: note));
  @override
  Future<Map<String, Object?>> tick(RelayDevice d, String o, String a, String i,
          {required bool done}) =>
      _go((c) => c.tick(d, o, a, i, done: done));
  @override
  Future<Map<String, Object?>> addPhoto(RelayDevice d, String o, String a, Uint8List b,
          {required String mimeType}) =>
      _go((c) => c.addPhoto(d, o, a, b, mimeType: mimeType));
  @override
  Future<Uint8List> photo(RelayDevice d, String o, String a, String p) =>
      _go((c) => c.photo(d, o, a, p));
  @override
  Future<void> deletePhoto(RelayDevice d, String o, String a, String p) =>
      _go((c) => c.deletePhoto(d, o, a, p));
}

/// One phone: its own database, tasks and team service.
class Phone {
  Phone(this.server, DateTime Function() clock)
      : db = AppDatabase(DatabaseConnection(NativeDatabase.memory(),
            closeStreamsSynchronously: true)),
        gateway = FakeNotificationGateway() {
    tasks = TaskRepository(db, ReminderScheduler(db, gateway), clock: clock);
    team = TeamService(db, _Switchable(server), tasks, gateway, clock: clock);
    tasks.onStatusChanged = team.onOccurrenceStatus;
  }

  final TestServer server;
  final AppDatabase db;
  final FakeNotificationGateway gateway;
  late final TaskRepository tasks;
  late final TeamService team;

  Future<List<Task>> liveTasks() =>
      (db.select(db.tasks)..where((t) => t.deletedAt.isNull())).get();

  Future<Occurrence> occurrenceOf(String taskId) =>
      (db.select(db.occurrences)..where((o) => o.taskId.equals(taskId)))
          .getSingle();

  Future<AssignmentRow> assignment(String id) =>
      (db.select(db.assignments)..where((a) => a.id.equals(id))).getSingle();

  Future<TeamRow> teamRow() async => (await team.watchTeam().first)!;

  /// Signs in as [email] with the code the server emailed.
  Future<void> signIn(String email) async {
    await team.requestCode(email);
    await team.verifyCode(email, server.mail.codeFor(email));
  }

  /// Calls the API directly as this phone, for what the app leaves to the
  /// web console.
  Future<Map<String, Object?>> api(String method, String path,
      {Map<String, Object?>? body}) async {
    final device = await DeviceCredentials(db).obtain(
        () => throw StateError('not registered'));
    return ServerHttp(server.base.toString())
        .call(method, path, device: device, body: body);
  }
}

final png = Uint8List.fromList(
    [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, ...List.filled(40, 7)]);

void main() {
  setUpAll(() {
    tzdata.initializeTimeZones();
    // Several phones, several separate in-memory databases.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  late TestServer server;
  late Phone boss;
  late Phone staff;
  // 2026-11-03 07:00 in Addis Ababa.
  var now = DateTime.utc(2026, 11, 3, 4);
  final phones = <Phone>[];

  Future<Phone> phone() async {
    final p = Phone(server, () => now);
    phones.add(p);
    await p.tasks.ensureLocalUser(zone);
    return p;
  }

  setUp(() async {
    now = DateTime.utc(2026, 11, 3, 4);
    server = TestServer(() => now);
    await server.start();
    boss = await phone();
    staff = await phone();
    await boss.signIn('hana@example.com');
    await staff.signIn('Bekele@example.com');
    await boss.team.createTeam('Bole branch', displayName: 'Hana');
    final code = (await boss.teamRow()).inviteCode!;
    await staff.team.joinTeam(code.toLowerCase(), displayName: 'Bekele');
    await boss.team.sync();
  });

  tearDown(() async {
    for (final p in phones) {
      await p.db.close();
    }
    phones.clear();
    await server.stop();
  });

  Future<String> memberId(Phone admin, String name) async =>
      (await admin.team.watchMembers().first).firstWhere((m) => m.name == name).id;

  Future<String> assignStock({int? minute = 9 * 60, List<String> steps = const []}) async {
    await boss.team.assign(
      assigneeIds: [await memberId(boss, 'Bekele')],
      title: 'Count the stock',
      notes: 'Shelves A–C',
      dueDate: LocalDate(2026, 11, 3),
      dueMinute: minute,
      checklist: steps,
    );
    return (await boss.team.watchAssignments().first).single.id;
  }

  /// The member's task arrives and is marked done from the timeline.
  Future<(String, Occurrence)> doneOnTimeline({List<String> steps = const []}) async {
    final id = await assignStock(steps: steps);
    await staff.team.sync();
    final occ = await staff.occurrenceOf((await staff.liveTasks()).single.id);
    await staff.tasks.setStatus(occ.id, OccurrenceStatus.done);
    return (id, occ);
  }

  test('create and join: roles, roster and invite code', () async {
    final bossTeam = await boss.teamRow();
    final staffTeam = await staff.teamRow();
    expect(bossTeam.role, 'owner');
    expect(bossTeam.isAdmin, isTrue);
    expect(bossTeam.inviteCode, hasLength(8));
    expect(staffTeam.role, 'member');
    expect(staffTeam.inviteCode, isNull);
    final names = [for (final m in await boss.team.watchMembers().first) m.name];
    expect(names, ['Hana', 'Bekele']); // owner first
  });

  test('a wrong invite code is refused', () async {
    final other = await phone();
    await other.signIn('other@example.com');
    await expectLater(other.team.joinTeam('NOPE2345', displayName: 'X'),
        throwsA(isA<RelayException>().having((e) => e.isGone, 'isGone', true)));
    expect(await other.team.watchTeam().first, isNull);
  });

  test('an assignment arrives as a task with a reminder and a notification',
      () async {
    final id = await assignStock();
    await staff.team.sync();

    final task = (await staff.liveTasks()).single;
    expect(task.title, 'Count the stock');
    expect(task.assignmentId, id);
    expect(task.notes, contains('Shelves A–C'));
    expect(task.notes, contains('Assigned by Hana'));
    final occ = await staff.occurrenceOf(task.id);
    expect(staff.gateway.forOccurrence(occ.id), isNotEmpty); // reminder
    final note = staff.gateway.shown.single;
    expect(note.title, 'New task from Hana');
    expect(note.body, 'Count the stock');
    expect(note.payload, occ.id);

    // A second sync does not duplicate anything.
    await staff.team.sync();
    expect(await staff.liveTasks(), hasLength(1));
    expect(staff.gateway.shown, hasLength(1));
  });

  test('an assignment without a time becomes an all-day task', () async {
    await assignStock(minute: null);
    await staff.team.sync();
    final task = (await staff.liveTasks()).single;
    expect(task.isAllDay, isTrue);
    final occ = await staff.occurrenceOf(task.id);
    expect(staff.gateway.forOccurrence(occ.id), isEmpty);
  });

  test('done on the timeline asks for a report; the admin approves it',
      () async {
    final (id, occ) = await doneOnTimeline();

    // Nothing is sent yet: the task waits for its report.
    var row = await staff.assignment(id);
    expect(row.needsReport, isTrue);
    expect(row.status, 'assigned');
    final ask = staff.gateway.shown.last;
    expect(ask.title, 'Write a short report to finish');
    expect(ask.payload, 'assignment:$id');

    await staff.team.submit(id, 'Counted 140 boxes');
    row = await staff.assignment(id);
    expect((row.status, row.report, row.needsReport, row.pendingStatus),
        ('submitted', 'Counted 140 boxes', false, null));
    expect((await staff.occurrenceOf(occ.taskId)).status, 'done');

    await boss.team.sync();
    expect((await boss.assignment(id)).status, 'submitted');
    final told = boss.gateway.shown.last;
    expect(told.title, 'Bekele sent a report');
    expect(told.body, 'Count the stock\n“Counted 140 boxes”');
    expect(told.payload, 'assignment:$id');

    await boss.team.review(id, approve: true, note: 'Thanks');
    await staff.team.sync();
    row = await staff.assignment(id);
    expect((row.status, row.reviewNote, row.reviewerName), ('approved', 'Thanks', 'Hana'));
    expect(row.approvedAt, isNotNull);
    expect(staff.gateway.shown.last.title, 'Approved ✅');
    expect((await staff.occurrenceOf(occ.taskId)).status, 'done');
  });

  test('a report sent back reopens the task with the reason', () async {
    final (id, occ) = await doneOnTimeline();
    await staff.team.submit(id, 'Done');
    await boss.team.sync();

    await expectLater(boss.team.review(id, approve: false), throwsArgumentError);
    await boss.team.review(id, approve: false, note: 'Shelf C is missing');
    await staff.team.sync();
    final row = await staff.assignment(id);
    expect((row.status, row.reviewNote, row.needsReport),
        ('returned', 'Shelf C is missing', false));
    expect((await staff.occurrenceOf(occ.taskId)).status, 'pending');
    final told = staff.gateway.shown.last;
    expect(told.title, 'Sent back by Hana');
    expect(told.body, contains('Shelf C is missing'));

    // Fixed and sent again.
    await staff.team.submit(id, 'Shelf C counted too');
    await boss.team.sync();
    expect((await boss.assignment(id)).report, 'Shelf C counted too');
  });

  test('undo on the timeline: before the report, and after it', () async {
    final (id, occ) = await doneOnTimeline();
    await staff.tasks.setStatus(occ.id, OccurrenceStatus.pending);
    expect((await staff.assignment(id)).needsReport, isFalse);

    await staff.team.submit(id, 'Done');
    // Taking it back while the admin has not looked yet.
    await staff.tasks.setStatus(occ.id, OccurrenceStatus.pending);
    expect((await staff.assignment(id)).status, 'in_progress');
    await boss.team.sync();
    expect((await boss.assignment(id)).status, 'in_progress');
  });

  test('a report written offline is queued and sent on the next sync', () async {
    final (id, _) = await doneOnTimeline();

    server.online = false;
    await staff.team.submit(id, 'Counted');
    final queued = await staff.assignment(id);
    expect(queued.status, 'submitted'); // shown at once
    expect(queued.pendingStatus, 'submitted');

    server.online = true;
    await staff.team.sync();
    expect((await staff.assignment(id)).pendingStatus, isNull);
    await boss.team.sync();
    expect((await boss.assignment(id)).status, 'submitted');
  });

  test('checklist ticks work offline and start the task', () async {
    final id = await assignStock(steps: ['Shelf A', 'Shelf B']);
    await staff.team.sync();
    final steps = (await staff.assignment(id)).checklistItems;
    expect([for (final s in steps) s.text], ['Shelf A', 'Shelf B']);

    server.online = false;
    await staff.team.tick(id, steps.first.id, true);
    var row = await staff.assignment(id);
    expect(row.checklistItems.first.done, isTrue);
    expect(row.status, 'in_progress');
    expect(row.pendingTicks, isNotNull);

    server.online = true;
    await staff.team.sync();
    row = await staff.assignment(id);
    expect(row.pendingTicks, isNull);
    expect([for (final s in row.checklistItems) s.done], [true, false]);
    await boss.team.sync();
    final seen = await boss.assignment(id);
    expect(seen.status, 'in_progress');
    expect([for (final s in seen.checklistItems) s.done], [true, false]);
  });

  test('proof photos reach the admin', () async {
    final id = await assignStock();
    await staff.team.sync();
    await staff.team.addPhoto(id, png, mimeType: 'image/png');
    expect((await staff.assignment(id)).photoRefs, hasLength(1));

    await boss.team.sync();
    final photos = (await boss.assignment(id)).photoRefs;
    expect(photos.single.type, 'image/png');
    expect(await boss.team.photo(id, photos.single.id), png);

    await staff.team.deletePhoto(id, photos.single.id);
    expect((await staff.assignment(id)).photoRefs, isEmpty);
  });

  test('one task for several people: each gets their own copy', () async {
    final sara = await phone();
    await sara.signIn('sara@example.com');
    await sara.team.joinTeam((await boss.teamRow()).inviteCode!, displayName: 'Sara');
    await boss.team.sync();

    await boss.team.assign(
      assigneeIds: [await memberId(boss, 'Bekele'), await memberId(boss, 'Sara')],
      title: 'Decorate the hall',
      dueDate: LocalDate(2026, 11, 4),
    );
    expect(await boss.team.watchAssignments().first, hasLength(2));
    await staff.team.sync();
    await sara.team.sync();
    expect((await staff.liveTasks()).single.title, 'Decorate the hall');
    expect((await sara.liveTasks()).single.title, 'Decorate the hall');
    expect(await staff.team.watchAssignments().first, hasLength(1));
  });

  test("an admin's edit moves the member's task", () async {
    final id = await assignStock();
    await staff.team.sync();
    final org = (await boss.teamRow()).id;
    await boss.api('PATCH', 'v1/orgs/$org/assignments/$id',
        body: {'title': 'Count the stock again', 'dueMinute': 14 * 60});

    await staff.team.sync();
    final task = (await staff.liveTasks()).single;
    expect(task.title, 'Count the stock again');
    expect(task.startMinute, 14 * 60);
  });

  test('declining with a note skips the task and tells the admin', () async {
    final id = await assignStock();
    await staff.team.sync();
    final task = (await staff.liveTasks()).single;

    await staff.team.decline(id, note: 'Out sick');
    expect((await staff.occurrenceOf(task.id)).status, 'skipped');

    await boss.team.sync();
    expect((await boss.assignment(id)).note, 'Out sick');
    final shown = boss.gateway.shown.last;
    expect(shown.title, 'Bekele declined');
    expect(shown.body, contains('Out sick'));

    await boss.team.setAdminStatus(id, AssignmentStatus.assigned); // reopen
    await staff.team.sync();
    expect((await staff.occurrenceOf(task.id)).status, 'pending');
  });

  test('a cancelled assignment removes the task from the member', () async {
    final id = await assignStock();
    await staff.team.sync();
    await boss.team.setAdminStatus(id, AssignmentStatus.cancelled);

    await staff.team.sync();
    expect(await staff.liveTasks(), isEmpty);
    expect((await staff.assignment(id)).status, 'cancelled');
    expect(staff.gateway.shown.last.title, 'Task cancelled');
  });

  test('a change the server refuses is replaced by its state', () async {
    final (id, _) = await doneOnTimeline();
    server.online = false;
    await staff.team.submit(id, 'Done');
    server.online = true;
    // Meanwhile the admin calls the task off.
    await boss.team.setAdminStatus(id, AssignmentStatus.cancelled);

    await staff.team.sync();
    final row = await staff.assignment(id);
    expect((row.status, row.pendingStatus), ('cancelled', null));
    expect(await staff.liveTasks(), isEmpty);
  });

  test('a removed member keeps their tasks but leaves the team', () async {
    await assignStock();
    await staff.team.sync();
    await boss.team.removeMember(await memberId(boss, 'Bekele'));

    await staff.team.sync();
    expect(await staff.team.watchTeam().first, isNull);
    expect(await staff.team.watchAssignments().first, isEmpty);
    expect(staff.gateway.shown.last.title, 'You are no longer in Bole branch');
    final tasks = await staff.db.select(staff.db.tasks).get();
    expect(tasks.single.assignmentId, isNull);
  });

  test('a member made admin sees the whole team; demoted, only their own',
      () async {
    final sara = await phone();
    await sara.signIn('sara@example.com');
    await sara.team.joinTeam((await boss.teamRow()).inviteCode!, displayName: 'Sara');
    await boss.team.sync();
    await assignStock(); // for Bekele
    final org = (await boss.teamRow()).id;
    final saraId = await memberId(boss, 'Sara');

    await boss.api('PATCH', 'v1/orgs/$org/members/$saraId', body: {'role': 'admin'});
    await sara.team.sync();
    expect((await sara.teamRow()).isAdmin, isTrue);
    expect(await sara.team.watchAssignments().first, hasLength(1));

    await boss.api('PATCH', 'v1/orgs/$org/members/$saraId', body: {'role': 'member'});
    await sara.team.sync();
    expect((await sara.teamRow()).role, 'member');
    expect(await sara.team.watchAssignments().first, isEmpty);
  });

  test('the owner deleting the team clears both phones', () async {
    await boss.team.leave();
    expect(await boss.team.watchTeam().first, isNull);
    await staff.team.sync();
    expect(await staff.team.watchTeam().first, isNull);
  });

  // ---------------------------------------------------------------- accounts

  test('without an account, sync does nothing and teams need sign-in',
      () async {
    final other = await phone();
    expect(await other.team.account(), isNull);
    await other.team.sync(); // no error, no calls that need an account
    await expectLater(other.team.joinTeam('ABCD2345', displayName: 'X'),
        throwsA(isA<RelayException>().having((e) => e.needsLogin, 'needsLogin', true)));
  });

  test('a wrong code does not sign in', () async {
    final other = await phone();
    await other.team.requestCode('x@example.com');
    final wrong = server.mail.codeFor('x@example.com') == '000000' ? '111111' : '000000';
    await expectLater(other.team.verifyCode('x@example.com', wrong),
        throwsA(isA<RelayException>().having((e) => e.code, 'code', 'wrong_code')));
    expect(await other.team.account(), isNull);
  });

  test('signing in on a new phone restores the team and open tasks', () async {
    await assignStock();
    await staff.team.sync();

    final newPhone = await phone();
    await newPhone.signIn('bekele@example.com');

    final team = await newPhone.teamRow();
    expect(team.name, 'Bole branch');
    expect(team.role, 'member');
    expect((await newPhone.liveTasks()).single.title, 'Count the stock');
    expect(newPhone.gateway.shown, isEmpty); // a restore is quiet
    expect((await newPhone.team.account())!.email, 'bekele@example.com');
  });

  test('sign out then back in relinks tasks instead of duplicating them',
      () async {
    final id = await assignStock();
    await staff.team.sync();
    await staff.team.signOut();
    expect(await staff.team.account(), isNull);
    expect(await staff.team.watchTeam().first, isNull);
    expect(await staff.liveTasks(), hasLength(1)); // tasks stay

    await staff.signIn('bekele@example.com');
    final tasks = await staff.liveTasks();
    expect(tasks, hasLength(1));
    expect(tasks.single.assignmentId, id);

    // And finishing it still reaches the admin.
    final occ = await staff.occurrenceOf(tasks.single.id);
    await staff.tasks.setStatus(occ.id, OccurrenceStatus.done);
    await staff.team.submit(id, 'Done');
    await boss.team.sync();
    expect((await boss.assignment(id)).status, 'submitted');
  });

  test('signed out elsewhere: the next sync forgets the account', () async {
    final other = await phone();
    await other.signIn('bekele@example.com');
    await other.team.deleteAccount();
    await staff.team.sync();
    expect(await staff.team.account(), isNull);
    expect(await staff.team.watchTeam().first, isNull);
  });

  test('the roster carries emails', () async {
    final members = await boss.team.watchMembers().first;
    expect({for (final m in members) m.name: m.email},
        {'Hana': 'hana@example.com', 'Bekele': 'bekele@example.com'});
  });

  test('deleting the owner account closes the team', () async {
    await boss.team.deleteAccount();
    expect(await boss.team.account(), isNull);
    expect(await boss.team.watchTeam().first, isNull);
  });

  // ------------------------------------------------------------------ stats

  test('performance: approved, on time, in review, overdue and upcoming',
      () async {
    final location = tz.getLocation(zone);
    AssignmentRow row(String id, String date, String status,
            {int? minute, DateTime? handedIn, String who = 'm1'}) =>
        AssignmentRow(
          id: id,
          teamId: 't',
          assigneeId: who,
          assigneeName: who == 'm1' ? 'Bekele' : 'Sara',
          creatorName: 'Hana',
          title: id,
          dueDate: date,
          dueMinute: minute,
          durationMin: 30,
          priority: 'normal',
          status: status,
          completedAt: handedIn,
          updatedAt: DateTime.utc(2026, 11, 1),
          checklist: '[]',
          photos: '[]',
          needsReport: false,
        );
    final members = [
      const TeamMemberRow(
          id: 'm1', teamId: 't', name: 'Bekele', role: 'member', telegramLinked: false, pending: false),
      const TeamMemberRow(
          id: 'm2', teamId: 't', name: 'Sara', role: 'member', telegramLinked: false, pending: false),
    ];
    // Now: 2026-11-10 12:00 in Addis Ababa (09:00 UTC).
    final now = tz.TZDateTime(location, 2026, 11, 10, 12);
    final rows = [
      // Due 9:00–9:30 on Nov 8, handed in at 09:10 local: on time.
      row('a', '2026-11-08', 'approved', minute: 9 * 60, handedIn: DateTime.utc(2026, 11, 8, 6, 10)),
      // All day Nov 9, handed in the next morning: late.
      row('b', '2026-11-09', 'approved', handedIn: DateTime.utc(2026, 11, 10, 5)),
      row('c', '2026-11-09', 'assigned'), // overdue
      row('d', '2026-11-12', 'assigned'), // upcoming
      row('e', '2026-11-09', 'cancelled'), // ignored
      row('f', '2026-10-01', 'approved', handedIn: DateTime.utc(2026, 10, 1)), // outside 7 days
      row('h', '2026-11-09', 'submitted', handedIn: DateTime.utc(2026, 11, 9, 8)), // in review
      row('i', '2026-11-08', 'returned'), // overdue again
      row('g', '2026-11-09', 'declined', who: 'm2'),
    ];
    final week = computeTeamStats(rows, members, period: StatsPeriod.week, now: now);
    final bekele = week.first;
    expect(bekele.name, 'Bekele');
    expect(
        (bekele.total, bekele.done, bekele.onTime, bekele.inReview, bekele.overdue,
            bekele.upcoming),
        (6, 2, 1, 1, 2, 1));
    expect(bekele.completionRate, closeTo(2 / 4, 1e-9));
    expect(bekele.onTimeRate, 0.5);
    final sara = week.last;
    expect((sara.declined, sara.done, sara.onTimeRate), (1, 0, null));

    final year = computeTeamStats(rows, members, period: StatsPeriod.year, now: now);
    expect(year.first.done, 3);
  });

  test('the API paths the app uses exist on the server', () async {
    // A guard against the app and server drifting apart again.
    final org = (await boss.teamRow()).id;
    final r = await boss.api('GET', 'v1/orgs/$org');
    expect((r['org'] as Map)['id'], org);
    expect(jsonEncode(await boss.api('GET', 'v1/me')), contains('"orgs"'));
  });
}
