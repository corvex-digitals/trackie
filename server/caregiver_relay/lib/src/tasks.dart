part of '../relay.dart';

/// The task pool: everything an organization needs done. Admins list the
/// work first ("Decorate the hall", needs 3 people, no date yet), then
/// assign people. Each person gets their own copy, an *assignment* (see
/// `orgs.dart`), with its own checklist ticks, report and approval, so
/// everyone's record stays their own.
///
/// A task's state comes from its assignments:
/// * `unassigned`: nobody is on it (or everyone declined or was removed);
/// * `assigned`: people are on it and not all of their work is approved;
/// * `done`: at least `needed` people are on it and all their work is
///   approved;
/// * `cancelled`: an admin called it off (unfinished copies are cancelled).
///
/// Giving work straight to people (`POST …/assignments`) creates a task
/// too, so the pool is the complete list of the organization's work.
///
/// API (admins only):
///
/// * `POST /v1/orgs/O/tasks {title, notes?, dueDate?, dueMinute?,
///   durationMin?, priority?, checklist?: [text], department?, needed?}`
///   → the task; or `{tasks: [...]}` → `{tasks}` to add many at once
/// * `GET /v1/orgs/O/tasks?since=N` → `{tasks, seq}`: tasks that changed,
///   or whose assignments changed, after N
/// * `PATCH /v1/orgs/O/tasks/T {title?, notes?, dueDate?, dueMinute?,
///   durationMin?, priority?, checklist?: [{id?, text}], department?,
///   needed?}` → the task; the copies people are still working on follow
/// * `POST /v1/orgs/O/tasks/T/assign {memberIds, dueDate?, dueMinute?}` →
///   `{task, assignments, skipped}`; the date is needed if the task has none
/// * `DELETE /v1/orgs/O/tasks/T` cancels the task and its unfinished copies
extension TasksApi on Relay {
  Future<Map<String, Object?>?> _routeTasks(HttpRequest request, String orgId,
      Map org, String meId, Map me, List<String> rest) async {
    final method = request.method;
    switch (rest) {
      case [] when method == 'POST':
        final body = await Relay._body(request, maxBytes: 512 * 1024);
        return _createTasks(orgId, org, meId, me, body);
      case [] when method == 'GET':
        await Relay._drain(request);
        final since = int.tryParse(request.uri.queryParameters['since'] ?? '') ?? 0;
        return _listTasks(orgId, org, since);
      case [final taskId] when method == 'PATCH':
        final body = await Relay._body(request, maxBytes: 64 * 1024);
        return _editTask(orgId, org, meId, me, taskId, body);
      case [final taskId] when method == 'DELETE':
        await Relay._drain(request);
        await _cancelTask(orgId, org, meId, me, taskId);
        return null;
      case [final taskId, 'assign'] when method == 'POST':
        final body = await Relay._body(request, maxBytes: 64 * 1024);
        return _assignTask(orgId, org, meId, me, taskId, body);
    }
    throw const _HttpError(404, 'Not found');
  }

  // ---------------------------------------------------------------- create

  Future<Map<String, Object?>> _createTasks(
      String orgId, Map org, String meId, Map me, Map<String, Object?> body) async {
    final batch = body['tasks'];
    if (batch == null) {
      final (id, task) = _newTask(orgId, org, _taskFields(body, pool: true), meId, me);
      _audit(orgId, meId, me, 'task.created', target: id, summary: '“${task['title']}”');
      await _store.save();
      return _taskJson(id, task, const []);
    }
    if (batch is! List || batch.isEmpty || batch.length > 500) {
      throw const _HttpError(400, 'tasks: 1 to 500 tasks');
    }
    // Validate them all before adding any.
    final all = [
      for (final (i, t) in batch.indexed)
        if (t is Map)
          _withRow(i, () => _taskFields(t.cast<String, Object?>(), pool: true))
        else
          throw _HttpError(400, 'Task ${i + 1}: expected an object'),
    ];
    final created = [for (final fields in all) _newTask(orgId, org, fields, meId, me)];
    _audit(orgId, meId, me, 'task.created', summary: '${created.length} tasks');
    await _store.save();
    return {
      'tasks': [for (final (id, task) in created) _taskJson(id, task, const [])],
    };
  }

  /// Runs [f], naming the row in an error so a bulk import can be fixed.
  static T _withRow<T>(int index, T Function() f) {
    try {
      return f();
    } on _HttpError catch (e) {
      throw _HttpError(e.status, 'Task ${index + 1}: ${e.message}', code: e.code);
    }
  }

