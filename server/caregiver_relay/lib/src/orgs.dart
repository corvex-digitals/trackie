part of '../relay.dart';

/// Organizations (Trackie Pro): a company's profile, its people and the
/// tasks its admins give them. Members do a task and submit it with a
/// short report; an admin approves it or sends it back. Phones sync with
/// `GET …/assignments?since=SEQ`; each organization has a change counter
/// (`seq`) that every change advances.
///
/// Roles: one `owner` (billing, deleting the organization, choosing
/// admins), any number of `admin`s (everything else) and `member`s (their
/// own tasks). Members are email accounts (see `accounts.dart`), not
/// phones, so a person keeps their organization and record when they change
/// phones. Admins can add people by email before they install the app: such
/// a member is `pending` until someone signs in with that email, and can
/// already be given tasks. Admin actions are kept in an audit log.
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
/// API (signed in to an account: a phone's bearer token or a console
/// session, see `relay.dart`):
///
/// * `POST /v1/orgs {name, displayName, language, industry?, size?,
///   location?, website?}` → `{org, me}` (the creator is the owner)
/// * `POST /v1/orgs/join {code, displayName, language}` → `{org, me}`
/// * `GET /v1/orgs/O` → `{org, me, members, departments}`
/// * `PATCH /v1/orgs/O {name?, industry?, size?, location?, website?}`
///   (admin) → `{org}`
/// * `POST|GET|DELETE /v1/orgs/O/logo` (admin; any member may GET): the
///   organization's logo, a JPEG, PNG or WebP image
/// * `DELETE /v1/orgs/O` (owner) deletes the organization
/// * `POST /v1/orgs/O/owner {memberId}` (owner) hands ownership over; the
///   old owner stays as an admin
/// * `POST /v1/orgs/O/invite` (admin) → new `{inviteCode}`
/// * `POST /v1/orgs/O/people {people: [{email, name, department?, role?}]}`
///   (admin; only the owner may add admins) adds people by email →
///   `{added: [member], skipped: [{email, reason}]}`
/// * `PATCH /v1/orgs/O/members/M {name?, department?, role?}` (admin; only
///   the owner changes roles, between `admin` and `member`)
/// * `DELETE /v1/orgs/O/members/M` (admin removes a member, the owner an
///   admin, or M leaves; the owner hands ownership over first)
/// * `GET /v1/orgs/O/audit?before=N&limit=50` (admin) → `{entries, next}`,
///   newest first
/// * `POST /v1/orgs/O/telegram` → `{link}` for updates on Telegram
/// * `POST /v1/orgs/O/assignments {assigneeId | assigneeIds, title, notes,
///   dueDate, dueMinute, durationMin, priority, checklist: [text]}` (admin)
///   → the assignment, or `{assignments}` when `assigneeIds` was given
/// * `PATCH /v1/orgs/O/assignments/A {title?, notes?, dueDate?, dueMinute?,
///   durationMin?, priority?, checklist?: [{id?, text}]}` (admin); steps
///   that keep their id keep their tick
/// * `GET /v1/orgs/O/assignments?since=N` → `{assignments, seq}`; admins
///   get the organization's, members their own
/// * `POST /v1/orgs/O/assignments/A/status {status, note}`; see the
///   diagram. `note` is the report for `submitted` (required), the reason
///   for `returned` (required), an optional comment for `approved` and
///   `declined`.
/// * `POST /v1/orgs/O/assignments/A/checklist/I {done}` (assignee)
/// * `POST /v1/orgs/O/assignments/A/photos` (assignee, body: a JPEG, PNG
///   or WebP image) → `{photo, assignment}`; `GET …/photos/P` (assignee or
///   admin) → the image; `DELETE …/photos/P` (assignee, while open)
extension OrgsApi on Relay {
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

