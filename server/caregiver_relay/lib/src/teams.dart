part of '../relay.dart';

/// Teams (Trackie Pro): admins ("managers" in the API) give tasks to
/// members, members do them and submit each one with a short report, and an
/// admin approves it or sends it back. Phones sync with
/// `GET …/assignments?since=SEQ`; each team has a change counter (`seq`)
/// that every change advances.
///
/// Members are email accounts (see `accounts.dart`), not phones, so a
/// person keeps their team and record when they change phones. An admin can
/// add people by email before they install the app: such a member is
/// `pending` until someone signs in with that email, and can already be
/// given tasks.
///
/// A task's life:
///
/// ```text
///   assigned ──> in_progress ──> submitted ──> approved
///      │  ▲           ▲      (report)  │
///      │  └─ returned ┴────────────────┘  admin sends it back, with a reason
///      └──> declined (member)        cancelled (admin, at any point)
/// ```
///
/// Only `approved` tasks count as complete. Ticking a checklist step or
/// adding a photo to a task not yet started moves it to `in_progress`.
///
/// API (all need the device's bearer token, signed in to an account):
///
/// * `POST /v1/teams {name, displayName, language}` → `{team, me}` (creator
///   becomes an admin)
/// * `POST /v1/teams/join {code, displayName, language}` → `{team, me}`
/// * `GET /v1/teams/T` → `{team, me, members}`
/// * `DELETE /v1/teams/T` (admin) deletes the team
/// * `POST /v1/teams/T/invite` (admin) → new `{inviteCode}`
/// * `POST /v1/teams/T/people {people: [{email, name, department?, role?}]}`
///   (admin) adds people by email → `{added: [member], skipped: [{email,
///   reason}]}`
/// * `PATCH /v1/teams/T/members/M {name?, department?, role?}` (admin);
///   the last admin cannot be made a member
/// * `DELETE /v1/teams/T/members/M` (admin removes M, or M leaves; the last
///   admin deletes the team instead)
/// * `POST /v1/teams/T/telegram` → `{link}` for updates on Telegram
/// * `POST /v1/teams/T/assignments {assigneeId | assigneeIds, title, notes,
///   dueDate, dueMinute, durationMin, priority, checklist: [text]}` (admin)
///   → the assignment, or `{assignments}` when `assigneeIds` was given
/// * `PATCH /v1/teams/T/assignments/A {title?, notes?, dueDate?, dueMinute?,
///   durationMin?, priority?, checklist?: [{id?, text}]}` (admin); steps
///   that keep their id keep their tick
/// * `GET /v1/teams/T/assignments?since=N` → `{assignments, seq}`; admins
///   get the team's, members their own
/// * `POST /v1/teams/T/assignments/A/status {status, note}`; see the
///   diagram. `note` is the report for `submitted` (required), the reason
///   for `returned` (required), an optional comment for `approved` and
///   `declined`.
/// * `POST /v1/teams/T/assignments/A/checklist/I {done}` (assignee)
/// * `POST /v1/teams/T/assignments/A/photos` (assignee, body: a JPEG, PNG
///   or WebP image) → `{photo, assignment}`; `GET …/photos/P` (assignee or
///   admin) → the image; `DELETE …/photos/P` (assignee, while open)
extension TeamsApi on Relay {
  static const _codeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static const _statuses = {
    'assigned', 'in_progress', 'submitted', 'approved', 'returned', //
    'declined', 'cancelled',
  };

  /// Statuses in which the assignee is still working on the task.
  static const openStatuses = {'assigned', 'in_progress', 'returned'};

  /// Statuses that end a task; old ones are deleted after 400 days.
  static const closedStatuses = {'approved', 'declined', 'cancelled'};
  static const _priorities = {'low', 'normal', 'high'};

