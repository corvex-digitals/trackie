part of '../relay.dart';

/// Team assignments: a manager creates a team, members join with an invite
/// code, the manager assigns tasks, and members report them done (or
/// decline them). Phones sync with `GET …/assignments?since=SEQ`; each team
/// has a change counter (`seq`) that every assignment change advances.
///
/// Members are email accounts (see `accounts.dart`), not phones, so a
/// person keeps their team and record when they change phones.
///
/// API (all need the device's bearer token, signed in to an account):
///
/// * `POST /v1/teams {name, displayName, language}` → `{team, me}` (creator
///   becomes the manager)
/// * `POST /v1/teams/join {code, displayName, language}` → `{team, me}`
/// * `GET /v1/teams/T` → `{team, me, members}`
/// * `DELETE /v1/teams/T` (manager) deletes the team
/// * `POST /v1/teams/T/invite` (manager) → new `{inviteCode}`
/// * `DELETE /v1/teams/T/members/M` (manager removes M, or M leaves)
/// * `POST /v1/teams/T/telegram` → `{link}` for updates on Telegram
/// * `POST /v1/teams/T/assignments {assigneeId, title, notes, dueDate,
///   dueMinute, durationMin, priority}` (manager) → assignment
/// * `GET /v1/teams/T/assignments?since=N` → `{assignments, seq}`; managers
///   get the team's, members their own
/// * `POST /v1/teams/T/assignments/A/status {status, note}`: the assignee
///   sets `done`, `declined` or `assigned` (reopen); the manager `cancelled`
///   or `assigned`
extension TeamsApi on Relay {
  static const _codeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static const _statuses = {'assigned', 'done', 'declined', 'cancelled'};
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
      case ['members', final memberId] when method == 'DELETE':
        if (memberId == meId && isManager) {
          throw const _HttpError(400, 'A manager deletes the team instead');
        }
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
        final body = await Relay._body(request);
        return _createAssignment(teamId, team, meId, me, body);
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
      case ['assignments', final assignmentId, 'status'] when method == 'POST':
        final body = await Relay._body(request);
        return _setStatus(teamId, team, meId, me, assignmentId, body);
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

  Map<String, Object?> _newMember(String teamId, String accountId, String name,
          String role, Map<String, Object?> body) =>
      <String, Object?>{
        'teamId': teamId,
        'accountId': accountId,
        'name': name,
        'role': role,
        'language': body['language'] == 'am' ? 'am' : 'en',
        'chatId': null,
        'linkCode': null,
        'joinedAt': _clock().toUtc().toIso8601String(),
      };

  Future<void> _deleteTeam(String teamId) async {
    final chats = [
      for (final e in _teamMembers(teamId))
        if (e.value['role'] != 'manager' && e.value['chatId'] != null)
          (e.value['chatId'] as int, _lang(e.value)),
    ];
    final name = (_store.teams.remove(teamId) as Map)['name'] as String;
    _store.members.removeWhere((_, m) => (m as Map)['teamId'] == teamId);
    _store.assignments.removeWhere((_, a) => (a as Map)['teamId'] == teamId);
    await _store.save();
    for (final (chat, lang) in chats) {
      await _safeSend(chat, Messages.teamDeleted(lang, name));
    }
  }