  Future<Map<String, Object?>?> _routeOrgs(
      HttpRequest request, String accountId, List<String> rest) async {
    final method = request.method;
    if (rest.isEmpty && method == 'POST') {
      final body = await Relay._body(request);
      return _createOrg(accountId, body);
    }
    if (rest.length == 1 && rest[0] == 'join' && method == 'POST') {
      final body = await Relay._body(request);
      return _joinOrg(
          accountId, body, request.connectionInfo?.remoteAddress.address ?? '?');
    }
    if (rest.isEmpty) throw const _HttpError(404, 'Not found');

    final orgId = rest[0];
    final org = _store.orgs[orgId] as Map?;
    if (org == null) throw const _HttpError(404, 'No such organization');
    final (meId, me) = _memberOf(orgId, accountId);
    final isAdmin = _isAdmin(me);
    final isOwner = me['role'] == 'owner';

    switch (rest.sublist(1)) {
      case [] when method == 'GET':
        final members = [
          for (final e in _orgMembers(orgId)) _memberJson(e.key, e.value),
        ];
        return {
          'org': _orgJson(orgId, org, isAdmin: isAdmin),
          'me': _memberJson(meId, me),
          'members': members,
          'departments': ({
            for (final m in members)
              if (m['department'] != null) m['department'] as String,
          }.toList()
            ..sort()),
        };
      case [] when method == 'PATCH':
        _requireAdmin(isAdmin);
        final body = await Relay._body(request);
        return _updateOrg(orgId, org, meId, me, body);
      case [] when method == 'DELETE':
        _requireOwner(isOwner);
        await _deleteOrg(orgId);
        return null;
      case ['logo'] when method == 'POST':
        return _setLogo(request, orgId, org, meId, me, isAdmin: isAdmin);
      case ['logo'] when method == 'GET':
        await Relay._drain(request);
        final logo = org['logo'] as Map?;
        final bytes = logo == null ? null : await _photoStore().get(logo['id'] as String);
        if (bytes == null) throw const _HttpError(404, 'No logo');
        throw _Bytes(logo!['type'] as String, bytes);
      case ['logo'] when method == 'DELETE':
        _requireAdmin(isAdmin);
        await Relay._drain(request);
        final logo = org.remove('logo') as Map?;
        if (logo != null) {
          _bump(org);
          _audit(orgId, meId, me, 'org.logo_removed');
          await _store.save();
          await _photoStore().delete(logo['id'] as String);
        }
        return null;
      case ['owner'] when method == 'POST':
        _requireOwner(isOwner);
        final body = await Relay._body(request);
        return _transferOwnership(orgId, org, meId, me, Relay._string(body, 'memberId', 40));
      case ['invite'] when method == 'POST':
        _requireAdmin(isAdmin);
        await Relay._drain(request);
        org['inviteCode'] = _inviteCode();
        _audit(orgId, meId, me, 'org.invite_code_changed');
        await _store.save();
        return {'inviteCode': org['inviteCode']};
      case ['people'] when method == 'POST':
        _requireAdmin(isAdmin);
        final body = await Relay._body(request, maxBytes: 128 * 1024);
        return _addPeople(orgId, org, meId, me, body);
      case ['members', final memberId] when method == 'PATCH':
        _requireAdmin(isAdmin);
        final body = await Relay._body(request);
        return _updateMember(orgId, org, meId, me, memberId, body);
      case ['members', final memberId] when method == 'DELETE':
        if (memberId != meId) _requireAdmin(isAdmin);
        await _removeMember(orgId, org, memberId, meId, me);
        return null;
      case ['audit'] when method == 'GET':
        _requireAdmin(isAdmin);
        await Relay._drain(request);
        return _auditPage(orgId, request.uri.queryParameters);
      case ['telegram'] when method == 'POST':
        await Relay._drain(request);
        me['linkCode'] = _token(18);
        me['linkCreatedAt'] = _clock().toUtc().toIso8601String();
        await _store.save();
        return {'link': 'https://t.me/${_config.botUsername}?start=${me['linkCode']}'};
      case ['assignments'] when method == 'POST':
        _requireAdmin(isAdmin);
        final body = await Relay._body(request, maxBytes: 64 * 1024);
        return _createAssignments(orgId, org, meId, me, body);
      case ['assignments'] when method == 'GET':
        final since = int.tryParse(request.uri.queryParameters['since'] ?? '') ?? 0;
        await Relay._drain(request);
        return {
          'assignments': [
            for (final e in _store.assignments.entries)
              if ((e.value as Map)['orgId'] == orgId &&
                  ((e.value as Map)['seq'] as int) > since &&
                  (isAdmin || (e.value as Map)['assigneeId'] == meId))
                _assignmentJson(e.key, e.value as Map),
          ],
          'seq': org['seq'] as int,
        };
      case ['assignments', final assignmentId] when method == 'PATCH':
        _requireAdmin(isAdmin);
        final body = await Relay._body(request, maxBytes: 64 * 1024);
        return _editAssignment(orgId, org, meId, me, assignmentId, body);
      case ['assignments', final assignmentId, 'status'] when method == 'POST':
        final body = await Relay._body(request);
        return _setStatus(orgId, org, meId, me, assignmentId, body);
      case ['assignments', final assignmentId, 'checklist', final itemId]
          when method == 'POST':
        final body = await Relay._body(request);
        return _tick(orgId, org, meId, assignmentId, itemId, body);
      case ['assignments', final assignmentId, 'photos'] when method == 'POST':
        return _addPhoto(request, orgId, org, meId, assignmentId);
      case ['assignments', final assignmentId, 'photos', final photoId]
          when method == 'GET':
        await Relay._drain(request);
        final a = _assignment(orgId, assignmentId);
        if (a['assigneeId'] != meId) _requireAdmin(isAdmin);
        final photo = _photoOf(a, photoId);
        final bytes = await _photoStore().get(photoId);
        if (bytes == null) throw const _HttpError(404, 'Photo is gone');
        throw _Bytes(photo['type'] as String, bytes);
      case ['assignments', final assignmentId, 'photos', final photoId]
          when method == 'DELETE':
        await Relay._drain(request);
        await _deletePhoto(orgId, org, meId, assignmentId, photoId);
        return null;
    }
    throw const _HttpError(404, 'Not found');
  }