  Future<Map<String, Object?>?> _routeTeams(
      HttpRequest request, String accountId, List<String> rest) async {
    final method = request.method;
    if (rest.isEmpty && method == 'POST') {
      final body = await Relay._body(request);
      return _createTeam(accountId, body);
    }
    if (rest.length == 1 && rest[0] == 'join' && method == 'POST') {
      final body = await Relay._body(request);
      return _joinTeam(
          accountId, body, request.connectionInfo?.remoteAddress.address ?? '?');
    }
    if (rest.isEmpty) throw const _HttpError(404, 'Not found');

    final teamId = rest[0];
    final team = _store.teams[teamId] as Map?;
    if (team == null) throw const _HttpError(404, 'No such team');
    final (meId, me) = _memberOf(teamId, accountId);
    final isManager = me['role'] == 'manager';

    switch (rest.sublist(1)) {
      case [] when method == 'GET':
        return {
          'team': _teamJson(teamId, team, isManager: isManager),
          'me': _memberJson(meId, me),
          'members': [
            for (final e in _teamMembers(teamId)) _memberJson(e.key, e.value),
          ],
        };
      case [] when method == 'DELETE':
        _requireManager(isManager);
        await _deleteTeam(teamId);
        return null;
      case ['invite'] when method == 'POST':
        _requireManager(isManager);
        await Relay._drain(request);
        team['inviteCode'] = _inviteCode();
        await _store.save();
        return {'inviteCode': team['inviteCode']};
      case ['people'] when method == 'POST':
        _requireManager(isManager);
        final body = await Relay._body(request, maxBytes: 128 * 1024);
        return _addPeople(teamId, team, body);
      case ['members', final memberId] when method == 'PATCH':
        _requireManager(isManager);
        final body = await Relay._body(request);
        return _updateMember(teamId, team, memberId, body);
      case ['members', final memberId] when method == 'DELETE':
        if (memberId != meId) _requireManager(isManager);
        await _removeMember(teamId, team, memberId);
        return null;
      case ['telegram'] when method == 'POST':
        await Relay._drain(request);
        me['linkCode'] = _token(18);
        me['linkCreatedAt'] = _clock().toUtc().toIso8601String();
        await _store.save();
        return {'link': 'https://t.me/${_config.botUsername}?start=${me['linkCode']}'};
      case ['assignments'] when method == 'POST':
        _requireManager(isManager);
        final body = await Relay._body(request, maxBytes: 64 * 1024);
        return _createAssignments(teamId, team, meId, me, body);
      case ['assignments'] when method == 'GET':
        final since = int.tryParse(request.uri.queryParameters['since'] ?? '') ?? 0;
        await Relay._drain(request);
        return {
          'assignments': [
            for (final e in _store.assignments.entries)
              if ((e.value as Map)['teamId'] == teamId &&
                  ((e.value as Map)['seq'] as int) > since &&
                  (isManager || (e.value as Map)['assigneeId'] == meId))
                _assignmentJson(e.key, e.value as Map),
          ],
          'seq': team['seq'] as int,
        };
      case ['assignments', final assignmentId] when method == 'PATCH':
        _requireManager(isManager);
        final body = await Relay._body(request, maxBytes: 64 * 1024);
        return _editAssignment(teamId, team, assignmentId, body);
      case ['assignments', final assignmentId, 'status'] when method == 'POST':
        final body = await Relay._body(request);
        return _setStatus(teamId, team, meId, me, assignmentId, body);
      case ['assignments', final assignmentId, 'checklist', final itemId]
          when method == 'POST':
        final body = await Relay._body(request);
        return _tick(teamId, team, meId, assignmentId, itemId, body);
      case ['assignments', final assignmentId, 'photos'] when method == 'POST':
        return _addPhoto(request, teamId, team, meId, assignmentId);
      case ['assignments', final assignmentId, 'photos', final photoId]
          when method == 'GET':
        await Relay._drain(request);
        final a = _assignment(teamId, assignmentId);
        if (a['assigneeId'] != meId) _requireManager(isManager);
        final photo = _photoOf(a, photoId);
        final bytes = await _photoStore().get(photoId);
        if (bytes == null) throw const _HttpError(404, 'Photo is gone');
        throw _Bytes(photo['type'] as String, bytes);
      case ['assignments', final assignmentId, 'photos', final photoId]
          when method == 'DELETE':
        await Relay._drain(request);
        await _deletePhoto(teamId, team, meId, assignmentId, photoId);
        return null;
    }
    throw const _HttpError(404, 'Not found');
  }

  // ------------------------------------------------------------------ teams

  Future<Map<String, Object?>> _createTeam(
      String accountId, Map<String, Object?> body) async {
    final name = Relay._string(body, 'name', 80);
    final displayName = Relay._string(body, 'displayName', 80);
    final now = _clock().toUtc().toIso8601String();
    final teamId = _token(12);
    final team = <String, Object?>{
      'name': name,
      'inviteCode': _inviteCode(),
      'seq': 0,
      'createdAt': now,
    };
    _store.teams[teamId] = team;
    final memberId = _token(12);
    final me = _newMember(teamId, accountId, displayName, 'manager', body);
    _store.members[memberId] = me;
    await _store.save();
    return {
      'team': _teamJson(teamId, team, isManager: true),
      'me': _memberJson(memberId, me),
    };
  }

