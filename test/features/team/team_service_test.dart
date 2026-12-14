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

/// An in-memory stand-in for the Trackie server's team API, with the same
/// permission rules (server/caregiver_relay/lib/src/teams.dart).
class FakeTeamServer {
  bool online = true;
  int seq = 0;
  int _ids = 0;
  String? teamId;
  String teamName = '';
  String code = 'ABCD2345';
  final members = <String, Map<String, Object?>>{}; // memberId -> member
  final assignments = <String, Map<String, Object?>>{};
  final accounts = <String, String>{}; // accountId -> email
  final signedIn = <String, String>{}; // deviceId -> accountId
  final inbox = <String, String>{}; // email -> last code

  String _id(String prefix) => '$prefix-${++_ids}';
}

class FakeTeamClient implements TeamClient {
  FakeTeamClient(this.server, this.deviceId);

  final FakeTeamServer server;
  final String deviceId;

  void _check() {
    if (!server.online) throw const RelayException('offline');
  }

  String _account() {
    _check();
    final id = server.signedIn[deviceId];
    if (id == null) {
      throw const RelayException('sign in', status: 401, code: 'login_required');
    }
    return id;
  }

  MapEntry<String, Map<String, Object?>> _me(String teamId) {
    final account = _account();
    if (teamId != server.teamId) throw const RelayException('gone', status: 404);
    final me = server.members.entries
        .where((e) => e.value['accountId'] == account)
        .firstOrNull;
    if (me == null) throw const RelayException('not a member', status: 403);
    return me;
  }

  Map<String, Object?> _team(bool manager) => {
        'id': server.teamId,
        'name': server.teamName,
        if (manager) 'inviteCode': server.code,
      };

  Map<String, Object?> _member(String id) => {
        'id': id,
        'name': server.members[id]!['name'],
        'role': server.members[id]!['role'],
        'email': server.accounts[server.members[id]!['accountId']],
        'telegramLinked': false,
      };

  @override
  Future<RelayDevice> registerDevice() async {
    _check();
    return RelayDevice(deviceId, 'secret');
  }

  @override
  Future<void> requestLoginCode(RelayDevice device,
      {required String email, required String language}) async {
    _check();
    server.inbox[email.toLowerCase()] = '${123456 + server.inbox.length}';
  }

  @override
  Future<Map<String, Object?>> verifyLoginCode(RelayDevice device,
      {required String email, required String code}) async {
    _check();
    final address = email.toLowerCase();
    if (server.inbox[address] != code) {
      throw const RelayException('wrong', status: 400, code: 'wrong_code');
    }
    server.inbox.remove(address);
    var id = server.accounts.entries
        .where((e) => e.value == address)
        .firstOrNull
        ?.key;
    id ??= server._id('acct');
    server.accounts[id] = address;
    server.signedIn[deviceId] = id;
    return {
      'account': {'id': id, 'email': address}
    };
  }

  @override
  Future<Map<String, Object?>> me(RelayDevice device) async {
    final account = _account();
    return {
      'account': {'id': account, 'email': server.accounts[account]},
      'teams': [
        for (final e in server.members.entries)
          if (e.value['accountId'] == account && server.teamId != null)
            {'team': _team(e.value['role'] == 'manager'), 'me': _member(e.key)},
      ],
    };
  }

  @override
  Future<void> logout(RelayDevice device) async {
    _check();
    server.signedIn.remove(deviceId);
  }

  @override
  Future<void> deleteAccount(RelayDevice device) async {
    final account = _account();
    server.accounts.remove(account);
    server.signedIn.removeWhere((_, a) => a == account);
    server.members.removeWhere((_, m) => m['accountId'] == account);
  }

  @override
  Future<Map<String, Object?>> createTeam(RelayDevice device,
      {required String name,
      required String displayName,
      required String language}) async {
    final account = _account();
    server.teamId = server._id('team');
    server.teamName = name;
    final id = server._id('m');
    server.members[id] = {'accountId': account, 'name': displayName, 'role': 'manager'};
    return {'team': _team(true), 'me': _member(id)};
  }