  // ------------------------------------------------------------------ orgs

  Future<Map<String, Object?>> _createOrg(
      String accountId, Map<String, Object?> body) async {
    final name = Relay._string(body, 'name', 80);
    final displayName = Relay._string(body, 'displayName', 80);
    final now = _clock().toUtc().toIso8601String();
    final orgId = _token(12);
    final profile = _profile(body);
    final org = <String, Object?>{
      'name': name,
      ...profile,
      'plan': 'pilot',
      'inviteCode': _inviteCode(),
      'seq': 0,
      'createdAt': now,
    };
    _store.orgs[orgId] = org;
    final memberId = _token(12);
    final me = _newMember(orgId, accountId, displayName, 'owner', body);
    _store.members[memberId] = me;
    _audit(orgId, memberId, me, 'org.created', summary: name);
    await _store.save();
    return {
      'org': _orgJson(orgId, org, isAdmin: true),
      'me': _memberJson(memberId, me),
    };
  }

  Future<Map<String, Object?>> _joinOrg(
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
    final entry = _store.orgs.entries
        .where((e) => (e.value as Map)['inviteCode'] == code)
        .firstOrNull;
    if (entry == null) {
      failures.add(now);
      throw const _HttpError(404, 'Unknown invite code');
    }
    final orgId = entry.key;
    final org = entry.value as Map;

    // Joining again with the same account returns the existing membership.
    final existing = _orgMembers(orgId)
        .where((e) => e.value['accountId'] == accountId)
        .firstOrNull;
    if (existing != null) {
      return {
        'org': _orgJson(orgId, org, isAdmin: _isAdmin(existing.value)),
        'me': _memberJson(existing.key, existing.value),
      };
    }
    if (_orgMembers(orgId).length >= _config.maxMembersPerOrg) {
      throw const _HttpError(429, 'This organization is full', code: 'org_full');
    }
    final memberId = _token(12);
    final me = _newMember(orgId, accountId, displayName, 'member', body);
    _store.members[memberId] = me;
    _bump(org);
    _audit(orgId, memberId, me, 'member.joined', target: memberId,
        summary: 'with the invite code');
    await _store.save();

    for (final admin in _admins(orgId)) {
      final chat = admin['chatId'] as int?;
      if (chat != null) {
        await _safeSend(chat,
            Messages.teamJoined(_lang(admin), displayName, org['name'] as String));
      }
    }
    return {
      'org': _orgJson(orgId, org, isAdmin: false),
      'me': _memberJson(memberId, me),
    };
  }