  Future<Map<String, Object?>> _joinTeam(
      String accountId, Map<String, Object?> body, String ip) async {
    final now = _clock();
    final failures = (_joinAttempts[ip] ?? [])
      ..removeWhere((t) => now.difference(t) > const Duration(hours: 1));
    _joinAttempts[ip] = failures;
    if (failures.length >= _config.maxJoinAttemptsPerIpPerHour) {
      throw const _HttpError(429, 'Too many attempts');
    }
    final code = normalizeInviteCode(Relay._string(body, 'code', 20));
    final displayName = Relay._string(body, 'displayName', 80);
    final entry = _store.teams.entries
        .where((e) => (e.value as Map)['inviteCode'] == code)
        .firstOrNull;
    if (entry == null) {
      failures.add(now);
      throw const _HttpError(404, 'Unknown invite code');
    }
    final teamId = entry.key;
    final team = entry.value as Map;

    // Joining again with the same account returns the existing membership.
    final existing = _teamMembers(teamId)
        .where((e) => e.value['accountId'] == accountId)
        .firstOrNull;
    if (existing != null) {
      return {
        'team': _teamJson(teamId, team, isManager: existing.value['role'] == 'manager'),
        'me': _memberJson(existing.key, existing.value),
      };
    }
    if (_teamMembers(teamId).length >= _config.maxMembersPerTeam) {
      throw const _HttpError(429, 'Team is full');
    }
    final memberId = _token(12);
    final me = _newMember(teamId, accountId, displayName, 'member', body);
    _store.members[memberId] = me;
    _bump(team);
    await _store.save();

    for (final manager in _managers(teamId)) {
      final chat = manager['chatId'] as int?;
      if (chat != null) {
        await _safeSend(chat,
            Messages.teamJoined(_lang(manager), displayName, team['name'] as String));
      }
    }
    return {
      'team': _teamJson(teamId, team, isManager: false),
      'me': _memberJson(memberId, me),
    };
  }

  Map<String, Object?> _newMember(String teamId, String? accountId, String name,
          String role, Map<String, Object?> body) =>
      <String, Object?>{
        'teamId': teamId,
        'accountId': accountId,
        'name': name,
        'role': role,
        'department': null,
        'language': body['language'] == 'am' ? 'am' : 'en',
        'chatId': null,
        'linkCode': null,
        'joinedAt': _clock().toUtc().toIso8601String(),
      };

  /// Adds people by email. Someone who already has an account joins at
  /// once; the others are `pending` until they first sign in.
  Future<Map<String, Object?>> _addPeople(
      String teamId, Map team, Map<String, Object?> body) async {
    final people = body['people'];
    if (people is! List || people.isEmpty) throw const _HttpError(400, 'Missing people');
    final added = <Map<String, Object?>>[];
    final skipped = <Map<String, Object?>>[];
    final taken = {for (final e in _teamMembers(teamId)) _emailOf(e.value)};
    var count = _teamMembers(teamId).length;
    for (final p in people) {
      if (p is! Map) throw const _HttpError(400, 'Each person must be an object');
      final person = p.cast<String, Object?>();
      final raw = person['email'];
      final email = raw is String ? AccountsApi.normalizeEmail(raw) : '';
      if (!AccountsApi._emailPattern.hasMatch(email)) {
        skipped.add({'email': raw, 'reason': 'bad_email'});
        continue;
      }
      if (taken.contains(email)) {
        skipped.add({'email': email, 'reason': 'already_member'});
        continue;
      }
      if (count >= _config.maxMembersPerTeam) {
        skipped.add({'email': email, 'reason': 'team_full'});
        continue;
      }
      final name = _optionalText(person['name'], 80) ?? email.split('@').first;
      final accountId = _store.accounts.entries
          .where((e) => (e.value as Map)['email'] == email)
          .firstOrNull
          ?.key;
      final member = _newMember(teamId, accountId, name,
          person['role'] == 'manager' ? 'manager' : 'member', person)
        ..['email'] = email
        ..['department'] = _department(person['department']);
      final memberId = _token(12);
      _store.members[memberId] = member;
      taken.add(email);
      count++;
      added.add(_memberJson(memberId, member));
    }
    if (added.isNotEmpty) {
      _bump(team);
      await _store.save();
    }
    return {'added': added, 'skipped': skipped};
  }

  Future<Map<String, Object?>> _updateMember(String teamId, Map team,
      String memberId, Map<String, Object?> body) async {
    final member = _store.members[memberId] as Map?;
    if (member == null || member['teamId'] != teamId) {
      throw const _HttpError(404, 'No such member');
    }
    if (body.containsKey('role')) {
      final role = body['role'];
      if (role != 'manager' && role != 'member') throw const _HttpError(400, 'Bad role');
      if (role == 'member' && member['role'] == 'manager' && _managers(teamId).length == 1) {
        throw const _HttpError(400, 'A team needs at least one admin',
            code: 'last_manager');
      }
    }
    if (body.containsKey('name')) member['name'] = Relay._string(body, 'name', 80);
    if (body.containsKey('department')) {
      member['department'] = _department(body['department']);
    }
    if (body.containsKey('role')) member['role'] = body['role'];
    // Unfinished tasks show the person's current name and department.
    for (final a in _store.assignments.values.cast<Map>()) {
      if (a['assigneeId'] == memberId && !closedStatuses.contains(a['status'])) {
        a['assigneeName'] = member['name'];
        a['department'] = member['department'];
        a['seq'] = _bump(team);
      }
    }
    _bump(team);
    await _store.save();
    return _memberJson(memberId, member);
  }

