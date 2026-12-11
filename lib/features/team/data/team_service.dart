import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/notifications/notification_gateway.dart';
import '../../../core/server/trackie_server.dart';
import '../../../core/utils/local_date.dart';
import '../../tasks/data/task_repository.dart';
import '../../tasks/domain/scheduling.dart';
import '../../tasks/domain/task_draft.dart';
import 'team_client.dart';

/// Status of a team assignment.
enum AssignmentStatus { assigned, done, declined, cancelled }

/// The email account this phone is signed in to for team mode.
class TeamAccount {
  const TeamAccount(this.id, this.email);
  final String id;
  final String email;
}

/// Team mode: a manager assigns tasks to members of their team; each
/// member's phone turns an assignment into an ordinary Trackie task (with
/// reminders), and marking that task done reports back to the manager.
///
/// The Trackie server holds the team; this phone keeps a mirror
/// (`teams`, `team_members`, `assignments`) so everything works offline.
/// [sync] runs with maintenance (app start and resume, the background job)
/// and when the team screen is open. A member's status changes wait in
/// the outbox (`pendingStatus`) until the server accepts them. Instant
/// updates go through the Telegram bot for those who link it.
///
/// Team mode needs an email account: membership and history belong to the
/// person, not the phone, so signing in on a new phone restores the team.
class TeamService {
  TeamService(
    this._db,
    this._client,
    this._tasks,
    this._notifications, {
    DateTime Function()? clock,
  }) : _clock = clock ?? (() => DateTime.now().toUtc());

  final AppDatabase _db;

  /// Null when this build has no server configured.
  final TeamClient? _client;
  final TaskRepository _tasks;
  final NotificationGateway _notifications;
  final DateTime Function() _clock;

  bool get available => _client != null;

  // --------------------------------------------------------------- account

  static const _accountIdKey = 'team_account_id';
  static const _accountEmailKey = 'team_account_email';

  /// The signed-in account, or null.
  Stream<TeamAccount?> watchAccount() => (_db.select(_db.localPrefs)
        ..where((p) => p.key.isIn([_accountIdKey, _accountEmailKey])))
      .watch()
      .map(_accountFrom);

  Future<TeamAccount?> account() async => _accountFrom(await (_db.select(_db.localPrefs)
        ..where((p) => p.key.isIn([_accountIdKey, _accountEmailKey])))
      .get());

  static TeamAccount? _accountFrom(List<LocalPref> rows) {
    final map = {for (final r in rows) r.key: r.value};
    final id = map[_accountIdKey];
    final email = map[_accountEmailKey];
    return id == null || email == null ? null : TeamAccount(id, email);
  }

  /// Emails a sign-in code to [email].
  Future<void> requestCode(String email) async {
    final client = _requireClient();
    await client.requestLoginCode(await _device(client),
        email: email.trim(), language: await _language());
  }

  /// Checks the emailed code, then restores this account's team, if any.
  Future<void> verifyCode(String email, String code) async {
    final client = _requireClient();
    final device = await _device(client);
    final r = await client.verifyLoginCode(device, email: email.trim(), code: code.trim());
    final account = (r['account'] as Map).cast<String, Object?>();
    await _db.batch((b) => b.insertAllOnConflictUpdate(_db.localPrefs, [
          LocalPrefsCompanion.insert(key: _accountIdKey, value: account['id'] as String),
          LocalPrefsCompanion.insert(
              key: _accountEmailKey, value: account['email'] as String),
        ]));
    if (await _restoreMembership(client, device)) await sync(quiet: true);
  }

  /// Adopts the account's team from the server, if it has one.
  Future<bool> _restoreMembership(TeamClient client, RelayDevice device) async {
    final me = await client.me(device);
    final teams = (me['teams'] as List).cast<Map>();
    if (teams.isEmpty) return false;
    await _storeMembership(teams.first.cast<String, Object?>());
    return true;
  }

