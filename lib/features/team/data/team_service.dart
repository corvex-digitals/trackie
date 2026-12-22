import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/notifications/notification_gateway.dart';
import '../../../core/server/trackie_server.dart';
import '../../../core/utils/local_date.dart';
import '../../tasks/data/task_repository.dart';
import '../../tasks/domain/scheduling.dart';
import '../../tasks/domain/task_draft.dart';
import '../domain/assignment.dart';
import 'team_client.dart';

export '../domain/assignment.dart';

/// The email account this phone is signed in to for team mode.
class TeamAccount {
  const TeamAccount(this.id, this.email);
  final String id;
  final String email;
}

/// Team mode (Trackie Pro): admins give tasks to the people in their
/// organization; each person's phone turns a task into an ordinary Trackie
/// task (with reminders). When the work is done the person sends a short
/// report, optionally with checklist ticks and proof photos, and an admin
/// approves it or sends it back. Only approved tasks count as complete.
///
/// The Trackie server holds the organization; this phone keeps a mirror
/// (`teams`, `team_members`, `assignments`) so everything works offline.
/// [sync] runs with maintenance (app start and resume, the background job)
/// and when the team screen is open. A member's status changes and
/// checklist ticks wait in the outbox (`pendingStatus`, `pendingTicks`)
/// until the server accepts them. Photos need a connection. Instant updates
/// go through the Telegram bot for those who link it.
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

  /// Set by the app while it is on screen: asks for the report of a task
  /// just marked done. It must not wait for the answer; it returns false
  /// when it cannot ask, and a notification asks instead.
  Future<bool> Function(String assignmentId)? askForReport;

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

  /// Adopts the account's organization from the server, if it has one.
  Future<bool> _restoreMembership(TeamClient client, RelayDevice device) async {
    final me = await client.me(device);
    final orgs = (me['orgs'] as List? ?? const []).cast<Map>();
    if (orgs.isEmpty) return false;
    await _storeMembership(orgs.first.cast<String, Object?>());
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

  /// Deletes the account on the server. Where it owns an organization, the
  /// longest-serving signed-in admin takes over, or the organization is
  /// closed if there is none.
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

  /// Owner, then admins, then everyone else by name.
  Stream<List<TeamMemberRow>> watchMembers() => (_db.select(_db.teamMembers)
        ..orderBy([
          (m) => OrderingTerm.desc(m.role.equals('owner')),
          (m) => OrderingTerm.desc(m.role.equals('admin')),
          (m) => OrderingTerm.asc(m.name),
        ]))
      .watch();

  /// Open ones first by due date, then the rest, newest first.
  Stream<List<AssignmentRow>> watchAssignments() =>
      (_db.select(_db.assignments)
            ..orderBy([
              (a) => OrderingTerm.desc(a.status.isIn(const [
                    'assigned', 'in_progress', 'returned', 'submitted', //
                  ])),
              (a) => OrderingTerm.asc(a.dueDate),
              (a) => OrderingTerm.asc(a.dueMinute),
              (a) => OrderingTerm.desc(a.updatedAt),
            ]))
          .watch();

  Stream<AssignmentRow?> watchAssignment(String id) =>
      (_db.select(_db.assignments)..where((a) => a.id.equals(id)))
          .watchSingleOrNull();

  Future<TeamRow?> _team() =>
      (_db.select(_db.teams)..limit(1)).getSingleOrNull();

  Future<AssignmentRow?> _assignment(String id) =>
      (_db.select(_db.assignments)..where((a) => a.id.equals(id)))
          .getSingleOrNull();

  // ------------------------------------------------------------ membership

  /// Creates an organization with this person as its owner.
  Future<void> createTeam(String name, {required String displayName}) async {
    final client = _requireClient();
    final r = await client.createOrg(await _device(client),
        name: name.trim(),
        displayName: displayName.trim(),
        language: await _language());
    await _storeMembership(r);
    await sync(quiet: true);
  }

  /// Joins with an admin's invite code.
  Future<void> joinTeam(String code, {required String displayName}) async {
    final client = _requireClient();
    final r = await client.joinOrg(await _device(client),
        code: code.trim(),
        displayName: displayName.trim(),
        language: await _language());
    await _storeMembership(r);
    await sync(quiet: true);
  }

  Future<void> _storeMembership(Map<String, Object?> r) async {
    final org = (r['org'] as Map).cast<String, Object?>();
    final me = (r['me'] as Map).cast<String, Object?>();
    await _db.transaction(() async {
      // Tasks keep their links: after signing back in they are matched up
      // with their assignments again instead of being created twice.
      await _clearLocal(unlink: false);
      await _db.into(_db.teams).insert(TeamsCompanion.insert(
            id: org['id'] as String,
            name: org['name'] as String,
            role: me['role'] as String,
            memberId: me['id'] as String,
            inviteCode: Value(org['inviteCode'] as String?),
            joinedAt: _clock(),
          ));
      final user = await (_db.select(_db.users)..limit(1)).getSingle();
      if (user.displayName == null) {
        await _db.update(_db.users).write(
            UsersCompanion(displayName: Value(me['name'] as String)));
      }
    });
  }

  /// Leaves the team (the owner deletes it). Tasks already on this phone
  /// stay, no longer linked to the team.
  Future<void> leave() async {
    final client = _requireClient();
    final team = await _team();
    if (team == null) return;
    final device = await _device(client);
    try {
      if (team.isOwner) {
        await client.deleteOrg(device, team.id);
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
    _photoCache.clear();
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

  // ----------------------------------------------------------- admin side

  /// Admin: gives each of [assigneeIds] their own copy of a task.
  Future<void> assign({
    required List<String> assigneeIds,
    required String title,
    String? notes,
    required LocalDate dueDate,
    int? dueMinute,
    int durationMin = 30,
    Priority priority = Priority.normal,
    List<String> checklist = const [],
  }) async {
    assert(assigneeIds.isNotEmpty);
    final client = _requireClient();
    final team = (await _team())!;
    final steps = [
      for (final s in checklist)
        if (s.trim().isNotEmpty) s.trim(),
    ];
    final r = await client.createAssignment(await _device(client), team.id, {
      if (assigneeIds.length == 1)
        'assigneeId': assigneeIds.single
      else
        'assigneeIds': assigneeIds,
      'title': title.trim(),
      'notes': notes?.trim(),
      'dueDate': dueDate.toIso(),
      'dueMinute': dueMinute,
      'durationMin': durationMin,
      'priority': priority.name,
      if (steps.isNotEmpty) 'checklist': steps,
    });
    final created = r['assignments'] is List
        ? (r['assignments'] as List).cast<Map>()
        : [r];
    for (final a in created) {
      await _upsert(a.cast<String, Object?>());
    }
  }

  /// Admin: approves submitted work (with an optional comment), or sends
  /// it back with what to fix.
  Future<void> review(String assignmentId,
      {required bool approve, String? note}) async {
    final text = note?.trim();
    if (!approve && (text == null || text.isEmpty)) {
      throw ArgumentError('Say what to fix');
    }
    await _adminStatus(
        assignmentId,
        approve ? AssignmentStatus.approved : AssignmentStatus.returned,
        text == null || text.isEmpty ? null : text);
  }

  /// Admin: cancels an assignment, or reopens a cancelled or declined one.
  Future<void> setAdminStatus(String assignmentId, AssignmentStatus status) {
    assert(status == AssignmentStatus.cancelled || status == AssignmentStatus.assigned);
    return _adminStatus(assignmentId, status, null);
  }

  Future<void> _adminStatus(
      String assignmentId, AssignmentStatus status, String? note) async {
    final client = _requireClient();
    final team = (await _team())!;
    final r = await client.setStatus(await _device(client), team.id, assignmentId,
        status: status.wire, note: note);
    await _upsert(r);
  }

  // ---------------------------------------------------------- member side

  /// Member: hands the work in with a short [report]. Applied on this phone
  /// at once and sent now or, offline, on the next sync.
  Future<void> submit(String assignmentId, String report) {
    final text = report.trim();
    if (text.isEmpty) throw ArgumentError('Write a short report');
    return _respond(assignmentId, AssignmentStatus.submitted, note: text);
  }

  /// Member: declines, with an optional reason.
  Future<void> decline(String assignmentId, {String? note}) => _respond(
      assignmentId, AssignmentStatus.declined,
      note: note == null || note.trim().isEmpty ? null : note.trim());

  /// Member: takes back a decline.
  Future<void> undoDecline(String assignmentId) =>
      _respond(assignmentId, AssignmentStatus.assigned);

  /// Member: takes back a submission that is still waiting for review.
  Future<void> withdraw(String assignmentId) =>
      _respond(assignmentId, AssignmentStatus.inProgress);

  Future<void> _respond(String assignmentId, AssignmentStatus status,
      {String? note}) async {
    final row = await _assignment(assignmentId);
    if (row == null) return;
    final now = _clock();
    final submitted = status == AssignmentStatus.submitted;
    await (_db.update(_db.assignments)..where((a) => a.id.equals(assignmentId)))
        .write(AssignmentsCompanion(
      status: Value(status.wire),
      note: status == AssignmentStatus.declined ? Value(note) : const Value.absent(),
      report: submitted ? Value(note) : const Value.absent(),
      completedAt: submitted ? Value(now) : const Value.absent(),
      needsReport: const Value(false),
      pendingStatus: Value(status.wire),
      pendingNote: Value(note),
      updatedAt: Value(now),
    ));
    await _syncLocalTask(row.localTaskId, status, needsReport: false);
    await _pushQuietly();
  }

  /// Member: ticks or unticks a checklist step. Queued like a status
  /// change.
  Future<void> tick(String assignmentId, String itemId, bool done) async {
    final row = await _assignment(assignmentId);
    if (row == null || !row.state.isOpen) return;
    final pending = row.pendingTicks == null
        ? <String, Object?>{}
        : (jsonDecode(row.pendingTicks!) as Map).cast<String, Object?>();
    pending[itemId] = done;
    await (_db.update(_db.assignments)..where((a) => a.id.equals(assignmentId)))
        .write(AssignmentsCompanion(
      pendingTicks: Value(jsonEncode(pending)),
      // The server starts a task when a step is ticked.
      status: done && row.state == AssignmentStatus.assigned
          ? Value(AssignmentStatus.inProgress.wire)
          : const Value.absent(),
      updatedAt: Value(_clock()),
    ));
    await _pushQuietly();
  }

  /// Member: adds a proof photo (JPEG, PNG or WebP). Needs a connection.
  Future<void> addPhoto(String assignmentId, Uint8List bytes,
      {String mimeType = 'image/jpeg'}) async {
    final client = _requireClient();
    final team = (await _team())!;
    final device = await _device(client);
    await _pushPending(); // the task may still be waiting to be reopened
    final r = await client.addPhoto(device, team.id, assignmentId, bytes,
        mimeType: mimeType);
    final photo = (r['photo'] as Map).cast<String, Object?>();
    _cachePhoto(photo['id'] as String, bytes);
    await _upsert((r['assignment'] as Map).cast<String, Object?>());
  }

  /// Member: removes a photo while the task is open. Needs a connection.
  Future<void> deletePhoto(String assignmentId, String photoId) async {
    final client = _requireClient();
    final team = (await _team())!;
    await client.deletePhoto(await _device(client), team.id, assignmentId, photoId);
    final row = await _assignment(assignmentId);
    if (row == null) return;
    final photos = [
      for (final p in (jsonDecode(row.photos) as List).cast<Map>())
        if (p['id'] != photoId) p,
    ];
    await (_db.update(_db.assignments)..where((a) => a.id.equals(assignmentId)))
        .write(AssignmentsCompanion(photos: Value(jsonEncode(photos))));
    _photoCache.remove(photoId);
  }

  final _photoCache = <String, Uint8List>{};

  void _cachePhoto(String id, Uint8List bytes) {
    _photoCache.remove(id);
    _photoCache[id] = bytes;
    // Keep the most recent ones; photos are up to a few MB each.
    while (_photoCache.length > 24) {
      _photoCache.remove(_photoCache.keys.first);
    }
  }

  /// A proof photo's image, from memory or the server.
  Future<Uint8List> photo(String assignmentId, String photoId) async {
    final cached = _photoCache[photoId];
    if (cached != null) return cached;
    final client = _requireClient();
    final team = (await _team())!;
    final bytes =
        await client.photo(await _device(client), team.id, assignmentId, photoId);
    _cachePhoto(photoId, bytes);
    return bytes;
  }

  /// Called by [TaskRepository] when the user changes a task's status
  /// anywhere (timeline, notification button). Marking a team task done
  /// asks for its report; undoing it takes back a submission.
  Future<void> onOccurrenceStatus(String occurrenceId, OccurrenceStatus status) async {
    final row = await (_db.select(_db.occurrences).join([
      innerJoin(_db.tasks, _db.tasks.id.equalsExp(_db.occurrences.taskId)),
      innerJoin(_db.assignments,
          _db.assignments.id.equalsExp(_db.tasks.assignmentId)),
    ])
          ..where(_db.occurrences.id.equals(occurrenceId)))
        .getSingleOrNull();
    if (row == null) return;
    final a = row.readTable(_db.assignments);
    final state = a.state;

    if (status == OccurrenceStatus.done && state.isOpen && !a.needsReport) {
      await (_db.update(_db.assignments)..where((x) => x.id.equals(a.id)))
          .write(const AssignmentsCompanion(needsReport: Value(true)));
      final asked = await askForReport?.call(a.id) ?? false;
      if (!asked) {
        await _notify(_Strings.of(await _language()).needsReport,
            body: a.title, payload: '$assignmentPayloadPrefix${a.id}');
      }
    } else if (status == OccurrenceStatus.pending) {
      if (a.needsReport) {
        await (_db.update(_db.assignments)..where((x) => x.id.equals(a.id)))
            .write(const AssignmentsCompanion(needsReport: Value(false)));
      } else if (state == AssignmentStatus.submitted) {
        await withdraw(a.id);
      }
    }
  }

  /// Keeps the member's own task in step with the assignment.
  Future<void> _syncLocalTask(String? taskId, AssignmentStatus status,
      {required bool needsReport}) async {
    if (taskId == null) return;
    final occ = await (_db.select(_db.occurrences)
          ..where((o) => o.taskId.equals(taskId) & o.deletedAt.isNull())
          ..limit(1))
        .getSingleOrNull();
    if (occ == null) return;
    final target = switch (status) {
      AssignmentStatus.submitted || AssignmentStatus.approved => OccurrenceStatus.done,
      AssignmentStatus.declined => OccurrenceStatus.skipped,
      AssignmentStatus.cancelled => null,
      _ => needsReport ? OccurrenceStatus.done : OccurrenceStatus.pending,
    };
    if (target != null && occ.status != target.name) {
      await _tasks.setStatus(occ.id, target);
    }
  }

  // ------------------------------------------------------------------ sync

  /// Sends queued changes, then fetches the roster and every assignment
  /// changed since the last sync. Members get new assignments as tasks;
  /// admins are told of reports to review. [quiet] skips the
  /// notifications, for the first sync after joining or signing in.
  Future<void> sync({bool quiet = false}) async {
    final client = _client;
    if (client == null) return;
    if (await account() == null) return;
    final device = await _device(client);
    TeamRow team;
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
      final rejected = await _pushPending();

      final info = await client.getOrg(device, team.id);
      final org = (info['org'] as Map).cast<String, Object?>();
      final me = (info['me'] as Map).cast<String, Object?>();
      final role = me['role'] as String;
      // Someone who stops being an admin keeps only their own tasks.
      final demoted = team.isAdmin && !isAdminRole(role);
      await _db.transaction(() async {
        await (_db.update(_db.teams)..where((t) => t.id.equals(team.id))).write(
            TeamsCompanion(
                name: Value(org['name'] as String),
                role: Value(role),
                inviteCode: Value(org['inviteCode'] as String?),
                telegramLinked: Value(me['telegramLinked'] == true),
                lastSeq: demoted ? const Value(0) : const Value.absent()));
        if (demoted) {
          await (_db.delete(_db.assignments)
                ..where((a) => a.assigneeId.equals(team.memberId).not()))
              .go();
        }
        await _db.delete(_db.teamMembers).go();
        for (final m in (info['members'] as List).cast<Map>()) {
          await _db.into(_db.teamMembers).insert(TeamMembersCompanion.insert(
                id: m['id'] as String,
                teamId: team.id,
                name: m['name'] as String,
                role: m['role'] as String,
                email: Value(m['email'] as String?),
                telegramLinked: Value(m['telegramLinked'] == true),
                department: Value(m['department'] as String?),
                pending: Value(m['pending'] == true),
              ));
        }
      });
      team = (await _team())!;

      // A change the server refused leaves this phone's copy wrong, and the
      // server has nothing newer to send: fetch everything again.
      final since = rejected || _refetchAll ? 0 : team.lastSeq;
      _refetchAll = false;
      final changes = await client.assignments(device, team.id, since: since);
      for (final a in (changes['assignments'] as List).cast<Map>()) {
        await _upsert(a.cast<String, Object?>(),
            notify: !quiet, isAdmin: team.isAdmin);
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
      // Removed from the organization, or it was closed.
      await _db.transaction(_clearLocal);
      await _notify(_Strings.of(await _language()).removed(team.name));
    }
  }

  /// Set when the server refused a queued change: the next sync fetches
  /// everything again, since the server has nothing newer to send.
  bool _refetchAll = false;

  /// Sends the outbox now, keeping it when offline.
  Future<void> _pushQuietly() async {
    try {
      if (!await _pushPending()) return;
    } on RelayException {
      return; // offline or server trouble: it stays queued for the next sync
    }
    _refetchAll = true;
    try {
      await sync(quiet: true);
    } on RelayException {
      // The next sync tries again.
    }
  }

  /// Sends queued checklist ticks, then queued status changes. Returns
  /// whether the server refused any (the task changed meanwhile).
  Future<bool> _pushPending() async {
    final client = _client!;
    final team = await _team();
    if (team == null) return false;
    final pending = await (_db.select(_db.assignments)
          ..where((a) => a.pendingStatus.isNotNull() | a.pendingTicks.isNotNull()))
        .get();
    if (pending.isEmpty) return false;
    final device = await _device(client);
    var rejected = false;

    bool refused(RelayException e) {
      if (e.status == null || e.status! >= 500) return false;
      rejected = true;
      return true;
    }

    for (final row in pending) {
      Map<String, Object?>? latest;
      if (row.pendingTicks != null) {
        final ticks = (jsonDecode(row.pendingTicks!) as Map).cast<String, Object?>();
        for (final MapEntry(:key, :value) in ticks.entries) {
          try {
            latest = await client.tick(device, team.id, row.id, key, done: value == true);
          } on RelayException catch (e) {
            if (!refused(e)) rethrow;
          }
        }
        await (_db.update(_db.assignments)..where((a) => a.id.equals(row.id)))
            .write(AssignmentsCompanion(
                pendingTicks: const Value(null),
                checklist: latest == null
                    ? const Value.absent()
                    : Value(jsonEncode(latest['checklist'] ?? const []))));
      }
      if (row.pendingStatus != null) {
        try {
          latest = await client.setStatus(device, team.id, row.id,
              status: row.pendingStatus!, note: row.pendingNote);
        } on RelayException catch (e) {
          if (!refused(e)) rethrow;
          latest = null;
        }
        await (_db.update(_db.assignments)..where((a) => a.id.equals(row.id)))
            .write(const AssignmentsCompanion(
                pendingStatus: Value(null), pendingNote: Value(null)));
      }
      if (latest != null) await _upsert(latest);
    }
    return rejected;
  }

  /// Stores one assignment from the server and reacts to what changed.
  Future<void> _upsert(Map<String, Object?> a,
      {bool notify = false, bool isAdmin = true}) async {
    final id = a['id'] as String;
    final previous = await _assignment(id);
    // A local change not yet sent wins over the server's older copy.
    if (previous != null && previous.hasPendingChanges) return;

    final status = AssignmentStatus.parse(a['status'] as String);
    final changedStatus = previous != null && previous.status != status.wire;
    // "Marked done, report still to write" lasts while the task is open
    // and the admin has not just sent it back.
    final needsReport = (previous?.needsReport ?? false) &&
        status.isOpen &&
        !(changedStatus && status == AssignmentStatus.returned);

    await _db.into(_db.assignments).insertOnConflictUpdate(AssignmentsCompanion.insert(
          id: id,
          teamId: (a['orgId'] ?? a['teamId']) as String,
          assigneeId: a['assigneeId'] as String,
          assigneeName: a['assigneeName'] as String,
          creatorName: a['creatorName'] as String? ?? '',
          title: a['title'] as String,
          notes: Value(a['notes'] as String?),
          dueDate: a['dueDate'] as String,
          dueMinute: Value(a['dueMinute'] as int?),
          durationMin: Value(a['durationMin'] as int? ?? 30),
          priority: Value(a['priority'] as String? ?? 'normal'),
          status: status.wire,
          note: Value(a['note'] as String?),
          report: Value(a['report'] as String?),
          reviewNote: Value(a['reviewNote'] as String?),
          reviewerName: Value(a['reviewerName'] as String?),
          completedAt: Value(DateTime.tryParse('${a['submittedAt']}')),
          approvedAt: Value(DateTime.tryParse('${a['approvedAt']}')),
          checklist: Value(jsonEncode(a['checklist'] ?? const [])),
          photos: Value(jsonEncode(a['photos'] ?? const [])),
          needsReport: Value(needsReport),
          updatedAt: DateTime.tryParse('${a['updatedAt']}') ?? _clock(),
          localTaskId: Value(previous?.localTaskId),
        ));

    final team = await _team();
    if (team == null) return;
    final strings = _Strings.of(await _language());
    final mine = a['assigneeId'] == team.memberId;
    final title = a['title'] as String;
    final payload = '$assignmentPayloadPrefix$id';

    if (mine && previous == null) {
      // Already on this phone from before a sign-out: link it back.
      var taskId = await _linkedTask(id);
      final created = taskId == null && status.isOpen;
      if (created) taskId = await _tasks.createTask(await _draftFor(a));
      if (taskId != null) {
        await (_db.update(_db.assignments)..where((x) => x.id.equals(id)))
            .write(AssignmentsCompanion(localTaskId: Value(taskId)));
        await _syncLocalTask(taskId, status, needsReport: false);
      }
      if (created && notify && status == AssignmentStatus.assigned) {
        final occ = await (_db.select(_db.occurrences)
              ..where((o) => o.taskId.equals(taskId!))
              ..limit(1))
            .getSingleOrNull();
        await _notify(strings.assigned(a['creatorName'] as String? ?? ''),
            body: title, payload: occ?.id ?? '');
      }
    } else if (mine && previous != null) {
      final taskId = previous.localTaskId;
      if (status == AssignmentStatus.cancelled) {
        if (changedStatus) {
          if (taskId != null) await _tasks.deleteSeries(taskId);
          if (notify) await _notify(strings.cancelled, body: title);
        }
      } else {
        if (taskId != null && status.isOpen && _detailsChanged(previous, a)) {
          await _tasks.updateSeries(taskId, await _draftFor(a));
        }
        if (changedStatus) {
          await _syncLocalTask(taskId, status, needsReport: needsReport);
          if (notify && status == AssignmentStatus.returned) {
            await _notify(strings.returned(a['reviewerName'] as String? ?? ''),
                body: _withNote(title, a['reviewNote'] as String?),
                payload: payload);
          } else if (notify && status == AssignmentStatus.approved) {
            await _notify(strings.approved, body: title, payload: payload);
          }
        }
      }
    }

    if (isAdmin && notify && !mine && changedStatus) {
      final who = a['assigneeName'] as String;
      if (status == AssignmentStatus.submitted) {
        await _notify(strings.submitted(who),
            body: _withNote(title, a['report'] as String?), payload: payload);
      } else if (status == AssignmentStatus.declined) {
        await _notify(strings.declined(who),
            body: _withNote(title, a['note'] as String?), payload: payload);
      }
    }
  }

  static bool _detailsChanged(AssignmentRow before, Map<String, Object?> a) =>
      before.title != a['title'] ||
      before.notes != a['notes'] ||
      before.dueDate != a['dueDate'] ||
      before.dueMinute != a['dueMinute'] ||
      before.durationMin != (a['durationMin'] as int? ?? 30) ||
      before.priority != (a['priority'] as String? ?? 'normal');

  static String _withNote(String title, String? note) =>
      note == null || note.isEmpty ? title : '$title\n“$note”';

  Future<String?> _linkedTask(String assignmentId) async =>
      (await (_db.select(_db.tasks)
                ..where((t) => t.assignmentId.equals(assignmentId) & t.deletedAt.isNull())
                ..limit(1))
              .getSingleOrNull())
          ?.id;

  /// The task on the member's phone for assignment [a].
  Future<TaskDraft> _draftFor(Map<String, Object?> a) async {
    final user = await (_db.select(_db.users)..limit(1)).getSingle();
    final minute = a['dueMinute'] as int?;
    final notes = [
      if (a['notes'] case final String n when n.isNotEmpty) n,
      _Strings.of(user.language).from(a['creatorName'] as String? ?? ''),
    ].join('\n\n');
    return TaskDraft(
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
    );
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
  String submitted(String who) => _am ? '$who ሪፖርት ልከዋል' : '$who sent a report';
  String declined(String who) => _am ? '$who አልተቀበሉም' : '$who declined';
  String get approved => _am ? 'ጸድቋል ✅' : 'Approved ✅';
  String returned(String by) =>
      _am ? '$by ለማስተካከል መልሰዋል' : 'Sent back by $by';
  String get needsReport => _am
      ? 'ለማጠናቀቅ አጭር ሪፖርት ይጻፉ'
      : 'Write a short report to finish';
  String removed(String team) =>
      _am ? 'ከ$team ቡድን ወጥተዋል' : 'You are no longer in $team';
  String from(String who) => _am ? 'የተመደበው በ$who' : 'Assigned by $who';
}