  Future<void> _deleteTeam(String teamId) async {
    final chats = [
      for (final e in _teamMembers(teamId))
        if (e.value['role'] != 'manager' && e.value['chatId'] != null)
          (e.value['chatId'] as int, _lang(e.value)),
    ];
    final name = (_store.teams.remove(teamId) as Map)['name'] as String;
    _store.members.removeWhere((_, m) => (m as Map)['teamId'] == teamId);
    final gone = [
      for (final a in _store.assignments.values.cast<Map>())
        if (a['teamId'] == teamId) a,
    ];
    _store.assignments.removeWhere((_, a) => (a as Map)['teamId'] == teamId);
    await _store.save();
    for (final a in gone) {
      await _dropPhotos(a);
    }
    for (final (chat, lang) in chats) {
      await _safeSend(chat, Messages.teamDeleted(lang, name));
    }
  }

  Future<void> _removeMember(String teamId, Map team, String memberId) async {
    final member = _store.members[memberId] as Map?;
    if (member == null || member['teamId'] != teamId) {
      throw const _HttpError(404, 'No such member');
    }
    if (member['role'] == 'manager' && _managers(teamId).length == 1) {
      throw const _HttpError(400, 'The last admin deletes the team instead',
          code: 'last_manager');
    }
    // Their unfinished tasks are cancelled so the admins' list stays
    // accurate. Work already submitted still waits for review.
    for (final a in _store.assignments.values.cast<Map>()) {
      if (a['assigneeId'] == memberId && openStatuses.contains(a['status'])) {
        a['status'] = 'cancelled';
        a['updatedAt'] = _clock().toUtc().toIso8601String();
        a['seq'] = _bump(team);
      }
    }
    _store.members.remove(memberId);
    _bump(team);
    await _store.save();
  }

  // ------------------------------------------------------------ assignments

  Future<Map<String, Object?>> _createAssignments(String teamId, Map team,
      String meId, Map me, Map<String, Object?> body) async {
    final single = body['assigneeIds'] == null;
    final List<String> assigneeIds;
    if (single) {
      assigneeIds = [Relay._string(body, 'assigneeId', 40)];
    } else {
      final ids = body['assigneeIds'];
      if (ids is! List || ids.isEmpty || ids.any((i) => i is! String)) {
        throw const _HttpError(400, 'assigneeIds must be a list of member ids');
      }
      assigneeIds = ids.cast<String>().toSet().toList();
    }
    final assignees = <(String, Map)>[];
    for (final id in assigneeIds) {
      final m = _store.members[id] as Map?;
      if (m == null || m['teamId'] != teamId) {
        throw const _HttpError(400, 'Unknown assignee');
      }
      assignees.add((id, m));
    }

    final now = _clock();
    final recent = (_assignCounts[teamId] ?? [])
      ..removeWhere((t) => now.difference(t) > const Duration(days: 1));
    if (recent.length + assignees.length > _config.maxAssignmentsPerTeamPerDay) {
      throw const _HttpError(429, 'Too many assignments today');
    }

    final title = Relay._string(body, 'title', 200);
    final dueDate = _dueDate(body['dueDate']);
    final dueMinute = _dueMinute(body['dueMinute']);
    final duration = _duration(body['durationMin'] ?? 30);
    final priority = _priority(body['priority'] ?? 'normal');
    final notes = _optionalText(body['notes'], 1000);
    final steps = _checklistTexts(body['checklist']);

    _assignCounts[teamId] = recent..addAll([for (final _ in assignees) now]);
    final at = now.toUtc().toIso8601String();
    final created = <(String, Map<String, Object?>, Map)>[];
    for (final (assigneeId, assignee) in assignees) {
      final assignment = <String, Object?>{
        'teamId': teamId,
        'assigneeId': assigneeId,
        'assigneeName': assignee['name'],
        'department': assignee['department'],
        'creatorId': meId,
        'creatorName': me['name'],
        'title': title,
        'notes': notes,
        'dueDate': dueDate,
        'dueMinute': dueMinute,
        'durationMin': duration,
        'priority': priority,
        'checklist': [
          for (final text in steps)
            <String, Object?>{'id': _token(6), 'text': text, 'done': false},
        ],
        'status': 'assigned',
        'note': null,
        'report': null,
        'photos': <Object?>[],
        'reviewNote': null,
        'reviewerName': null,
        'createdAt': at,
        'updatedAt': at,
        'startedAt': null,
        'submittedAt': null,
        'reviewedAt': null,
        'approvedAt': null,
        'seq': _bump(team),
      };
      final id = _token(12);
      _store.assignments[id] = assignment;
      created.add((id, assignment, assignee));
    }
    _pruneAssignments();
    await _store.save();

    for (final (_, assignment, assignee) in created) {
      final chat = assignee['chatId'] as int?;
      if (chat != null) {
        await _safeSend(
            chat,
            Messages.teamAssigned(
                _lang(assignee), me['name'] as String, title, _due(assignment)));
      }
    }
    if (single) return _assignmentJson(created.single.$1, created.single.$2);
    return {
      'assignments': [for (final (id, a, _) in created) _assignmentJson(id, a)],
    };
  }