  /// Profile fields from a request body; only the keys present are returned.
  static Map<String, Object?> _profile(Map<String, Object?> body) {
    final website = body['website'];
    if (website is String &&
        website.trim().isNotEmpty &&
        !RegExp(r'^https?://[^\s]+$').hasMatch(website.trim())) {
      throw const _HttpError(400, 'website must start with http:// or https://');
    }
    return {
      if (body.containsKey('industry')) 'industry': _optionalText(body['industry'], 60),
      if (body.containsKey('size')) 'size': _optionalText(body['size'], 20),
      if (body.containsKey('location')) 'location': _optionalText(body['location'], 80),
      if (body.containsKey('website')) 'website': _optionalText(website, 200),
    };
  }

  Future<Map<String, Object?>> _updateOrg(String orgId, Map org, String meId,
      Map me, Map<String, Object?> body) async {
    final changes = {
      if (body.containsKey('name')) 'name': Relay._string(body, 'name', 80),
      ..._profile(body),
    };
    final changed = [
      for (final e in changes.entries)
        if (org[e.key] != e.value) e.key,
    ];
    if (changed.isNotEmpty) {
      org.addAll(changes);
      _bump(org);
      _audit(orgId, meId, me, 'org.updated', summary: changed.join(', '));
      await _store.save();
    }
    return {'org': _orgJson(orgId, org, isAdmin: true)};
  }

  Future<Map<String, Object?>> _setLogo(HttpRequest request, String orgId,
      Map org, String meId, Map me, {required bool isAdmin}) async {
    final PhotoStore store;
    try {
      _requireAdmin(isAdmin);
      store = _photoStore();
    } on _HttpError {
      await Relay._drain(request);
      rethrow;
    }
    final bytes = await Relay._rawBody(request, _config.maxPhotoBytes);
    final type = sniffImageType(bytes);
    if (type == null) {
      throw const _HttpError(415, 'Send a JPEG, PNG or WebP image', code: 'not_an_image');
    }
    final id = _token(16);
    await store.put(id, bytes);
    final old = org['logo'] as Map?;
    org['logo'] = <String, Object?>{'id': id, 'type': type};
    _bump(org);
    _audit(orgId, meId, me, 'org.logo_changed');
    await _store.save();
    if (old != null) await store.delete(old['id'] as String);
    return {'org': _orgJson(orgId, org, isAdmin: true)};
  }

  Future<Map<String, Object?>> _transferOwnership(
      String orgId, Map org, String meId, Map me, String memberId) async {
    final member = _store.members[memberId] as Map?;
    if (member == null || member['orgId'] != orgId) {
      throw const _HttpError(404, 'No such member');
    }
    if (memberId == meId) return {'me': _memberJson(meId, me)};
    if (member['accountId'] == null) {
      throw const _HttpError(400, 'They have not signed in yet', code: 'pending_member');
    }
    member['role'] = 'owner';
    me['role'] = 'admin';
    _bump(org);
    _audit(orgId, meId, me, 'org.owner_changed', target: memberId,
        summary: member['name'] as String);
    await _store.save();
    return {'me': _memberJson(meId, me), 'owner': _memberJson(memberId, member)};
  }