  @override
  Future<Map<String, Object?>> joinTeam(RelayDevice device,
      {required String code,
      required String displayName,
      required String language}) async {
    final account = _account();
    if (code.toUpperCase() != server.code) {
      throw const RelayException('bad code', status: 404);
    }
    final id = server._id('m');
    server.members[id] = {'accountId': account, 'name': displayName, 'role': 'member'};
    return {'team': _team(false), 'me': _member(id)};
  }

  @override
  Future<Map<String, Object?>> getTeam(RelayDevice device, String teamId) async {
    final me = _me(teamId);
    return {
      'team': _team(me.value['role'] == 'manager'),
      'me': _member(me.key),
      'members': [for (final id in server.members.keys) _member(id)],
    };
  }

  @override
  Future<void> deleteTeam(RelayDevice device, String teamId) async {
    _me(teamId);
    server.teamId = null;
    server.members.clear();
  }

  @override
  Future<String> rotateInvite(RelayDevice device, String teamId) async {
    _me(teamId);
    return server.code = 'NEWC0DE9';
  }

  @override
  Future<void> removeMember(RelayDevice device, String teamId, String memberId) async {
    _me(teamId);
    server.members.remove(memberId);
    for (final a in server.assignments.values) {
      if (a['assigneeId'] == memberId && a['status'] == 'assigned') {
        a['status'] = 'cancelled';
        a['seq'] = ++server.seq;
      }
    }
  }

  @override
  Future<String> telegramLink(RelayDevice device, String teamId) async {
    _me(teamId);
    return 'https://t.me/bot?start=x';
  }

  @override
  Future<Map<String, Object?>> createAssignment(
      RelayDevice device, String teamId, Map<String, Object?> body) async {
    final me = _me(teamId);
    if (me.value['role'] != 'manager') throw const RelayException('no', status: 403);
    final assignee = server.members[body['assigneeId']]!;
    final id = server._id('a');
    server.assignments[id] = {
      ...body,
      'id': id,
      'teamId': teamId,
      'assigneeName': assignee['name'],
      'creatorName': me.value['name'],
      'status': 'assigned',
      'note': null,
      'updatedAt': '2026-11-03T04:00:00.000Z',
      'completedAt': null,
      'seq': ++server.seq,
    };
    return {...server.assignments[id]!};
  }

  @override
  Future<Map<String, Object?>> assignments(RelayDevice device, String teamId,
      {required int since}) async {
    final me = _me(teamId);
    final manager = me.value['role'] == 'manager';
    return {
      'assignments': [
        for (final a in server.assignments.values)
          if ((a['seq'] as int) > since && (manager || a['assigneeId'] == me.key))
            {...a},
      ],
      'seq': server.seq,
    };
  }

  @override
  Future<Map<String, Object?>> setStatus(
      RelayDevice device, String teamId, String assignmentId,
      {required String status, String? note}) async {
    final me = _me(teamId);
    final a = server.assignments[assignmentId];
    if (a == null) throw const RelayException('no such', status: 404);
    final assignee = a['assigneeId'] == me.key;
    final manager = me.value['role'] == 'manager';
    final allowed = (assignee &&
            const {'done', 'declined', 'assigned'}.contains(status) &&
            a['status'] != 'cancelled') ||
        (manager && const {'cancelled', 'assigned'}.contains(status));
    if (!allowed) throw const RelayException('not allowed', status: 403);
    a['status'] = status;
    if (note != null) a['note'] = note;
    a['completedAt'] = status == 'done' ? '2026-11-03T05:00:00.000Z' : null;
    a['seq'] = ++server.seq;
    return {...a};
  }
}

/// One phone: its own database, tasks and team service.
class Phone {
  Phone(FakeTeamServer server, String deviceId, DateTime Function() clock)
      : db = AppDatabase(DatabaseConnection(NativeDatabase.memory(),
            closeStreamsSynchronously: true)),
        gateway = FakeNotificationGateway() {
    tasks = TaskRepository(db, ReminderScheduler(db, gateway), clock: clock);
    team = TeamService(db, FakeTeamClient(server, deviceId), tasks, gateway,
        clock: clock);
    tasks.onStatusChanged = team.onOccurrenceStatus;
  }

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