  Future<Map<String, Object?>> _editAssignment(String teamId, Map team,
      String assignmentId, Map<String, Object?> body) async {
    final a = _assignment(teamId, assignmentId);
    if (closedStatuses.contains(a['status'])) {
      throw const _HttpError(409, 'Finished tasks cannot be changed');
    }
    // Validate everything before changing anything.
    final changes = <String, Object?>{
      if (body.containsKey('title')) 'title': Relay._string(body, 'title', 200),
      if (body.containsKey('notes')) 'notes': _optionalText(body['notes'], 1000),
      if (body.containsKey('dueDate')) 'dueDate': _dueDate(body['dueDate']),
      if (body.containsKey('dueMinute')) 'dueMinute': _dueMinute(body['dueMinute']),
      if (body.containsKey('durationMin')) 'durationMin': _duration(body['durationMin']),
      if (body.containsKey('priority')) 'priority': _priority(body['priority']),
    };
    if (body.containsKey('checklist')) {
      final items = body['checklist'];
      if (items is! List || items.length > _config.maxChecklistItems) {
        throw _HttpError(400, 'checklist: at most ${_config.maxChecklistItems} steps');
      }
      final old = {
        for (final i in (a['checklist'] as List? ?? const []).cast<Map>()) i['id']: i,
      };
      changes['checklist'] = [
        for (final item in items)
          if (item is Map && _optionalText(item['text'], 200) != null)
            <String, Object?>{
              'id': old.containsKey(item['id']) ? item['id'] : _token(6),
              'text': _optionalText(item['text'], 200),
              'done': (old[item['id']]?['done'] as bool?) ?? false,
            }
          else
            throw const _HttpError(400, 'Each step needs text'),
      ];
    }
    a.addAll(changes);
    a['updatedAt'] = _clock().toUtc().toIso8601String();
    a['seq'] = _bump(team);
    await _store.save();
    return _assignmentJson(assignmentId, a);
  }

  /// Whether someone may move a task from [from] to [to].
  static bool canSetStatus(String from, String to,
      {required bool isAssignee, required bool isManager}) {
    if (from == to) return isAssignee || isManager;
    if (isAssignee) {
      final ok = switch (to) {
        'in_progress' => openStatuses.contains(from) || from == 'submitted',
        'submitted' => openStatuses.contains(from),
        'declined' => openStatuses.contains(from),
        'assigned' => from == 'declined',
        _ => false,
      };
      if (ok) return true;
    }
    if (isManager) {
      return switch (to) {
        'approved' => from == 'submitted',
        'returned' => from == 'submitted' || from == 'approved',
        'cancelled' => true,
        'assigned' => from == 'cancelled' || from == 'declined',
        _ => false,
      };
    }
    return false;
  }

  Future<Map<String, Object?>> _setStatus(String teamId, Map team, String meId,
      Map me, String assignmentId, Map<String, Object?> body) async {
    final a = _assignment(teamId, assignmentId);
    final status = Relay._string(body, 'status', 20);
    if (!_statuses.contains(status)) throw const _HttpError(400, 'Bad status');
    final previous = a['status'] as String;
    final isAssignee = a['assigneeId'] == meId;
    final isManager = me['role'] == 'manager';
    if (!canSetStatus(previous, status, isAssignee: isAssignee, isManager: isManager) ||
        // Only the people who already moved it there may repeat a change.
        (previous == status && !_mayRepeat(status, isAssignee, isManager))) {
      throw const _HttpError(403, 'Not allowed');
    }
    final note = _optionalText(body['note'], 1000);
    if ((status == 'submitted' || status == 'returned') && note == null) {
      throw _HttpError(
          400, status == 'submitted' ? 'Write a short report' : 'Say what to fix',
          code: 'note_required');
    }
    final noteField = switch (status) {
      'submitted' => 'report',
      'approved' || 'returned' => 'reviewNote',
      _ => 'note',
    };
    if (previous == status && (note == null || note == a[noteField])) {
      return _assignmentJson(assignmentId, a); // a retry of an applied change
    }

    final now = _clock().toUtc().toIso8601String();
    a['status'] = status;
    if (note != null || status == 'approved' || status == 'declined') a[noteField] = note;
    switch (status) {
      case 'in_progress':
        a['startedAt'] ??= now;
      case 'submitted':
        a['startedAt'] ??= now;
        a['submittedAt'] = now;
        a['approvedAt'] = null;
      case 'approved' || 'returned':
        a['reviewerName'] = me['name'];
        a['reviewedAt'] = now;
        a['approvedAt'] = status == 'approved' ? now : null;
      case 'assigned':
        a['submittedAt'] = null;
        a['approvedAt'] = null;
    }
    a['updatedAt'] = now;
    a['seq'] = _bump(team);
    await _store.save();

    if (previous != status) await _announce(teamId, a, status, me);
    return _assignmentJson(assignmentId, a);
  }