  /// Signs this phone out. Tasks stay on the phone; signing in again picks
  /// up the same team without duplicating them.
  Future<void> signOut() async {
    final client = _requireClient();
    try {
      await client.logout(await _device(client));
    } on RelayException catch (e) {
      if (!e.needsLogin) rethrow;
    }
    await _forgetAccount();
  }

  /// Deletes the account on the server. A manager's team is closed.
  Future<void> deleteAccount() async {
    final client = _requireClient();
    await client.deleteAccount(await _device(client));
    await _db.transaction(() async {
      await _clearLocal();
      await (_db.delete(_db.localPrefs)
            ..where((p) => p.key.isIn([_accountIdKey, _accountEmailKey])))
          .go();
    });
  }

  Future<void> _forgetAccount() => _db.transaction(() async {
        await _clearLocal(unlink: false);
        await (_db.delete(_db.localPrefs)
              ..where((p) => p.key.isIn([_accountIdKey, _accountEmailKey])))
            .go();
      });

  // ----------------------------------------------------------------- reads

  Stream<TeamRow?> watchTeam() =>
      (_db.select(_db.teams)..limit(1)).watchSingleOrNull();

  Stream<List<TeamMemberRow>> watchMembers() => (_db.select(_db.teamMembers)
        ..orderBy([
          (m) => OrderingTerm.desc(m.role.equals('manager')),
          (m) => OrderingTerm.asc(m.name),
        ]))
      .watch();

  /// Open ones first by due date, then the rest, newest first.
  Stream<List<AssignmentRow>> watchAssignments() =>
      (_db.select(_db.assignments)
            ..orderBy([
              (a) => OrderingTerm.desc(a.status.equals('assigned')),
              (a) => OrderingTerm.asc(a.dueDate),
              (a) => OrderingTerm.asc(a.dueMinute),
              (a) => OrderingTerm.desc(a.updatedAt),
            ]))
          .watch();

  Future<TeamRow?> _team() =>
      (_db.select(_db.teams)..limit(1)).getSingleOrNull();

  // ------------------------------------------------------------ membership

  /// Creates a team with this phone as its manager.
  Future<void> createTeam(String name, {required String displayName}) async {
    final client = _requireClient();
    final r = await client.createTeam(await _device(client),
        name: name.trim(),
        displayName: displayName.trim(),
        language: await _language());
    await _storeMembership(r);
    await sync(quiet: true);
  }

  /// Joins with a manager's invite code.
  Future<void> joinTeam(String code, {required String displayName}) async {
    final client = _requireClient();
    final r = await client.joinTeam(await _device(client),
        code: code.trim(),
        displayName: displayName.trim(),
        language: await _language());
    await _storeMembership(r);
    await sync(quiet: true);
  }

  Future<void> _storeMembership(Map<String, Object?> r) async {
    final team = (r['team'] as Map).cast<String, Object?>();
    final me = (r['me'] as Map).cast<String, Object?>();
    await _db.transaction(() async {
      // Tasks keep their links: after signing back in they are matched up
      // with their assignments again instead of being created twice.
      await _clearLocal(unlink: false);
      await _db.into(_db.teams).insert(TeamsCompanion.insert(
            id: team['id'] as String,
            name: team['name'] as String,
            role: me['role'] as String,
            memberId: me['id'] as String,
            inviteCode: Value(team['inviteCode'] as String?),
            joinedAt: _clock(),
          ));
      final user = await (_db.select(_db.users)..limit(1)).getSingle();
      if (user.displayName == null) {
        await _db.update(_db.users).write(
            UsersCompanion(displayName: Value(me['name'] as String)));
      }
    });
  }

  /// Leaves the team (a manager deletes it). Tasks already on this phone
  /// stay, no longer linked to the team.
  Future<void> leave() async {
    final client = _requireClient();
    final team = await _team();
    if (team == null) return;
    final device = await _device(client);
    try {
      if (team.role == 'manager') {
        await client.deleteTeam(device, team.id);
      } else {
        await client.removeMember(device, team.id, team.memberId);
      }
    } on RelayException catch (e) {
      if (!e.isGone) rethrow;
    }
    await _db.transaction(_clearLocal);
  }