  /// Validated fields of a task from a request body. Pool tasks may have no
  /// date yet; work given straight to people needs one.
  Map<String, Object?> _taskFields(Map<String, Object?> body, {required bool pool}) {
    final dueDate = pool && body['dueDate'] == null ? null : OrgsApi._dueDate(body['dueDate']);
    return {
      'title': Relay._string(body, 'title', 200),
      'notes': OrgsApi._optionalText(body['notes'], 1000),
      'dueDate': dueDate,
      'dueMinute': dueDate == null ? null : OrgsApi._dueMinute(body['dueMinute']),
      'durationMin': OrgsApi._duration(body['durationMin'] ?? 30),
      'priority': OrgsApi._priority(body['priority'] ?? 'normal'),
      'checklist': [
        for (final text in _checklistTexts(body['checklist']))
          <String, Object?>{'id': _token(6), 'text': text},
      ],
      'department': OrgsApi._department(body['department']),
      'needed': _needed(body['needed'] ?? 1),
    };
  }

  static int _needed(Object? value) {
    if (value is! int || value < 1 || value > 200) {
      throw const _HttpError(400, 'needed must be 1..200');
    }
    return value;
  }

  (String, Map<String, Object?>) _newTask(
      String orgId, Map org, Map<String, Object?> fields, String meId, Map me) {
    final now = _clock().toUtc().toIso8601String();
    final task = <String, Object?>{
      'orgId': orgId,
      ...fields,
      'creatorId': meId,
      'creatorName': me['name'],
      'cancelled': false,
      'everAssigned': false,
      'createdAt': now,
      'updatedAt': now,
      'seq': _bump(org),
    };
    final id = _token(12);
    _store.tasks[id] = task;
    return (id, task);
  }

  // ---------------------------------------------------------------- assign

  Future<Map<String, Object?>> _assignTask(String orgId, Map org, String meId,
      Map me, String taskId, Map<String, Object?> body) async {
    final task = _task(orgId, taskId);
    if (task['cancelled'] == true) {
      throw const _HttpError(409, 'This task was cancelled', code: 'task_cancelled');
    }
    final ids = body['memberIds'];
    if (ids is! List || ids.isEmpty || ids.any((i) => i is! String)) {
      throw const _HttpError(400, 'memberIds must be a list of member ids');
    }
    final assignees = _members(orgId, ids.cast<String>());
    final String? dueDate;
    final int? dueMinute;
    if (body['dueDate'] != null) {
      dueDate = OrgsApi._dueDate(body['dueDate']);
      dueMinute = OrgsApi._dueMinute(body['dueMinute']);
    } else {
      dueDate = task['dueDate'] as String?;
      dueMinute = task['dueMinute'] as int?;
    }
    if (dueDate == null) {
      throw const _HttpError(400, 'Pick a due date', code: 'due_date_required');
    }

    final onIt = {
      for (final a in _linked(taskId))
        if (_active(a)) a['assigneeId'],
    };
    final skipped = [
      for (final (id, _) in assignees)
        if (onIt.contains(id)) {'memberId': id, 'reason': 'already_assigned'},
    ];
    final fresh = [
      for (final (id, m) in assignees)
        if (!onIt.contains(id)) (id, m),
    ];
    final created = _giveTask(orgId, org, taskId, task, fresh, meId, me,
        dueDate: dueDate, dueMinute: dueMinute);
    if (created.isNotEmpty) {
      _audit(orgId, meId, me, 'task.assigned', target: taskId,
          summary: '“${task['title']}” → '
              '${[for (final (_, _, m) in created) m['name']].join(', ')}');
      await _store.save();
      await _tellAssigned(created, me);
    }
    return {
      'task': _taskJson(taskId, task, _linked(taskId)),
      'assignments': [for (final (id, a, _) in created) OrgsApi._assignmentJson(id, a)],
      'skipped': skipped,
    };
  }

  /// The members [ids] of [orgId], or a 400 if any is unknown.
  List<(String, Map)> _members(String orgId, Iterable<String> ids) => [
        for (final id in ids.toSet())
          if (_store.members[id] case final Map m when m['orgId'] == orgId)
            (id, m)
          else
            throw const _HttpError(400, 'Unknown assignee'),
      ];