  static bool _mayRepeat(String status, bool isAssignee, bool isManager) =>
      switch (status) {
        'approved' || 'returned' || 'cancelled' => isManager,
        _ => isAssignee,
      };

  /// Tells the people concerned on Telegram about a status change.
  Future<void> _announce(String teamId, Map a, String status, Map by) async {
    final title = a['title'] as String;
    final who = a['assigneeName'] as String;
    if (status == 'submitted' || status == 'declined') {
      for (final manager in _managers(teamId)) {
        final chat = manager['chatId'] as int?;
        if (chat == null || identical(manager, by)) continue;
        await _safeSend(
            chat,
            status == 'submitted'
                ? Messages.teamSubmitted(_lang(manager), who, title, a['report'] as String)
                : Messages.teamDeclined(_lang(manager), who, title, a['note'] as String?));
      }
      return;
    }
    final assignee = _store.members[a['assigneeId']] as Map?;
    final chat = assignee?['chatId'] as int?;
    if (chat == null || identical(assignee, by)) return;
    final lang = _lang(assignee!);
    final text = switch (status) {
      'approved' => Messages.teamApproved(
          lang, by['name'] as String, title, a['reviewNote'] as String?),
      'returned' => Messages.teamReturned(
          lang, by['name'] as String, title, a['reviewNote'] as String),
      'cancelled' => Messages.teamCancelled(lang, title),
      _ => null,
    };
    if (text != null) await _safeSend(chat, text);
  }

  Future<Map<String, Object?>> _tick(String teamId, Map team, String meId,
      String assignmentId, String itemId, Map<String, Object?> body) async {
    final a = _assignment(teamId, assignmentId);
    if (a['assigneeId'] != meId) throw const _HttpError(403, 'Not allowed');
    if (!openStatuses.contains(a['status'])) {
      throw const _HttpError(409, 'This task is not open', code: 'not_open');
    }
    final done = body['done'];
    if (done is! bool) throw const _HttpError(400, 'done must be true or false');
    final item = (a['checklist'] as List? ?? const [])
        .cast<Map>()
        .where((i) => i['id'] == itemId)
        .firstOrNull;
    if (item == null) throw const _HttpError(404, 'No such step');
    if (item['done'] == done) return _assignmentJson(assignmentId, a);
    final now = _clock().toUtc().toIso8601String();
    item['done'] = done;
    if (done) _start(a, now);
    a['updatedAt'] = now;
    a['seq'] = _bump(team);
    await _store.save();
    return _assignmentJson(assignmentId, a);
  }

  /// Moves a task that is waiting to be started into `in_progress`.
  static void _start(Map a, String now) {
    if (a['status'] == 'in_progress') return;
    a['status'] = 'in_progress';
    a['startedAt'] ??= now;
  }

  // ----------------------------------------------------------------- photos

  PhotoStore _photoStore() =>
      _photos ?? (throw const _HttpError(503, 'Photos are not set up on this server'));

  Future<Map<String, Object?>> _addPhoto(HttpRequest request, String teamId,
      Map team, String meId, String assignmentId) async {
    Never fail(_HttpError e) => throw e;
    final PhotoStore store;
    final Map a;
    try {
      store = _photoStore();
      a = _assignment(teamId, assignmentId);
      if (a['assigneeId'] != meId) fail(const _HttpError(403, 'Not allowed'));
      if (!openStatuses.contains(a['status'])) {
        fail(const _HttpError(409, 'This task is not open', code: 'not_open'));
      }
      if ((a['photos'] as List? ?? const []).length >= _config.maxPhotosPerAssignment) {
        fail(_HttpError(400, 'At most ${_config.maxPhotosPerAssignment} photos',
            code: 'too_many_photos'));
      }
    } on _HttpError {
      await Relay._drain(request);
      rethrow;
    }
    final bytes = await Relay._rawBody(request, _config.maxPhotoBytes);
    final type = sniffImageType(bytes);
    if (type == null) {
      throw const _HttpError(415, 'Send a JPEG, PNG or WebP image', code: 'not_an_image');
    }
    // The task may have changed while the photo was uploading.
    if (!openStatuses.contains(a['status']) ||
        (a['photos'] as List? ?? const []).length >= _config.maxPhotosPerAssignment) {
      throw const _HttpError(409, 'This task changed; try again', code: 'not_open');
    }
    final id = _token(16);
    await store.put(id, bytes);
    final now = _clock().toUtc().toIso8601String();
    final photo = <String, Object?>{'id': id, 'type': type, 'size': bytes.length, 'at': now};
    a['photos'] = [...(a['photos'] as List? ?? const []), photo];
    _start(a, now);
    a['updatedAt'] = now;
    a['seq'] = _bump(team);
    await _store.save();
    return {'photo': photo, 'assignment': _assignmentJson(assignmentId, a)};
  }