  /// Forgets the team on this phone. [unlink] also detaches its tasks, so
  /// they become plain personal tasks.
  Future<void> _clearLocal({bool unlink = true}) async {
    if (unlink) {
      await _db.update(_db.tasks).write(const TasksCompanion(assignmentId: Value(null)));
    }
    await _db.delete(_db.assignments).go();
    await _db.delete(_db.teamMembers).go();
    await _db.delete(_db.teams).go();
  }

  Future<String> rotateInvite() async {
    final client = _requireClient();
    final team = (await _team())!;
    final code = await client.rotateInvite(await _device(client), team.id);
    await (_db.update(_db.teams)..where((t) => t.id.equals(team.id)))
        .write(TeamsCompanion(inviteCode: Value(code)));
    return code;
  }

  Future<void> removeMember(String memberId) async {
    final client = _requireClient();
    final team = (await _team())!;
    await client.removeMember(await _device(client), team.id, memberId);
    await sync();
  }

  /// Link to open in Telegram for instant updates.
  Future<String> telegramLink() async {
    final client = _requireClient();
    final team = (await _team())!;
    return client.telegramLink(await _device(client), team.id);
  }

  // ----------------------------------------------------------- assignments

  /// Manager: gives [assigneeId] a task.
  Future<void> assign({
    required String assigneeId,
    required String title,
    String? notes,
    required LocalDate dueDate,
    int? dueMinute,
    int durationMin = 30,
    Priority priority = Priority.normal,
  }) async {
    final client = _requireClient();
    final team = (await _team())!;
    final r = await client.createAssignment(await _device(client), team.id, {
      'assigneeId': assigneeId,
      'title': title.trim(),
      'notes': notes?.trim(),
      'dueDate': dueDate.toIso(),
      'dueMinute': dueMinute,
      'durationMin': durationMin,
      'priority': priority.name,
    });
    await _upsert(r);
  }

  /// Manager: cancels an assignment, or reopens a finished one.
  Future<void> setManagerStatus(String assignmentId, AssignmentStatus status) async {
    assert(status == AssignmentStatus.cancelled || status == AssignmentStatus.assigned);
    final client = _requireClient();
    final team = (await _team())!;
    final r = await client.setStatus(await _device(client), team.id, assignmentId,
        status: status.name);
    await _upsert(r);
  }

  /// Member: marks an assignment done, declines it, or reopens it, with an
  /// optional note for the manager. Applied locally at once (the task on
  /// this phone follows) and sent now or, offline, on the next sync.
  Future<void> respond(String assignmentId, AssignmentStatus status,
      {String? note}) async {
    assert(status != AssignmentStatus.cancelled);
    final row = await (_db.select(_db.assignments)
          ..where((a) => a.id.equals(assignmentId)))
        .getSingleOrNull();
    if (row == null) return;
    final now = _clock();
    await (_db.update(_db.assignments)..where((a) => a.id.equals(assignmentId)))
        .write(AssignmentsCompanion(
      status: Value(status.name),
      note: note == null ? const Value.absent() : Value(note),
      completedAt: Value(status == AssignmentStatus.done ? now : null),
      pendingStatus: Value(status.name),
      pendingNote: Value(note),
      updatedAt: Value(now),
    ));
    await _syncLocalTask(row.localTaskId, status);
    try {
      await _pushPending();
    } on RelayException catch (e) {
      // Offline or server trouble: it stays queued for the next sync.
      if (e.status != null && e.status! < 500) rethrow;
    }
  }