  Future<void> _removeMember(String teamId, Map team, String memberId) async {
    final member = _store.members[memberId] as Map?;
    if (member == null || member['teamId'] != teamId) {
      throw const _HttpError(404, 'No such member');
    }
    if (member['role'] == 'manager') {
      throw const _HttpError(400, 'A manager deletes the team instead');
    }
    // Their open tasks are cancelled so the manager's list stays accurate.
    for (final a in _store.assignments.values.cast<Map>()) {
      if (a['assigneeId'] == memberId && a['status'] == 'assigned') {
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

  Future<Map<String, Object?>> _createAssignment(String teamId, Map team,
      String meId, Map me, Map<String, Object?> body) async {
    final now = _clock();
    final recent = (_assignCounts[teamId] ?? [])
      ..removeWhere((t) => now.difference(t) > const Duration(days: 1));
    if (recent.length >= _config.maxAssignmentsPerTeamPerDay) {
      throw const _HttpError(429, 'Too many assignments today');
    }

    final assigneeId = Relay._string(body, 'assigneeId', 40);
    final assignee = _store.members[assigneeId] as Map?;
    if (assignee == null || assignee['teamId'] != teamId) {
      throw const _HttpError(400, 'Unknown assignee');
    }
    final dueDate = Relay._string(body, 'dueDate', 10);
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(dueDate) ||
        DateTime.tryParse(dueDate) == null) {
      throw const _HttpError(400, 'dueDate must be YYYY-MM-DD');
    }
    final dueMinute = body['dueMinute'];
    if (dueMinute != null && (dueMinute is! int || dueMinute < 0 || dueMinute >= 1440)) {
      throw const _HttpError(400, 'dueMinute must be 0..1439');
    }
    final duration = body['durationMin'] ?? 30;
    if (duration is! int || duration < 0 || duration > 24 * 60) {
      throw const _HttpError(400, 'durationMin must be 0..1440');
    }
    final priority = body['priority'] ?? 'normal';
    if (!_priorities.contains(priority)) throw const _HttpError(400, 'Bad priority');
    final notes = body['notes'];
    final notesText = notes is String && notes.trim().isNotEmpty
        ? (notes.trim().length > 1000 ? notes.trim().substring(0, 1000) : notes.trim())
        : null;

    _assignCounts[teamId] = recent..add(now);
    final id = _token(12);
    final assignment = <String, Object?>{
      'teamId': teamId,
      'assigneeId': assigneeId,
      'assigneeName': assignee['name'],
      'creatorId': meId,
      'creatorName': me['name'],
      'title': Relay._string(body, 'title', 200),
      'notes': notesText,
      'dueDate': dueDate,
      'dueMinute': dueMinute,
      'durationMin': duration,
      'priority': priority,
      'status': 'assigned',
      'note': null,
      'createdAt': now.toUtc().toIso8601String(),
      'updatedAt': now.toUtc().toIso8601String(),
      'completedAt': null,
      'seq': _bump(team),
    };
    _store.assignments[id] = assignment;
    _pruneAssignments();
    await _store.save();

    final chat = assignee['chatId'] as int?;
    if (chat != null) {
      await _safeSend(
          chat,
          Messages.teamAssigned(_lang(assignee), me['name'] as String,
              assignment['title'] as String, _due(assignment)));
    }
    return _assignmentJson(id, assignment);
  }

  Future<Map<String, Object?>> _setStatus(String teamId, Map team, String meId,
      Map me, String assignmentId, Map<String, Object?> body) async {
    final a = _store.assignments[assignmentId] as Map?;
    if (a == null || a['teamId'] != teamId) {
      throw const _HttpError(404, 'No such assignment');
    }
    final status = Relay._string(body, 'status', 20);
    if (!_statuses.contains(status)) throw const _HttpError(400, 'Bad status');
    final isAssignee = a['assigneeId'] == meId;
    final isManager = me['role'] == 'manager';
    final allowed = (isAssignee && {'done', 'declined', 'assigned'}.contains(status) &&
            a['status'] != 'cancelled') ||
        (isManager && {'cancelled', 'assigned'}.contains(status));
    if (!allowed) throw const _HttpError(403, 'Not allowed');

    final note = body['note'];
    final previous = a['status'];
    if (previous == status && (note == null || note == a['note'])) {
      return _assignmentJson(assignmentId, a); // retry of an applied change
    }
    final now = _clock().toUtc().toIso8601String();
    a['status'] = status;
    if (note is String) {
      a['note'] = note.trim().isEmpty
          ? null
          : (note.trim().length > 500 ? note.trim().substring(0, 500) : note.trim());
    }
    a['completedAt'] = status == 'done' ? now : null;
    a['updatedAt'] = now;
    a['seq'] = _bump(team);
    await _store.save();

    if (previous != status) {
      final title = a['title'] as String;
      if (status == 'done' || status == 'declined') {
        for (final manager in _managers(teamId)) {
          final chat = manager['chatId'] as int?;
          if (chat == null) continue;
          await _safeSend(
              chat,
              status == 'done'
                  ? Messages.teamDone(_lang(manager), a['assigneeName'] as String, title,
                      a['note'] as String?)
                  : Messages.teamDeclined(_lang(manager), a['assigneeName'] as String,
                      title, a['note'] as String?));
        }
      } else if (status == 'cancelled') {
        final assignee = _store.members[a['assigneeId']] as Map?;
        final chat = assignee?['chatId'] as int?;
        if (chat != null) {
          await _safeSend(chat, Messages.teamCancelled(_lang(assignee!), title));
        }
      }
    }
    return _assignmentJson(assignmentId, a);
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

  Iterable<MapEntry<String, Map>> _teamMembers(String teamId) => _store.members.entries
      .where((e) => (e.value as Map)['teamId'] == teamId)
      .map((e) => MapEntry(e.key, e.value as Map));

  Iterable<Map> _managers(String teamId) =>
      _teamMembers(teamId).map((e) => e.value).where((m) => m['role'] == 'manager');

  void _requireManager(bool isManager) {
    if (!isManager) throw const _HttpError(403, 'Managers only');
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

  void _pruneAssignments() {
    final now = _clock();
    _store.assignments.removeWhere((_, value) {
      final a = value as Map;
      if (a['status'] == 'assigned') return false;
      final updated = DateTime.parse(a['updatedAt'] as String);
      // A year and a bit, for yearly performance reviews.
      return now.difference(updated) > const Duration(days: 400);
    });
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
        'email': (_store.accounts[m['accountId']] as Map?)?['email'],
        'telegramLinked': m['chatId'] != null,
      };

  static Map<String, Object?> _assignmentJson(String id, Map a) => {
        'id': id,
        for (final key in const [
          'teamId', 'assigneeId', 'assigneeName', 'creatorName', 'title', 'notes', //
          'dueDate', 'dueMinute', 'durationMin', 'priority', 'status', 'note',
          'createdAt', 'updatedAt', 'completedAt', 'seq',
        ])
          key: a[key],
      };
}