  Future<void> _deletePhoto(String teamId, Map team, String meId,
      String assignmentId, String photoId) async {
    final a = _assignment(teamId, assignmentId);
    if (a['assigneeId'] != meId) throw const _HttpError(403, 'Not allowed');
    if (!openStatuses.contains(a['status'])) {
      throw const _HttpError(409, 'This task is not open', code: 'not_open');
    }
    _photoOf(a, photoId);
    a['photos'] = [
      for (final p in (a['photos'] as List).cast<Map>())
        if (p['id'] != photoId) p,
    ];
    a['updatedAt'] = _clock().toUtc().toIso8601String();
    a['seq'] = _bump(team);
    await _store.save();
    await _photoStore().delete(photoId);
  }

  Map _photoOf(Map a, String photoId) =>
      (a['photos'] as List? ?? const [])
          .cast<Map>()
          .where((p) => p['id'] == photoId)
          .firstOrNull ??
      (throw const _HttpError(404, 'No such photo'));

  Future<void> _dropPhotos(Map a) async {
    final store = _photos;
    if (store == null) return;
    for (final p in (a['photos'] as List? ?? const []).cast<Map>()) {
      try {
        await store.delete(p['id'] as String);
      } catch (e) {
        stderr.writeln('Deleting photo ${p['id']} failed: $e');
      }
    }
  }

  // ---------------------------------------------------------------- telegram

  /// Links a member's Telegram chat when they open their link. Returns
  /// false if [code] is not a member link code.
  Future<bool> _linkMemberTelegram(String code, int chatId) async {
    final entry = _store.members.entries
        .where((e) => (e.value as Map)['linkCode'] == code)
        .firstOrNull;
    if (entry == null) return false;
    final member = entry.value as Map;
    final created = DateTime.tryParse('${member['linkCreatedAt']}');
    member['linkCode'] = null;
    if (created == null || _clock().difference(created) > _config.pairingLifetime) {
      await _store.save();
      await _safeSend(chatId, Messages.badCode);
      return true;
    }
    member['chatId'] = chatId;
    final team = _store.teams[member['teamId']] as Map?;
    if (team != null) _bump(team);
    await _store.save();
    await _safeSend(
        chatId,
        Messages.teamLinked(_lang(member), member['name'] as String,
            (team?['name'] as String?) ?? ''));
    return true;
  }

  // ----------------------------------------------------------------- helpers

  (String, Map) _memberOf(String teamId, String accountId) {
    final e = _teamMembers(teamId)
        .where((e) => e.value['accountId'] == accountId)
        .firstOrNull;
    if (e == null) throw const _HttpError(404, 'Not a member of this team');
    return (e.key, e.value);
  }

  Map _assignment(String teamId, String id) {
    final a = _store.assignments[id] as Map?;
    if (a == null || a['teamId'] != teamId) {
      throw const _HttpError(404, 'No such assignment');
    }
    return a;
  }

  Iterable<MapEntry<String, Map>> _teamMembers(String teamId) => _store.members.entries
      .where((e) => (e.value as Map)['teamId'] == teamId)
      .map((e) => MapEntry(e.key, e.value as Map));

  Iterable<Map> _managers(String teamId) =>
      _teamMembers(teamId).map((e) => e.value).where((m) => m['role'] == 'manager');

  void _requireManager(bool isManager) {
    if (!isManager) throw const _HttpError(403, 'Admins only');
  }

  /// A member's email: their account's, or the one they were invited with.
  String? _emailOf(Map member) =>
      (_store.accounts[member['accountId']] as Map?)?['email'] as String? ??
      member['email'] as String?;