  /// Called by [TaskRepository] when the user changes a task's status
  /// anywhere (timeline, notification button): a task from an assignment
  /// reports done, or reopens when un-done.
  Future<void> onOccurrenceStatus(String occurrenceId, OccurrenceStatus status) async {
    final row = await (_db.select(_db.occurrences).join([
      innerJoin(_db.tasks, _db.tasks.id.equalsExp(_db.occurrences.taskId)),
      innerJoin(_db.assignments,
          _db.assignments.id.equalsExp(_db.tasks.assignmentId)),
    ])
          ..where(_db.occurrences.id.equals(occurrenceId)))
        .getSingleOrNull();
    if (row == null) return;
    final assignment = row.readTable(_db.assignments);
    final wanted = switch (status) {
      OccurrenceStatus.done => AssignmentStatus.done,
      OccurrenceStatus.pending => AssignmentStatus.assigned,
      _ => null,
    };
    if (wanted == null || assignment.status == wanted.name) return;
    if (assignment.status == AssignmentStatus.cancelled.name) return;
    try {
      await respond(assignment.id, wanted);
    } on RelayException {
      // Queued; the next sync sends it.
    }
  }

  /// Keeps the member's own task in step with the assignment.
  Future<void> _syncLocalTask(String? taskId, AssignmentStatus status) async {
    if (taskId == null) return;
    final occ = await (_db.select(_db.occurrences)
          ..where((o) => o.taskId.equals(taskId) & o.deletedAt.isNull())
          ..limit(1))
        .getSingleOrNull();
    if (occ == null) return;
    final target = switch (status) {
      AssignmentStatus.done => OccurrenceStatus.done,
      AssignmentStatus.declined => OccurrenceStatus.skipped,
      _ => OccurrenceStatus.pending,
    };
    if (occ.status != target.name) await _tasks.setStatus(occ.id, target);
  }

  // ------------------------------------------------------------------ sync

  /// Sends queued status changes, then fetches the roster and every
  /// assignment changed since the last sync. Members get new assignments as
  /// tasks; managers are notified of completions. [quiet] skips the
  /// notifications, for the first sync after joining or signing in.
  Future<void> sync({bool quiet = false}) async {
    final client = _client;
    if (client == null) return;
    if (await account() == null) return;
    final device = await _device(client);
    final TeamRow team;
    final known = await _team();
    if (known != null) {
      team = known;
    } else {
      // Joined from another phone signed in to the same account?
      try {
        if (!await _restoreMembership(client, device)) return;
      } on RelayException catch (e) {
        if (e.needsLogin) await _forgetAccount();
        if (e.needsLogin || e.status == null) return;
        rethrow;
      }
      team = (await _team())!;
      quiet = true;
    }

    try {
      await _pushPending();

      final info = await client.getTeam(device, team.id);
      final teamJson = (info['team'] as Map).cast<String, Object?>();
      final me = (info['me'] as Map).cast<String, Object?>();
      await _db.transaction(() async {
        await (_db.update(_db.teams)..where((t) => t.id.equals(team.id))).write(
            TeamsCompanion(
                name: Value(teamJson['name'] as String),
                inviteCode: Value(teamJson['inviteCode'] as String?),
                telegramLinked: Value(me['telegramLinked'] == true)));
        await _db.delete(_db.teamMembers).go();
        for (final m in (info['members'] as List).cast<Map>()) {
          await _db.into(_db.teamMembers).insert(TeamMembersCompanion.insert(
                id: m['id'] as String,
                teamId: team.id,
                name: m['name'] as String,
                role: m['role'] as String,
                email: Value(m['email'] as String?),
                telegramLinked: Value(m['telegramLinked'] == true),
              ));
        }
      });

      final changes = await client.assignments(device, team.id, since: team.lastSeq);
      for (final a in (changes['assignments'] as List).cast<Map>()) {
        await _upsert(a.cast<String, Object?>(),
            notify: !quiet, isManager: team.role == 'manager');
      }
      await (_db.update(_db.teams)..where((t) => t.id.equals(team.id)))
          .write(TeamsCompanion(lastSeq: Value(changes['seq'] as int)));
    } on RelayException catch (e) {
      if (e.needsLogin) {
        // Signed out elsewhere, or the account was deleted.
        await _forgetAccount();
        return;
      }
      if (!e.isGone) rethrow;
      // Removed from the team, or the team was closed.
      await _db.transaction(_clearLocal);
      await _notify(_Strings.of(await _language()).removed(team.name));
    }
  }