  Map<String, Object?> _newMember(String orgId, String? accountId, String name,
          String role, Map<String, Object?> body) =>
      <String, Object?>{
        'orgId': orgId,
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
  Future<Map<String, Object?>> _addPeople(String orgId, Map org, String meId,
      Map me, Map<String, Object?> body) async {
    final people = body['people'];
    if (people is! List || people.isEmpty) throw const _HttpError(400, 'Missing people');
    final added = <Map<String, Object?>>[];
    final skipped = <Map<String, Object?>>[];
    final taken = {for (final e in _orgMembers(orgId)) _emailOf(e.value)};
    var count = _orgMembers(orgId).length;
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
      if (count >= _config.maxMembersPerOrg) {
        skipped.add({'email': email, 'reason': 'org_full'});
        continue;
      }
      final role = person['role'] ?? 'member';
      if (role != 'admin' && role != 'member') {
        skipped.add({'email': email, 'reason': 'bad_role'});
        continue;
      }
      if (role == 'admin' && me['role'] != 'owner') {
        skipped.add({'email': email, 'reason': 'owner_only'});
        continue;
      }
      final name = _optionalText(person['name'], 80) ?? email.split('@').first;
      final accountId = _store.accounts.entries
          .where((e) => (e.value as Map)['email'] == email)
          .firstOrNull
          ?.key;
      final member = _newMember(orgId, accountId, name, role as String, person)
        ..['email'] = email
        ..['department'] = _department(person['department']);
      final memberId = _token(12);
      _store.members[memberId] = member;
      taken.add(email);
      count++;
      added.add(_memberJson(memberId, member));
    }
    if (added.isNotEmpty) {
      _bump(org);
      _audit(orgId, meId, me, 'member.added',
          summary: [for (final m in added) m['email']].join(', '));
      await _store.save();
    }
    return {'added': added, 'skipped': skipped};
  }

  Future<Map<String, Object?>> _updateMember(String orgId, Map org, String meId,
      Map me, String memberId, Map<String, Object?> body) async {
    final member = _store.members[memberId] as Map?;
    if (member == null || member['orgId'] != orgId) {
      throw const _HttpError(404, 'No such member');
    }
    final role = body['role'];
    if (body.containsKey('role') && role != member['role']) {
      if (me['role'] != 'owner') throw const _HttpError(403, 'Only the owner changes roles');
      if (role != 'admin' && role != 'member') throw const _HttpError(400, 'Bad role');
      if (member['role'] == 'owner') {
        throw const _HttpError(400, 'Hand ownership over instead', code: 'owner_role');
      }
    }
    final changes = {
      if (body.containsKey('name')) 'name': Relay._string(body, 'name', 80),
      if (body.containsKey('department')) 'department': _department(body['department']),
      if (body.containsKey('role')) 'role': role,
    };
    final changed = [
      for (final e in changes.entries)
        if (member[e.key] != e.value) '${e.key}: ${e.value ?? '-'}',
    ];
    member.addAll(changes);
    if (changed.isNotEmpty) {
      _audit(orgId, meId, me, 'member.updated', target: memberId,
          summary: '${member['name']} (${changed.join(', ')})');
    }
    // Unfinished tasks show the person's current name and department.
    for (final a in _store.assignments.values.cast<Map>()) {
      if (a['assigneeId'] == memberId && !closedStatuses.contains(a['status'])) {
        a['assigneeName'] = member['name'];
        a['department'] = member['department'];
        a['seq'] = _bump(org);
      }
    }
    _bump(org);
    await _store.save();
    return _memberJson(memberId, member);
  }