  /// Signs in as [email] with the code the fake server "emailed".
  Future<void> signIn(FakeTeamServer server, String email) async {
    await team.requestCode(email);
    await team.verifyCode(email, server.inbox[email.toLowerCase()]!);
  }
}

void main() {
  setUpAll(() {
    tzdata.initializeTimeZones();
    // Two phones, two separate in-memory databases.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  late FakeTeamServer server;
  late Phone boss;
  late Phone staff;
  // 2026-11-03 07:00 in Addis Ababa.
  var now = DateTime.utc(2026, 11, 3, 4);

  setUp(() async {
    now = DateTime.utc(2026, 11, 3, 4);
    server = FakeTeamServer();
    boss = Phone(server, 'dev-boss', () => now);
    staff = Phone(server, 'dev-staff', () => now);
    await boss.tasks.ensureLocalUser(zone);
    await staff.tasks.ensureLocalUser(zone);
    await boss.signIn(server, 'hana@example.com');
    await staff.signIn(server, 'Bekele@example.com');
    await boss.team.createTeam('Bole branch', displayName: 'Hana');
    await staff.team.joinTeam('abcd2345', displayName: 'Bekele');
    await boss.team.sync();
  });

  tearDown(() async {
    await boss.db.close();
    await staff.db.close();
  });

  Future<String> assignReport({int? minute = 9 * 60}) async {
    final members = await boss.team.watchMembers().first;
    final bekele = members.firstWhere((m) => m.name == 'Bekele');
    await boss.team.assign(
      assigneeId: bekele.id,
      title: 'Count the stock',
      notes: 'Shelves A–C',
      dueDate: LocalDate(2026, 11, 3),
      dueMinute: minute,
    );
    return server.assignments.keys.last;
  }

  test('create and join: roles, roster and invite code', () async {
    final bossTeam = await boss.team.watchTeam().first;
    final staffTeam = await staff.team.watchTeam().first;
    expect(bossTeam!.role, 'manager');
    expect(bossTeam.inviteCode, 'ABCD2345');
    expect(staffTeam!.role, 'member');
    expect(staffTeam.inviteCode, isNull);
    final names = [for (final m in await boss.team.watchMembers().first) m.name];
    expect(names, ['Hana', 'Bekele']); // manager first
  });

  test('a wrong invite code is refused', () async {
    final other = Phone(server, 'dev-other', () => now);
    await other.tasks.ensureLocalUser(zone);
    await other.signIn(server, 'other@example.com');
    await expectLater(other.team.joinTeam('NOPE', displayName: 'X'),
        throwsA(isA<RelayException>().having((e) => e.isGone, 'isGone', true)));
    expect(await other.team.watchTeam().first, isNull);
    await other.db.close();
  });

  test('an assignment arrives as a task with a reminder and a notification',
      () async {
    await assignReport();
    await staff.team.sync();

    final tasks = await staff.liveTasks();
    expect(tasks, hasLength(1));
    final task = tasks.single;
    expect(task.title, 'Count the stock');
    expect(task.assignmentId, server.assignments.keys.single);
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
    await assignReport(minute: null);
    await staff.team.sync();
    final task = (await staff.liveTasks()).single;
    expect(task.isAllDay, isTrue);
    final occ = await staff.occurrenceOf(task.id);
    expect(staff.gateway.forOccurrence(occ.id), isEmpty);
  });

  test('marking the task done reports to the manager', () async {
    final id = await assignReport();
    await staff.team.sync();
    final task = (await staff.liveTasks()).single;
    final occ = await staff.occurrenceOf(task.id);

    // Done from the timeline or the notification button, like any task.
    await staff.tasks.setStatus(occ.id, OccurrenceStatus.done);
    expect(server.assignments[id]!['status'], 'done');
    expect((await staff.assignment(id)).pendingStatus, isNull);

    await boss.team.sync();
    expect((await boss.assignment(id)).status, 'done');
    final shown = boss.gateway.shown.single;
    expect(shown.title, 'Bekele completed ✅');
    expect(shown.body, 'Count the stock');

    // Undo on the phone reopens it for the manager too.
    await staff.tasks.setStatus(occ.id, OccurrenceStatus.pending);
    expect(server.assignments[id]!['status'], 'assigned');
  });

  test('done while offline is queued and sent on the next sync', () async {
    final id = await assignReport();
    await staff.team.sync();
    final occ = await staff.occurrenceOf((await staff.liveTasks()).single.id);

    server.online = false;
    await staff.tasks.setStatus(occ.id, OccurrenceStatus.done);
    final queued = await staff.assignment(id);
    expect(queued.status, 'done'); // shown as done at once
    expect(queued.pendingStatus, 'done');
    expect(server.assignments[id]!['status'], 'assigned');

    server.online = true;
    await staff.team.sync();
    expect(server.assignments[id]!['status'], 'done');
    expect((await staff.assignment(id)).pendingStatus, isNull);
  });

  test('declining with a note skips the task and tells the manager', () async {
    final id = await assignReport();
    await staff.team.sync();
    final task = (await staff.liveTasks()).single;

    await staff.team.respond(id, AssignmentStatus.declined, note: 'Out sick');
    expect((await staff.occurrenceOf(task.id)).status, 'skipped');
    expect(server.assignments[id]!['note'], 'Out sick');

    await boss.team.sync();
    final shown = boss.gateway.shown.single;
    expect(shown.title, 'Bekele declined');
    expect(shown.body, contains('Out sick'));
  });

  test('a cancelled assignment removes the task from the member', () async {
    final id = await assignReport();
    await staff.team.sync();
    await boss.team.setManagerStatus(id, AssignmentStatus.cancelled);

    await staff.team.sync();
    expect(await staff.liveTasks(), isEmpty);
    expect((await staff.assignment(id)).status, 'cancelled');
    expect(staff.gateway.shown.last.title, 'Task cancelled');
  });

  test('a removed member keeps their tasks but leaves the team', () async {
    await assignReport();
    await staff.team.sync();
    final bekele = (await boss.team.watchMembers().first)
        .firstWhere((m) => m.name == 'Bekele');
    await boss.team.removeMember(bekele.id);

    await staff.team.sync();
    expect(await staff.team.watchTeam().first, isNull);
    expect(await staff.team.watchAssignments().first, isEmpty);
    expect(staff.gateway.shown.last.title, 'You are no longer in Bole branch');
    final tasks = await staff.db.select(staff.db.tasks).get();
    expect(tasks.single.assignmentId, isNull);
  });

  test('the manager deleting the team clears both phones', () async {
    await boss.team.leave();
    expect(await boss.team.watchTeam().first, isNull);
    await staff.team.sync();
    expect(await staff.team.watchTeam().first, isNull);
  });

  // ---------------------------------------------------------------- accounts

  test('without an account, sync does nothing and teams need sign-in',
      () async {
    final other = Phone(server, 'dev-new', () => now);
    await other.tasks.ensureLocalUser(zone);
    expect(await other.team.account(), isNull);
    await other.team.sync(); // no error, no calls that need an account
    await expectLater(other.team.joinTeam('ABCD2345', displayName: 'X'),
        throwsA(isA<RelayException>().having((e) => e.needsLogin, 'needsLogin', true)));
    await other.db.close();
  });

  test('a wrong code does not sign in', () async {
    final other = Phone(server, 'dev-new', () => now);
    await other.tasks.ensureLocalUser(zone);
    await other.team.requestCode('x@example.com');
    await expectLater(other.team.verifyCode('x@example.com', '000000'),
        throwsA(isA<RelayException>().having((e) => e.code, 'code', 'wrong_code')));
    expect(await other.team.account(), isNull);
    await other.db.close();
  });

  test('signing in on a new phone restores the team and open tasks', () async {
    await assignReport();
    await staff.team.sync();

    final newPhone = Phone(server, 'dev-staff-2', () => now);
    await newPhone.tasks.ensureLocalUser(zone);
    await newPhone.signIn(server, 'bekele@example.com');

    final team = await newPhone.team.watchTeam().first;
    expect(team!.name, 'Bole branch');
    expect(team.role, 'member');
    expect((await newPhone.liveTasks()).single.title, 'Count the stock');
    expect(newPhone.gateway.shown, isEmpty); // a restore is quiet
    expect((await newPhone.team.account())!.email, 'bekele@example.com');
    await newPhone.db.close();
  });

  test('sign out then back in relinks tasks instead of duplicating them',
      () async {
    final id = await assignReport();
    await staff.team.sync();
    await staff.team.signOut();
    expect(await staff.team.account(), isNull);
    expect(await staff.team.watchTeam().first, isNull);
    expect(await staff.liveTasks(), hasLength(1)); // tasks stay

    await staff.signIn(server, 'bekele@example.com');
    final tasks = await staff.liveTasks();
    expect(tasks, hasLength(1));
    expect(tasks.single.assignmentId, id);

    // And completing it still reaches the manager.
    final occ = await staff.occurrenceOf(tasks.single.id);
    await staff.tasks.setStatus(occ.id, OccurrenceStatus.done);
    expect(server.assignments[id]!['status'], 'done');
  });

  test('signed out elsewhere: the next sync forgets the account', () async {
    server.signedIn.remove('dev-staff');
    await staff.team.sync();
    expect(await staff.team.account(), isNull);
    expect(await staff.team.watchTeam().first, isNull);
  });

  test('the roster carries emails', () async {
    final members = await boss.team.watchMembers().first;
    expect({for (final m in members) m.name: m.email},
        {'Hana': 'hana@example.com', 'Bekele': 'bekele@example.com'});
  });

  test('deleting the manager account closes the team', () async {
    await boss.team.deleteAccount();
    expect(await boss.team.account(), isNull);
    expect(await boss.team.watchTeam().first, isNull);
  });

  // ------------------------------------------------------------------ stats

  test('performance: done, on time, overdue and upcoming per person', () async {
    final location = tz.getLocation(zone);
    AssignmentRow row(String id, String date, String status,
            {int? minute, DateTime? completedAt, String who = 'm1'}) =>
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
          completedAt: completedAt,
          updatedAt: DateTime.utc(2026, 11, 1),
        );
    final members = [
      const TeamMemberRow(id: 'm1', teamId: 't', name: 'Bekele', role: 'member', telegramLinked: false),
      const TeamMemberRow(id: 'm2', teamId: 't', name: 'Sara', role: 'member', telegramLinked: false),
    ];
    // Now: 2026-11-10 12:00 in Addis Ababa (09:00 UTC).
    final now = tz.TZDateTime(location, 2026, 11, 10, 12);
    final rows = [
      // Due 9:00–9:30 on Nov 8, done at 09:10 local: on time.
      row('a', '2026-11-08', 'done', minute: 9 * 60, completedAt: DateTime.utc(2026, 11, 8, 6, 10)),
      // All day Nov 9, done the next morning: late.
      row('b', '2026-11-09', 'done', completedAt: DateTime.utc(2026, 11, 10, 5)),
      row('c', '2026-11-09', 'assigned'), // overdue
      row('d', '2026-11-12', 'assigned'), // upcoming
      row('e', '2026-11-09', 'cancelled'), // ignored
      row('f', '2026-10-01', 'done', completedAt: DateTime.utc(2026, 10, 1)), // outside 7 days
      row('g', '2026-11-09', 'declined', who: 'm2'),
    ];
    final week = computeTeamStats(rows, members, period: StatsPeriod.week, now: now);
    final bekele = week.first;
    expect(bekele.name, 'Bekele');
    expect((bekele.total, bekele.done, bekele.onTime, bekele.overdue, bekele.upcoming),
        (4, 2, 1, 1, 1));
    expect(bekele.completionRate, closeTo(2 / 3, 1e-9));
    expect(bekele.onTimeRate, 0.5);
    final sara = week.last;
    expect((sara.declined, sara.done, sara.onTimeRate), (1, 0, null));

    final year = computeTeamStats(rows, members, period: StatsPeriod.year, now: now);
    expect(year.first.done, 3);
  });
}