  /// Gives memberships waiting for [email] to the account that just signed
  /// in with it.
  void _claimInvitations(String accountId, String email) {
    for (final m in _store.members.values.cast<Map>().toList()) {
      if (m['accountId'] != null || m['email'] != email) continue;
      final teamId = m['teamId'];
      // One membership per team: an account already in it keeps its own.
      final already = _store.members.values.cast<Map>().any(
          (o) => o['teamId'] == teamId && o['accountId'] == accountId);
      if (already) continue;
      m['accountId'] = accountId;
      final team = _store.teams[teamId] as Map?;
      if (team != null) _bump(team);
    }
  }

  /// Advances the team's change counter and returns the new value.
  int _bump(Map team) => team['seq'] = (team['seq'] as int) + 1;

  static String _lang(Map member) => member['language'] == 'am' ? 'am' : 'en';

  static String _due(Map a) {
    final minute = a['dueMinute'] as int?;
    if (minute == null) return a['dueDate'] as String;
    final hh = (minute ~/ 60).toString().padLeft(2, '0');
    final mm = (minute % 60).toString().padLeft(2, '0');
    return '${a['dueDate']} $hh:$mm';
  }

  static String _dueDate(Object? value) {
    if (value is! String ||
        !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value) ||
        DateTime.tryParse(value) == null) {
      throw const _HttpError(400, 'dueDate must be YYYY-MM-DD');
    }
    return value;
  }

  static int? _dueMinute(Object? value) {
    if (value != null && (value is! int || value < 0 || value >= 1440)) {
      throw const _HttpError(400, 'dueMinute must be 0..1439');
    }
    return value as int?;
  }

  static int _duration(Object? value) {
    if (value is! int || value < 0 || value > 24 * 60) {
      throw const _HttpError(400, 'durationMin must be 0..1440');
    }
    return value;
  }

  static String _priority(Object? value) {
    if (!_priorities.contains(value)) throw const _HttpError(400, 'Bad priority');
    return value as String;
  }

  /// Trimmed text cut to [max] characters, or null when blank.
  static String? _optionalText(Object? value, int max) {
    if (value is! String || value.trim().isEmpty) return null;
    final t = value.trim();
    return t.length > max ? t.substring(0, max) : t;
  }

  static String? _department(Object? value) => _optionalText(value, 60);

  List<String> _checklistTexts(Object? value) {
    if (value == null) return const [];
    if (value is! List || value.length > _config.maxChecklistItems) {
      throw _HttpError(400, 'checklist: at most ${_config.maxChecklistItems} steps');
    }
    return [
      for (final v in value)
        _optionalText(v, 200) ?? (throw const _HttpError(400, 'Each step needs text')),
    ];
  }

  String _inviteCode() {
    String make() => List.generate(
        8, (_) => _codeAlphabet[_random.nextInt(_codeAlphabet.length)]).join();
    var code = make();
    while (_store.teams.values.any((t) => (t as Map)['inviteCode'] == code)) {
      code = make();
    }
    return code;
  }

  /// "abcd-2345" → "ABCD2345": case, spaces and dashes do not matter.
  static String normalizeInviteCode(String code) =>
      code.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  /// Deletes tasks finished more than 400 days ago (kept for yearly
  /// reviews), with their photos.
  void _pruneAssignments() {
    final now = _clock();
    final old = [
      for (final e in _store.assignments.entries)
        if (closedStatuses.contains((e.value as Map)['status']) &&
            now.difference(DateTime.parse((e.value as Map)['updatedAt'] as String)) >
                const Duration(days: 400))
          e.key,
    ];
    for (final id in old) {
      unawaited(_dropPhotos(_store.assignments.remove(id) as Map));
    }
  }

  static Map<String, Object?> _teamJson(String id, Map team, {required bool isManager}) => {
        'id': id,
        'name': team['name'],
        if (isManager) 'inviteCode': team['inviteCode'],
        'seq': team['seq'],
      };

  Map<String, Object?> _memberJson(String id, Map m) => {
        'id': id,
        'name': m['name'],
        'role': m['role'],
        'department': m['department'],
        'email': _emailOf(m),
        'pending': m['accountId'] == null,
        'telegramLinked': m['chatId'] != null,
      };

  static Map<String, Object?> _assignmentJson(String id, Map a) => {
        'id': id,
        for (final key in const [
          'teamId', 'assigneeId', 'assigneeName', 'department', 'creatorName', //
          'title', 'notes', 'dueDate', 'dueMinute', 'durationMin', 'priority',
          'status', 'note', 'report', 'reviewNote', 'reviewerName',
          'createdAt', 'updatedAt', 'startedAt', 'submittedAt', 'reviewedAt',
          'approvedAt', 'seq',
        ])
          key: a[key],
        'checklist': a['checklist'] ?? const [],
        'photos': [
          for (final p in (a['photos'] as List? ?? const []).cast<Map>())
            {'id': p['id'], 'type': p['type'], 'size': p['size'], 'at': p['at']},
        ],
      };
}