  Future<void> _deleteOrg(String orgId) async {
    final chats = [
      for (final e in _orgMembers(orgId))
        if (!_isAdmin(e.value) && e.value['chatId'] != null)
          (e.value['chatId'] as int, _lang(e.value)),
    ];
    final org = _store.orgs.remove(orgId) as Map;
    final name = org['name'] as String;
    _store.members.removeWhere((_, m) => (m as Map)['orgId'] == orgId);
    final gone = [
      for (final a in _store.assignments.values.cast<Map>())
        if (a['orgId'] == orgId) a,
    ];
    _store.assignments.removeWhere((_, a) => (a as Map)['orgId'] == orgId);
    _store.audit.removeWhere((e) => (e as Map)['orgId'] == orgId);
    await _store.save();
    final logo = org['logo'] as Map?;
    if (logo != null && _photos != null) await _photos.delete(logo['id'] as String);
    for (final a in gone) {
      await _dropPhotos(a);
    }
    for (final (chat, lang) in chats) {
      await _safeSend(chat, Messages.teamDeleted(lang, name));
    }
  }

  /// Removes [memberId], by [byId] (the member themselves when leaving).
  Future<void> _removeMember(
      String orgId, Map org, String memberId, String byId, Map by) async {
    final member = _store.members[memberId] as Map?;
    if (member == null || member['orgId'] != orgId) {
      throw const _HttpError(404, 'No such member');
    }
    if (member['role'] == 'owner') {
      throw const _HttpError(
          400, 'The owner hands ownership over, or deletes the organization',
          code: 'owner_cannot_leave');
    }
    if (member['role'] == 'admin' && memberId != byId && by['role'] != 'owner') {
      throw const _HttpError(403, 'Only the owner removes admins');
    }
    // Their unfinished tasks are cancelled so the admins' list stays
    // accurate. Work already submitted still waits for review.
    for (final a in _store.assignments.values.cast<Map>()) {
      if (a['assigneeId'] == memberId && openStatuses.contains(a['status'])) {
        a['status'] = 'cancelled';
        a['updatedAt'] = _clock().toUtc().toIso8601String();
        a['seq'] = _bump(org);
      }
    }
    _store.members.remove(memberId);
    _bump(org);
    _audit(orgId, byId, by, memberId == byId ? 'member.left' : 'member.removed',
        target: memberId, summary: member['name'] as String);
    await _store.save();
  }

  // ------------------------------------------------------------ assignments

  Future<Map<String, Object?>> _createAssignments(String orgId, Map org,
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
      if (m == null || m['orgId'] != orgId) {
        throw const _HttpError(400, 'Unknown assignee');
      }
      assignees.add((id, m));
    }

    final now = _clock();
    final recent = (_assignCounts[orgId] ?? [])
      ..removeWhere((t) => now.difference(t) > const Duration(days: 1));
    if (recent.length + assignees.length > _config.maxAssignmentsPerOrgPerDay) {
      throw const _HttpError(429, 'Too many assignments today');
    }

    final title = Relay._string(body, 'title', 200);
    final dueDate = _dueDate(body['dueDate']);
    final dueMinute = _dueMinute(body['dueMinute']);
    final duration = _duration(body['durationMin'] ?? 30);
    final priority = _priority(body['priority'] ?? 'normal');
    final notes = _optionalText(body['notes'], 1000);
    final steps = _checklistTexts(body['checklist']);

    _assignCounts[orgId] = recent..addAll([for (final _ in assignees) now]);
    final at = now.toUtc().toIso8601String();
    final created = <(String, Map<String, Object?>, Map)>[];
    for (final (assigneeId, assignee) in assignees) {
      final assignment = <String, Object?>{
        'orgId': orgId,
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
        'seq': _bump(org),
      };
      final id = _token(12);
      _store.assignments[id] = assignment;
      created.add((id, assignment, assignee));
    }
    _audit(orgId, meId, me, 'task.created',
        target: created.length == 1 ? created.single.$1 : null,
        summary: '“$title” → ${[for (final (_, _, m) in created) m['name']].join(', ')}');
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