  Future<void> _pushPending() async {
    final client = _client!;
    final team = await _team();
    if (team == null) return;
    final pending = await (_db.select(_db.assignments)
          ..where((a) => a.pendingStatus.isNotNull()))
        .get();
    if (pending.isEmpty) return;
    final device = await _device(client);
    for (final row in pending) {
      try {
        final r = await client.setStatus(device, team.id, row.id,
            status: row.pendingStatus!, note: row.pendingNote);
        await (_db.update(_db.assignments)..where((a) => a.id.equals(row.id)))
            .write(const AssignmentsCompanion(
                pendingStatus: Value(null), pendingNote: Value(null)));
        await _upsert(r);
      } on RelayException catch (e) {
        if (e.status != 403 && e.status != 404) rethrow;
        // Cancelled by the manager meanwhile: the next fetch brings that.
        await (_db.update(_db.assignments)..where((a) => a.id.equals(row.id)))
            .write(const AssignmentsCompanion(
                pendingStatus: Value(null), pendingNote: Value(null)));
      }
    }
  }

  /// Stores one assignment from the server and reacts to what changed.
  Future<void> _upsert(Map<String, Object?> a,
      {bool notify = false, bool isManager = true}) async {
    final id = a['id'] as String;
    final previous = await (_db.select(_db.assignments)..where((x) => x.id.equals(id)))
        .getSingleOrNull();
    // A local change not yet sent wins over the server's older copy.
    if (previous?.pendingStatus != null) return;

    final status = a['status'] as String;
    await _db.into(_db.assignments).insertOnConflictUpdate(AssignmentsCompanion.insert(
          id: id,
          teamId: a['teamId'] as String,
          assigneeId: a['assigneeId'] as String,
          assigneeName: a['assigneeName'] as String,
          creatorName: a['creatorName'] as String,
          title: a['title'] as String,
          notes: Value(a['notes'] as String?),
          dueDate: a['dueDate'] as String,
          dueMinute: Value(a['dueMinute'] as int?),
          durationMin: Value(a['durationMin'] as int? ?? 30),
          priority: Value(a['priority'] as String? ?? 'normal'),
          status: status,
          note: Value(a['note'] as String?),
          completedAt: Value(DateTime.tryParse('${a['completedAt']}')),
          updatedAt: DateTime.tryParse('${a['updatedAt']}') ?? _clock(),
          localTaskId: Value(previous?.localTaskId),
        ));

    final team = await _team();
    if (team == null) return;
    final strings = _Strings.of(await _language());
    final mine = a['assigneeId'] == team.memberId;

    if (mine && previous == null && status == AssignmentStatus.assigned.name) {
      final taskId = await _createLocalTask(a);
      await (_db.update(_db.assignments)..where((x) => x.id.equals(id)))
          .write(AssignmentsCompanion(localTaskId: Value(taskId)));
      if (notify) {
        final occ = await (_db.select(_db.occurrences)
              ..where((o) => o.taskId.equals(taskId))
              ..limit(1))
            .getSingleOrNull();
        await _notify(strings.assigned(a['creatorName'] as String),
            body: a['title'] as String, payload: occ?.id ?? '');
      }
    } else if (mine && previous != null && previous.status != status) {
      if (status == AssignmentStatus.cancelled.name) {
        if (previous.localTaskId != null) {
          await _tasks.deleteSeries(previous.localTaskId!);
        }
        if (notify) await _notify(strings.cancelled, body: a['title'] as String);
      } else {
        await _syncLocalTask(
            previous.localTaskId, AssignmentStatus.values.byName(status));
      }
    }

    if (isManager && notify && !mine && previous != null && previous.status != status) {
      final who = a['assigneeName'] as String;
      final title = a['title'] as String;
      final note = a['note'] as String?;
      if (status == AssignmentStatus.done.name) {
        await _notify(strings.completed(who), body: _withNote(title, note));
      } else if (status == AssignmentStatus.declined.name) {
        await _notify(strings.declined(who), body: _withNote(title, note));
      }
    }
  }