  /// Gives [task] to each of [assignees] as their own assignment. Checks
  /// the daily limit; does not save.
  List<(String, Map<String, Object?>, Map)> _giveTask(String orgId, Map org,
      String taskId, Map task, List<(String, Map)> assignees, String meId, Map me,
      {required String dueDate, required int? dueMinute}) {
    if (assignees.isEmpty) return const [];
    final now = _clock();
    final recent = (_assignCounts[orgId] ?? [])
      ..removeWhere((t) => now.difference(t) > const Duration(days: 1));
    if (recent.length + assignees.length > _config.maxAssignmentsPerOrgPerDay) {
      throw const _HttpError(429, 'Too many assignments today');
    }
    _assignCounts[orgId] = recent..addAll([for (final _ in assignees) now]);

    final at = now.toUtc().toIso8601String();
    final created = <(String, Map<String, Object?>, Map)>[];
    for (final (assigneeId, assignee) in assignees) {
      final assignment = <String, Object?>{
        'orgId': orgId,
        'taskId': taskId,
        'assigneeId': assigneeId,
        'assigneeName': assignee['name'],
        'department': assignee['department'],
        'creatorId': meId,
        'creatorName': me['name'],
        'title': task['title'],
        'notes': task['notes'],
        'dueDate': dueDate,
        'dueMinute': dueMinute,
        'durationMin': task['durationMin'],
        'priority': task['priority'],
        // Same step ids as the task, so edits to the task reach every copy.
        'checklist': [
          for (final step in (task['checklist'] as List).cast<Map>())
            <String, Object?>{'id': step['id'], 'text': step['text'], 'done': false},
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
    task['everAssigned'] = true;
    task['updatedAt'] = at;
    task['seq'] = _bump(org);
    _pruneAssignments();
    return created;
  }

  Future<void> _tellAssigned(List<(String, Map<String, Object?>, Map)> created, Map me) async {
    for (final (_, assignment, assignee) in created) {
      final chat = assignee['chatId'] as int?;
      if (chat != null) {
        await _safeSend(
            chat,
            Messages.teamAssigned(OrgsApi._lang(assignee), me['name'] as String,
                assignment['title'] as String, OrgsApi._due(assignment)));
      }
    }
  }

  // ------------------------------------------------------------ edit, cancel

  Future<Map<String, Object?>> _editTask(String orgId, Map org, String meId, Map me,
      String taskId, Map<String, Object?> body) async {
    final task = _task(orgId, taskId);
    if (task['cancelled'] == true) {
      throw const _HttpError(409, 'This task was cancelled', code: 'task_cancelled');
    }
    // Validate everything before changing anything.
    final changes = <String, Object?>{
      if (body.containsKey('title')) 'title': Relay._string(body, 'title', 200),
      if (body.containsKey('notes')) 'notes': OrgsApi._optionalText(body['notes'], 1000),
      if (body.containsKey('dueDate'))
        'dueDate': body['dueDate'] == null ? null : OrgsApi._dueDate(body['dueDate']),
      if (body.containsKey('dueMinute')) 'dueMinute': OrgsApi._dueMinute(body['dueMinute']),
      if (body.containsKey('durationMin')) 'durationMin': OrgsApi._duration(body['durationMin']),
      if (body.containsKey('priority')) 'priority': OrgsApi._priority(body['priority']),
      if (body.containsKey('department')) 'department': OrgsApi._department(body['department']),
      if (body.containsKey('needed')) 'needed': _needed(body['needed']),
    };
    if (body.containsKey('checklist')) {
      final items = body['checklist'];
      if (items is! List || items.length > _config.maxChecklistItems) {
        throw _HttpError(400, 'checklist: at most ${_config.maxChecklistItems} steps');
      }
      final old = {for (final i in (task['checklist'] as List).cast<Map>()) i['id']};
      changes['checklist'] = [
        for (final item in items)
          if (item is Map && OrgsApi._optionalText(item['text'], 200) != null)
            <String, Object?>{
              'id': old.contains(item['id']) ? item['id'] : _token(6),
              'text': OrgsApi._optionalText(item['text'], 200),
            }
          else
            throw const _HttpError(400, 'Each step needs text'),
      ];
    }
    if (changes['dueDate'] == null && changes.containsKey('dueDate')) {
      changes['dueMinute'] = null;
    }
    final now = _clock().toUtc().toIso8601String();
    task.addAll(changes);
    task['updatedAt'] = now;
    task['seq'] = _bump(org);

    // The copies people are still working on follow; finished ones keep
    // what was asked of them. A date cleared on the task stays on the copies.
    var followed = 0;
    for (final a in _linked(taskId)) {
      if (OrgsApi.closedStatuses.contains(a['status'])) continue;
      for (final key in const ['title', 'notes', 'durationMin', 'priority']) {
        if (changes.containsKey(key)) a[key] = changes[key];
      }
      if (changes['dueDate'] != null) {
        a['dueDate'] = changes['dueDate'];
        if (changes.containsKey('dueMinute')) a['dueMinute'] = changes['dueMinute'];
      } else if (changes.containsKey('dueMinute') && !changes.containsKey('dueDate')) {
        a['dueMinute'] = changes['dueMinute'];
      }
      if (changes['checklist'] case final List steps) {
        final ticked = {
          for (final i in (a['checklist'] as List? ?? const []).cast<Map>())
            i['id']: i['done'] == true,
        };
        a['checklist'] = [
          for (final step in steps.cast<Map>())
            <String, Object?>{
              'id': step['id'],
              'text': step['text'],
              'done': ticked[step['id']] ?? false,
            },
        ];
      }
      a['updatedAt'] = now;
      a['seq'] = _bump(org);
      followed++;
    }
    _audit(orgId, meId, me, 'task.edited', target: taskId,
        summary: '“${task['title']}” (${changes.keys.join(', ')})'
            '${followed > 0 ? ', $followed people updated' : ''}');
    await _store.save();
    return _taskJson(taskId, task, _linked(taskId));
  }

  Future<void> _cancelTask(
      String orgId, Map org, String meId, Map me, String taskId) async {
    final task = _task(orgId, taskId);
    if (task['cancelled'] == true) return;
    final now = _clock().toUtc().toIso8601String();
    task['cancelled'] = true;
    task['updatedAt'] = now;
    task['seq'] = _bump(org);
    final told = <Map>[];
    for (final a in _linked(taskId)) {
      if (OrgsApi.closedStatuses.contains(a['status'])) continue;
      a['status'] = 'cancelled';
      a['updatedAt'] = now;
      a['seq'] = _bump(org);
      told.add(a);
    }
    _audit(orgId, meId, me, 'task.cancelled', target: taskId,
        summary: '“${task['title']}”');
    await _store.save();
    for (final a in told) {
      await _announce(orgId, a, 'cancelled', me);
    }
  }

  // ------------------------------------------------------------------- read

  Map<String, Object?> _listTasks(String orgId, Map org, int since) {
    final byTask = <Object?, List<Map>>{};
    for (final a in _store.assignments.values.cast<Map>()) {
      if (a['orgId'] == orgId && a['taskId'] != null) {
        (byTask[a['taskId']] ??= []).add(a);
      }
    }
    final ids = {for (final e in _store.assignments.entries) e.value: e.key};
    return {
      'tasks': [
        for (final e in _store.tasks.entries)
          if ((e.value as Map)['orgId'] == orgId &&
              _seqOf(e.value as Map, byTask[e.key] ?? const []) > since)
            _taskJson(e.key, e.value as Map, byTask[e.key] ?? const [], ids: ids),
      ],
      'seq': org['seq'],
    };
  }

  /// A task changes when it or any of its assignments does.
  static int _seqOf(Map task, List<Map> linked) => linked.fold(
      task['seq'] as int, (s, a) => (a['seq'] as int) > s ? a['seq'] as int : s);

  Map<String, Object?> _taskJson(String id, Map task, List<Map> linked,
      {Map<Object?, String>? ids}) {
    final idOf = ids ?? {for (final e in _store.assignments.entries) e.value: e.key};
    final active = linked.where(_active).toList();
    final needed = task['needed'] as int? ?? 1;
    final state = task['cancelled'] == true
        ? 'cancelled'
        : active.isEmpty
            ? 'unassigned'
            : active.length >= needed && active.every((a) => a['status'] == 'approved')
                ? 'done'
                : 'assigned';
    return {
      'id': id,
      for (final key in const [
        'title', 'notes', 'dueDate', 'dueMinute', 'durationMin', 'priority', //
        'department', 'creatorName', 'createdAt', 'updatedAt',
      ])
        key: task[key],
      'checklist': task['checklist'],
      'needed': needed,
      'state': state,
      'assignedCount': active.length,
      'approvedCount': active.where((a) => a['status'] == 'approved').length,
      'people': [
        for (final a in linked)
          {
            'assignmentId': idOf[a],
            'memberId': a['assigneeId'],
            'name': a['assigneeName'],
            'status': a['status'],
          },
      ],
      'seq': _seqOf(task, linked),
    };
  }

  // ---------------------------------------------------------------- helpers

  Map _task(String orgId, String id) {
    final task = _store.tasks[id] as Map?;
    if (task == null || task['orgId'] != orgId) {
      throw const _HttpError(404, 'No such task');
    }
    return task;
  }

  List<Map> _linked(String taskId) => [
        for (final a in _store.assignments.values.cast<Map>())
          if (a['taskId'] == taskId) a,
      ];

  /// Someone is (or was) actually doing it: not declined or cancelled.
  static bool _active(Map a) => a['status'] != 'declined' && a['status'] != 'cancelled';

  /// Deletes tasks that ended over 400 days ago and have no assignments
  /// left (those are deleted after 400 days too). Open tasks nobody has been
  /// given yet are kept.
  void _pruneTasks() {
    final now = _clock();
    final linked = {for (final a in _store.assignments.values.cast<Map>()) a['taskId']};
    _store.tasks.removeWhere((id, value) {
      final t = value as Map;
      if (linked.contains(id)) return false;
      if (t['cancelled'] != true && t['everAssigned'] != true) return false;
      return now.difference(DateTime.parse(t['updatedAt'] as String)) >
          const Duration(days: 400);
    });
  }
}