  Future<Map<String, Object?>> _editAssignment(String orgId, Map org, String meId,
      Map me, String assignmentId, Map<String, Object?> body) async {
    final a = _assignment(orgId, assignmentId);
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
    a['seq'] = _bump(org);
    _audit(orgId, meId, me, 'task.edited', target: assignmentId,
        summary: '“${a['title']}” (${changes.keys.join(', ')})');
    await _store.save();
    return _assignmentJson(assignmentId, a);
  }

  /// Whether someone may move a task from [from] to [to].
  static bool canSetStatus(String from, String to,
      {required bool isAssignee, required bool isAdmin}) {
    if (from == to) return isAssignee || isAdmin;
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
    if (isAdmin) {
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

  Future<Map<String, Object?>> _setStatus(String orgId, Map org, String meId,
      Map me, String assignmentId, Map<String, Object?> body) async {
    final a = _assignment(orgId, assignmentId);
    final status = Relay._string(body, 'status', 20);
    if (!_statuses.contains(status)) throw const _HttpError(400, 'Bad status');
    final previous = a['status'] as String;
    final isAssignee = a['assigneeId'] == meId;
    final isAdmin = _isAdmin(me);
    if (!canSetStatus(previous, status, isAssignee: isAssignee, isAdmin: isAdmin) ||
        // Only the people who already moved it there may repeat a change.
        (previous == status && !_mayRepeat(status, isAssignee, isAdmin))) {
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
    a['seq'] = _bump(org);
    if (previous != status) {
      _audit(orgId, meId, me, 'task.$status', target: assignmentId,
          summary: '“${a['title']}” (${a['assigneeName']})');
    }
    await _store.save();

    if (previous != status) await _announce(orgId, a, status, me);
    return _assignmentJson(assignmentId, a);
  }

  static bool _mayRepeat(String status, bool isAssignee, bool isAdmin) =>
      switch (status) {
        'approved' || 'returned' || 'cancelled' => isAdmin,
        _ => isAssignee,
      };

  /// Tells the people concerned on Telegram about a status change.
  Future<void> _announce(String orgId, Map a, String status, Map by) async {
    final title = a['title'] as String;
    final who = a['assigneeName'] as String;
    if (status == 'submitted' || status == 'declined') {
      for (final admin in _admins(orgId)) {
        final chat = admin['chatId'] as int?;
        if (chat == null || identical(admin, by)) continue;
        await _safeSend(
            chat,
            status == 'submitted'
                ? Messages.teamSubmitted(_lang(admin), who, title, a['report'] as String)
                : Messages.teamDeclined(_lang(admin), who, title, a['note'] as String?));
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

  Future<Map<String, Object?>> _tick(String orgId, Map org, String meId,
      String assignmentId, String itemId, Map<String, Object?> body) async {
    final a = _assignment(orgId, assignmentId);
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
    a['seq'] = _bump(org);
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

  Future<Map<String, Object?>> _addPhoto(HttpRequest request, String orgId,
      Map org, String meId, String assignmentId) async {
    Never fail(_HttpError e) => throw e;
    final PhotoStore store;
    final Map a;
    try {
      store = _photoStore();
      a = _assignment(orgId, assignmentId);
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
    a['seq'] = _bump(org);
    await _store.save();
    return {'photo': photo, 'assignment': _assignmentJson(assignmentId, a)};
  }

  Future<void> _deletePhoto(String orgId, Map org, String meId,
      String assignmentId, String photoId) async {
    final a = _assignment(orgId, assignmentId);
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
    a['seq'] = _bump(org);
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
    final org = _store.orgs[member['orgId']] as Map?;
    if (org != null) _bump(org);
    await _store.save();
    await _safeSend(
        chatId,
        Messages.teamLinked(_lang(member), member['name'] as String,
            (org?['name'] as String?) ?? ''));
    return true;
  }

  // ----------------------------------------------------------------- helpers

  (String, Map) _memberOf(String orgId, String accountId) {
    final e = _orgMembers(orgId)
        .where((e) => e.value['accountId'] == accountId)
        .firstOrNull;
    if (e == null) throw const _HttpError(404, 'Not a member of this org');
    return (e.key, e.value);
  }

  Map _assignment(String orgId, String id) {
    final a = _store.assignments[id] as Map?;
    if (a == null || a['orgId'] != orgId) {
      throw const _HttpError(404, 'No such assignment');
    }
    return a;
  }

  Iterable<MapEntry<String, Map>> _orgMembers(String orgId) => _store.members.entries
      .where((e) => (e.value as Map)['orgId'] == orgId)
      .map((e) => MapEntry(e.key, e.value as Map));

  Iterable<Map> _admins(String orgId) =>
      _orgMembers(orgId).map((e) => e.value).where(_isAdmin);

  static bool _isAdmin(Map member) =>
      member['role'] == 'owner' || member['role'] == 'admin';

  void _requireAdmin(bool isAdmin) {
    if (!isAdmin) throw const _HttpError(403, 'Admins only');
  }

  void _requireOwner(bool isOwner) {
    if (!isOwner) throw const _HttpError(403, 'Only the owner can do this');
  }

  /// Records who did what in the organization's audit log.
  void _audit(String orgId, String? actorId, Map? actor, String action,
      {String? target, String? summary}) {
    _store.audit.add(<String, Object?>{
      'n': ++_store.auditSeq,
      'orgId': orgId,
      'at': _clock().toUtc().toIso8601String(),
      'actorId': actorId,
      'actorName': actor?['name'],
      'action': action,
      'target': target,
      'summary': summary,
    });
  }

  Map<String, Object?> _auditPage(String orgId, Map<String, String> query) {
    final before = int.tryParse(query['before'] ?? '');
    final limit = (int.tryParse(query['limit'] ?? '') ?? 50).clamp(1, 200);
    final entries = <Map>[];
    var more = false;
    for (final e in _store.audit.reversed.cast<Map>()) {
      if (e['orgId'] != orgId || (before != null && (e['n'] as int) >= before)) continue;
      if (entries.length == limit) {
        more = true;
        break;
      }
      entries.add(e);
    }
    return {
      'entries': [
        for (final e in entries)
          {for (final k in const ['n', 'at', 'actorId', 'actorName', 'action', 'target', 'summary']) k: e[k]},
      ],
      'next': more ? entries.last['n'] : null,
    };
  }

  /// Deletes audit entries older than 400 days.
  void _pruneAudit() {
    final now = _clock();
    _store.audit.removeWhere((e) =>
        now.difference(DateTime.parse((e as Map)['at'] as String)) >
        const Duration(days: 400));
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
      final orgId = m['orgId'];
      // One membership per org: an account already in it keeps its own.
      final already = _store.members.values.cast<Map>().any(
          (o) => o['orgId'] == orgId && o['accountId'] == accountId);
      if (already) continue;
      m['accountId'] = accountId;
      final org = _store.orgs[orgId] as Map?;
      if (org != null) _bump(org);
    }
  }

  /// Advances the org's change counter and returns the new value.
  int _bump(Map org) => org['seq'] = (org['seq'] as int) + 1;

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
    while (_store.orgs.values.any((t) => (t as Map)['inviteCode'] == code)) {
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

  static Map<String, Object?> _orgJson(String id, Map org, {required bool isAdmin}) => {
        'id': id,
        'name': org['name'],
        for (final k in const ['industry', 'size', 'location', 'website']) k: org[k],
        'hasLogo': org['logo'] != null,
        'plan': org['plan'] ?? 'pilot',
        if (isAdmin) 'inviteCode': org['inviteCode'],
        'seq': org['seq'],
        'createdAt': org['createdAt'],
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
          'orgId', 'assigneeId', 'assigneeName', 'department', 'creatorName', //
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