  static String _withNote(String title, String? note) =>
      note == null || note.isEmpty ? title : '$title\n“$note”';

  Future<String> _createLocalTask(Map<String, Object?> a) async {
    // Already on this phone from before a sign-out: link it back.
    final existing = await (_db.select(_db.tasks)
          ..where((t) => t.assignmentId.equals(a['id'] as String) & t.deletedAt.isNull())
          ..limit(1))
        .getSingleOrNull();
    if (existing != null) return existing.id;
    final user = await (_db.select(_db.users)..limit(1)).getSingle();
    final minute = a['dueMinute'] as int?;
    final notes = [
      if (a['notes'] case final String n when n.isNotEmpty) n,
      _Strings.of(user.language).from(a['creatorName'] as String),
    ].join('\n\n');
    return _tasks.createTask(TaskDraft(
      title: a['title'] as String,
      notes: notes,
      startDate: LocalDate.parse(a['dueDate'] as String),
      startMinute: minute ?? 0,
      isAllDay: minute == null,
      durationMin: a['durationMin'] as int? ?? 30,
      priority: Priority.values.asNameMap()[a['priority']] ?? Priority.normal,
      timezone: user.timezone,
      reminderOffsets: minute == null ? const [] : [user.defaultReminderOffset],
      assignmentId: a['id'] as String,
    ));
  }

  // --------------------------------------------------------------- helpers

  TeamClient _requireClient() {
    final client = _client;
    if (client == null) throw const RelayException('No server configured');
    return client;
  }

  Future<RelayDevice> _device(TeamClient client) =>
      DeviceCredentials(_db).obtain(client.registerDevice);

  Future<String> _language() async =>
      (await (_db.select(_db.users)..limit(1)).getSingleOrNull())?.language ?? 'en';

  static const _notificationIdKey = 'team_notification_id';

  /// Shows a team update now. Ids come from their own range, far above the
  /// reminder scheduler's.
  Future<void> _notify(String title, {String body = '', String payload = ''}) async {
    final row = await (_db.select(_db.localPrefs)
          ..where((p) => p.key.equals(_notificationIdKey)))
        .getSingleOrNull();
    final last = int.tryParse(row?.value ?? '') ?? 2000000000;
    final id = last >= 2100000000 ? 2000000001 : last + 1;
    await _db.into(_db.localPrefs).insertOnConflictUpdate(
        LocalPrefsCompanion.insert(key: _notificationIdKey, value: '$id'));
    try {
      await _notifications.show(id: id, title: title, body: body, payload: payload);
    } catch (_) {
      // Notifications off: the team screen still shows the change.
    }
  }
}

/// Notification text, built outside the widget tree (possibly in a
/// background isolate).
class _Strings {
  const _Strings(this._am);
  final bool _am;

  static _Strings of(String language) => _Strings(language == 'am');

  String assigned(String from) => _am ? 'ከ$from አዲስ ተግባር' : 'New task from $from';
  String get cancelled => _am ? 'ተግባር ተሰርዟል' : 'Task cancelled';
  String completed(String who) => _am ? '$who አጠናቀዋል ✅' : '$who completed ✅';
  String declined(String who) => _am ? '$who አልተቀበሉም' : '$who declined';
  String removed(String team) =>
      _am ? 'ከ$team ቡድን ወጥተዋል' : 'You are no longer in $team';
  String from(String who) => _am ? 'የተመደበው በ$who' : 'Assigned by $who';
}
