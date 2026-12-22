import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'mail.dart';
import 'photos.dart';

export 'mail.dart';
export 'photos.dart';

part 'src/accounts.dart';
part 'src/orgs.dart';
part 'src/tasks.dart';

// ---------------------------------------------------------------- Telegram

/// One incoming Telegram message: the chat it came from and its text.
class TelegramMessage {
  const TelegramMessage(this.updateId, this.chatId, this.text);
  final int updateId;
  final int chatId;
  final String text;
}

/// The part of the Telegram Bot API the relay uses.
abstract interface class TelegramApi {
  /// Long-polls for messages after [offset].
  Future<List<TelegramMessage>> getUpdates(int offset);

  /// Sends plain text (no Markdown/HTML parsing, so user text is inert).
  Future<void> sendMessage(int chatId, String text);
}

class HttpTelegramApi implements TelegramApi {
  HttpTelegramApi(this._token, {HttpClient? client})
      : _client = client ?? HttpClient();

  final String _token;
  final HttpClient _client;

  Uri _uri(String method) => Uri.parse('https://api.telegram.org/bot$_token/$method');

  Future<Object?> _post(String method, Map<String, Object?> body,
      {Duration timeout = const Duration(seconds: 20)}) async {
    final request = await _client.postUrl(_uri(method)).timeout(timeout);
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode(body));
    final response = await request.close().timeout(timeout);
    final json = jsonDecode(await response.transform(utf8.decoder).join()) as Map;
    if (json['ok'] != true) {
      throw HttpException('Telegram $method failed: ${json['description']}');
    }
    return json['result'];
  }

  @override
  Future<List<TelegramMessage>> getUpdates(int offset) async {
    final result = await _post('getUpdates', {
      'offset': offset,
      'timeout': 50,
      'allowed_updates': ['message'],
    }, timeout: const Duration(seconds: 70)) as List;
    return [
      for (final u in result.cast<Map>())
        if (u['message'] case {'chat': {'id': final int chat}, 'text': final String text})
          TelegramMessage(u['update_id'] as int, chat, text)
        else
          TelegramMessage(u['update_id'] as int, 0, ''),
    ];
  }

  @override
  Future<void> sendMessage(int chatId, String text) =>
      _post('sendMessage', {'chat_id': chatId, 'text': text});
}

// ------------------------------------------------------------------ storage

/// Everything the relay remembers, kept in one JSON file. Small by design:
/// device ids with a hash of their secret, and for each caregiver their name,
/// pairing code and Telegram chat id. No task data is stored.
class RelayStore {
  RelayStore(this._file);

  final File? _file;
  /// Phones (`id → {secretHash, createdAt, accountId?}`) and web console
  /// sessions (the same plus `web: true, expiresAt`).
  Map<String, dynamic> devices = {};
  Map<String, dynamic> accounts = {}; // id → {email, createdAt}
  Map<String, dynamic> contacts = {}; // id → {deviceId, name, code, chatId, createdAt}
  Map<String, dynamic> sentAlerts = {}; // alertId → sentAt
  Map<String, dynamic> orgs = {}; // id → {name, profile…, logo?, plan, inviteCode, seq, createdAt}
  Map<String, dynamic> members = {}; // id → {orgId, deviceId, name, role, chatId, linkCode, …}
  Map<String, dynamic> tasks = {}; // id → {orgId, title, needed, cancelled, seq, …}: the pool
  Map<String, dynamic> assignments = {}; // id → {orgId, taskId, assigneeId, title, status, seq, …}
  List<dynamic> audit = []; // [{n, orgId, at, actorId, actorName, action, target, summary}]
  int auditSeq = 0;
  int telegramOffset = 0;

  static Future<RelayStore> open(File? file) async {
    final store = RelayStore(file);
    if (file != null && await file.exists()) {
      final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      store.devices = (json['devices'] as Map?)?.cast<String, dynamic>() ?? {};
      store.accounts = (json['accounts'] as Map?)?.cast<String, dynamic>() ?? {};
      store.contacts = (json['contacts'] as Map?)?.cast<String, dynamic>() ?? {};
      store.sentAlerts = (json['sentAlerts'] as Map?)?.cast<String, dynamic>() ?? {};
      store.orgs = (json['orgs'] as Map? ?? json['teams'] as Map?)
              ?.cast<String, dynamic>() ??
          {};
      store.audit = (json['audit'] as List?) ?? [];
      store.auditSeq = json['auditSeq'] as int? ?? 0;
      store.members = (json['members'] as Map?)?.cast<String, dynamic>() ?? {};
      store.tasks = (json['tasks'] as Map?)?.cast<String, dynamic>() ?? {};
      store.assignments = (json['assignments'] as Map?)?.cast<String, dynamic>() ?? {};
      store.telegramOffset = json['telegramOffset'] as int? ?? 0;
      store._migrate();
    }
    return store;
  }

  /// Converts data from before Trackie Pro. Runs on every load and does
  /// nothing once the data is converted:
  /// * teams became organizations (`teamId` → `orgId`);
  /// * a team's managers: the first to join became the owner, the others
  ///   admins;
  /// * a member's "done" was final; it is now an approved task;
  /// * every assignment belongs to a task in the pool.
  void _migrate() {
    for (final m in [...members.values, ...assignments.values].cast<Map>()) {
      if (m.containsKey('teamId')) m['orgId'] = m.remove('teamId');
    }
    final firstManager = <Object?, Map>{};
    for (final m in members.values.cast<Map>()) {
      if (m['role'] != 'manager') continue;
      m['role'] = 'admin';
      final first = firstManager[m['orgId']];
      if (first == null ||
          '${m['joinedAt']}'.compareTo('${first['joinedAt']}') < 0) {
        firstManager[m['orgId']] = m;
      }
    }
    for (final m in firstManager.values) {
      m['role'] = 'owner';
    }
    for (final a in assignments.values.cast<Map>()) {
      if (a['status'] == 'done') {
        a['status'] = 'approved';
        a['report'] ??= a['note'];
        a['note'] = null;
        a['submittedAt'] ??= a['completedAt'];
        a['approvedAt'] ??= a['completedAt'];
      }
    }
    for (final e in assignments.entries) {
      final a = e.value as Map;
      if (a['taskId'] != null) continue;
      final taskId = 'a-${e.key}';
      a['taskId'] = taskId;
      tasks[taskId] = <String, Object?>{
        'orgId': a['orgId'],
        for (final k in const ['title', 'notes', 'dueDate', 'dueMinute', 'durationMin',
            'priority', 'creatorId', 'creatorName', 'createdAt', 'updatedAt', 'seq'])
          k: a[k],
        'checklist': [
          for (final step in (a['checklist'] as List? ?? const []).cast<Map>())
            {'id': step['id'], 'text': step['text']},
        ],
        'department': null,
        'needed': 1,
        'cancelled': false,
        'everAssigned': true,
      };
    }
  }

  Future<void>? _pending;

  /// Writes atomically (temp file + rename); concurrent calls are chained.
  Future<void> save() {
    final file = _file;
    if (file == null) return Future.value();
    final previous = _pending ?? Future.value();
    final next = previous.then((_) async {
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(jsonEncode({
        'devices': devices,
        'accounts': accounts,
        'contacts': contacts,
        'sentAlerts': sentAlerts,
        'orgs': orgs,
        'audit': audit,
        'auditSeq': auditSeq,
        'members': members,
        'tasks': tasks,
        'assignments': assignments,
        'telegramOffset': telegramOffset,
      }), flush: true);
      await tmp.rename(file.path);
    });
    _pending = next;
    return next;
  }
}

// ------------------------------------------------------------------- relay

class RelayConfig {
  const RelayConfig({
    required this.botUsername,
    this.maxContactsPerDevice = 10,
    this.maxAlertsPerDevicePerDay = 100,
    this.maxRegistrationsPerIpPerHour = 10,
    this.pairingLifetime = const Duration(days: 7),
    this.maxMembersPerOrg = 200,
    this.maxAssignmentsPerOrgPerDay = 1000,
    this.maxChecklistItems = 20,
    this.maxPhotosPerAssignment = 4,
    this.maxPhotoBytes = 3 * 1024 * 1024,
    this.webSessionLifetime = const Duration(days: 7),
    this.secureCookies = true,
    this.trustProxy = false,
    this.maxJoinAttemptsPerIpPerHour = 20,
    this.loginCodeLifetime = const Duration(minutes: 10),
    this.maxLoginAttemptsPerCode = 5,
    this.maxLoginEmailsPerAddressPerHour = 5,
    this.maxLoginEmailsPerIpPerHour = 20,
    this.privacyPolicyHtml,
    this.consoleFiles = const {},
  });

  /// The bot's @username without the @, for `https://t.me/<bot>?start=…`.
  final String botUsername;
  final int maxContactsPerDevice;
  final int maxAlertsPerDevicePerDay;
  final int maxRegistrationsPerIpPerHour;
  final Duration pairingLifetime;
  final int maxMembersPerOrg;
  final int maxAssignmentsPerOrgPerDay;

  /// Steps a task's checklist may have.
  final int maxChecklistItems;

  /// Proof photos per task, and the largest photo accepted (the app
  /// shrinks photos well below this before sending them).
  final int maxPhotosPerAssignment;
  final int maxPhotoBytes;

  /// How long a web console sign-in lasts.
  final Duration webSessionLifetime;

  /// Marks the session cookie `Secure` (HTTPS only). Off only for tests.
  final bool secureCookies;

  /// Behind a reverse proxy (TRUST_PROXY=1): the client's address is the
  /// last one the proxy added to `X-Forwarded-For`, instead of the proxy's
  /// own. Without it, every client would share the proxy's rate limits. Turn
  /// it on only when clients cannot reach the server except through the
  /// proxy, or they could choose their own address.
  final bool trustProxy;

  /// Wrong invite codes allowed per address per hour (stops guessing).
  final int maxJoinAttemptsPerIpPerHour;

  /// Email sign-in codes: how long one works, wrong tries allowed, and
  /// how many emails an address or a network address can trigger.
  final Duration loginCodeLifetime;
  final int maxLoginAttemptsPerCode;
  final int maxLoginEmailsPerAddressPerHour;
  final int maxLoginEmailsPerIpPerHour;

  /// Served at `GET /privacy`, so the app and store listings can link to it.
  final String? privacyPolicyHtml;

  /// The admins' web console, served under `/console/` by file name
  /// (`index.html` at `/console`). Empty: no console.
  final Map<String, StaticFile> consoleFiles;
}

/// A whole HTML page to answer with instead of JSON.
class _Page implements Exception {
  const _Page(this.html);
  final String html;
}

/// A file of the web console.
class StaticFile {
  const StaticFile(this.contentType, this.bytes);
  final String contentType;
  final List<int> bytes;

  static const _types = {
    'html': 'text/html; charset=utf-8',
    'js': 'text/javascript; charset=utf-8',
    'css': 'text/css; charset=utf-8',
    'svg': 'image/svg+xml',
    'png': 'image/png',
  };

  /// The content type for a file name, or null for one not to serve.
  static String? typeFor(String name) => _types[name.split('.').last.toLowerCase()];
}

class _Static implements Exception {
  const _Static(this.file);
  final StaticFile file;
}

/// A file (a proof photo) to answer with instead of JSON.
class _Bytes implements Exception {
  const _Bytes(this.contentType, this.bytes);
  final String contentType;
  final Uint8List bytes;
}

class _HttpError implements Exception {
  const _HttpError(this.status, this.message, {this.code});
  final int status;
  final String message;

  /// Machine-readable reason the app acts on, e.g. `login_required`.
  final String? code;
}

/// HTTP API for the app plus the Telegram bot that caregivers talk to.
///
/// App API (JSON; all but the first need `Authorization: Bearer ID.SECRET`):
///
/// * `POST /v1/devices` → `{deviceId, secret}`
/// * `POST /v1/contacts {name}` → `{contactId, link}`
/// * `GET /v1/contacts/ID` → `{linked}`
/// * `DELETE /v1/contacts/ID`
/// * `POST /v1/alerts {alertId, userName, taskTitle, time, language}`
/// * `GET /healthz`
///
/// Email accounts: see `src/accounts.dart`; orgs: `src/orgs.dart`.
class Relay {
  Relay(this._store, this._telegram, this._config,
      {Mailer? mailer, PhotoStore? photos, DateTime Function()? clock})
      : _mailer = mailer,
        _photos = photos,
        _clock = clock ?? DateTime.now;

  final RelayStore _store;

  /// Null when email sign-in is not configured (orgs are then unavailable).
  final Mailer? _mailer;

  /// Null when photo storage is not configured (proof photos are then off).
  final PhotoStore? _photos;
  final _loginCodes = <String, _LoginCode>{};
  final _codeSendsByEmail = <String, List<DateTime>>{};
  final _codeSendsByIp = <String, List<DateTime>>{};
  final TelegramApi _telegram;
  final RelayConfig _config;
  final DateTime Function() _clock;
  final _random = Random.secure();
  final _registrations = <String, List<DateTime>>{};
  final _alertCounts = <String, List<DateTime>>{};
  final _joinAttempts = <String, List<DateTime>>{};
  final _assignCounts = <String, List<DateTime>>{};
  bool _polling = false;

  // -------------------------------------------------------------- HTTP API

  Future<void> handle(HttpRequest request) async {
    final response = request.response;
    try {
      final result = await _route(request);
      response.statusCode = result == null ? HttpStatus.noContent : HttpStatus.ok;
      if (result != null) {
        response.headers.contentType = ContentType.json;
        response.write(jsonEncode(result));
      }
    } on _Page catch (page) {
      response.statusCode = HttpStatus.ok;
      response.headers.contentType = ContentType.html;
      response.write(page.html);
    } on _Static catch (s) {
      response.statusCode = HttpStatus.ok;
      response.headers.contentType = ContentType.parse(s.file.contentType);
      // Everything the console loads comes from this server; nothing may
      // frame it, and it holds no secrets for a referrer to leak.
      response.headers.set('content-security-policy',
          "default-src 'self'; img-src 'self' blob: data:; style-src 'self' 'unsafe-inline'; "
          "object-src 'none'; "
          "base-uri 'none'; form-action 'self'; frame-ancestors 'none'");
      response.headers.set('x-frame-options', 'DENY');
      response.headers.set('referrer-policy', 'no-referrer');
      response.headers.set('x-content-type-options', 'nosniff');
      response.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
      response.add(s.file.bytes);
    } on _Bytes catch (file) {
      response.statusCode = HttpStatus.ok;
      response.headers.contentType = ContentType.parse(file.contentType);
      response.headers.set(HttpHeaders.cacheControlHeader, 'private, max-age=86400');
      response.headers.set('x-content-type-options', 'nosniff');
      response.add(file.bytes);
    } on _HttpError catch (e) {
      response.statusCode = e.status;
      response.headers.contentType = ContentType.json;
      response.write(jsonEncode({'error': e.message, 'code': ?e.code}));
    } catch (e, st) {
      stderr.writeln('Error handling ${request.method} ${request.uri.path}: $e\n$st');
      response.statusCode = HttpStatus.internalServerError;
    } finally {
      await response.close();
    }
  }

  Future<Map<String, Object?>?> _route(HttpRequest request) async {
    final path = request.uri.pathSegments;
    final method = request.method;
    if (path.length == 1 && path[0] == 'healthz') return {'ok': true};
    if (path.length == 1 && path[0] == 'privacy' && method == 'GET') {
      final html = _config.privacyPolicyHtml;
      if (html == null) throw const _HttpError(404, 'Not found');
      throw _Page(html);
    }
    if (path.isNotEmpty && path[0] == 'console' && method == 'GET') {
      await _drain(request);
      final name = path.length == 1 || path[1].isEmpty ? 'index.html' : path.sublist(1).join('/');
      final file = _config.consoleFiles[name];
      if (file == null) throw const _HttpError(404, 'Not found');
      throw _Static(file);
    }
    if (path.length < 2 || path[0] != 'v1') throw const _HttpError(404, 'Not found');

    if (method == 'POST' && path.length == 2 && path[1] == 'devices') {
      await _drain(request);
      return await _registerDevice(
          _clientIp(request));
    }

    if (path[1] == 'web' && path.length == 4 && path[2] == 'auth' && method == 'POST') {
      return _routeWebAuth(request, path[3]);
    }

    final deviceId = _authenticate(request);
    if (path[1] == 'auth') return _routeAuth(request, deviceId, path.sublist(2));
    if (path[1] == 'me' && path.length == 2) return _routeMe(request, deviceId);
    if (path[1] == 'orgs') {
      return _routeOrgs(request, _accountOf(deviceId), path.sublist(2));
    }
    if (path[1] == 'contacts') {
      if (method == 'POST' && path.length == 2) {
        final body = await _body(request);
        return await _createContact(deviceId, _string(body, 'name', 80));
      }
      if (path.length == 3) {
        final contact = _store.contacts[path[2]] as Map?;
        if (contact == null || contact['deviceId'] != deviceId) {
          throw const _HttpError(404, 'Unknown contact');
        }
        if (method == 'GET') return {'linked': contact['chatId'] != null};
        if (method == 'DELETE') {
          await _removeContact(path[2]);
          return null;
        }
      }
    }
    if (method == 'POST' && path.length == 2 && path[1] == 'alerts') {
      final body = await _body(request);
      return _sendAlert(
        deviceId,
        alertId: _string(body, 'alertId', 200),
        userName: _string(body, 'userName', 80, allowEmpty: true),
        taskTitle: _string(body, 'taskTitle', 200),
        time: _string(body, 'time', 40, allowEmpty: true),
        language: _string(body, 'language', 5, allowEmpty: true),
      );
    }
    throw const _HttpError(404, 'Not found');
  }

  Future<Map<String, Object?>> _registerDevice(String ip) async {
    final now = _clock();
    final recent = (_registrations[ip] ?? [])
      ..removeWhere((t) => now.difference(t) > const Duration(hours: 1));
    if (recent.length >= _config.maxRegistrationsPerIpPerHour) {
      throw const _HttpError(429, 'Too many registrations');
    }
    _registrations[ip] = recent..add(now);

    final id = _token(12);
    final secret = _token(32);
    _store.devices[id] = <String, Object?>{
      'secretHash': _hash(secret),
      'createdAt': now.toUtc().toIso8601String(),
    };
    await _store.save();
    return {'deviceId': id, 'secret': secret};
  }

  Future<Map<String, Object?>> _createContact(String deviceId, String name) async {
    _expirePairings();
    final count =
        _store.contacts.values.where((c) => (c as Map)['deviceId'] == deviceId).length;
    if (count >= _config.maxContactsPerDevice) {
      throw const _HttpError(429, 'Too many contacts');
    }
    final id = _token(12);
    final code = _token(18);
    _store.contacts[id] = <String, Object?>{
      'deviceId': deviceId,
      'name': name,
      'code': code,
      'chatId': null,
      'createdAt': _clock().toUtc().toIso8601String(),
    };
    await _store.save();
    return {
      'contactId': id,
      'link': 'https://t.me/${_config.botUsername}?start=$code',
    };
  }

  Future<void> _removeContact(String id) async {
    final contact = _store.contacts.remove(id) as Map?;
    await _store.save();
    final chatId = contact?['chatId'] as int?;
    if (chatId != null) {
      await _safeSend(chatId, Messages.removed);
    }
  }

  Future<Map<String, Object?>> _sendAlert(
    String deviceId, {
    required String alertId,
    required String userName,
    required String taskTitle,
    required String time,
    required String language,
  }) async {
    // Retries of an alert already delivered are acknowledged, not resent.
    if (_store.sentAlerts.containsKey(alertId)) return {'delivered': 0, 'duplicate': true};

    final now = _clock();
    final recent = (_alertCounts[deviceId] ?? [])
      ..removeWhere((t) => now.difference(t) > const Duration(days: 1));
    if (recent.length >= _config.maxAlertsPerDevicePerDay) {
      throw const _HttpError(429, 'Too many alerts today');
    }
    _alertCounts[deviceId] = recent..add(now);

    final chats = [
      for (final c in _store.contacts.values.cast<Map>())
        if (c['deviceId'] == deviceId && c['chatId'] != null) c['chatId'] as int,
    ];
    final text = Messages.missed(
        language: language, userName: userName, taskTitle: taskTitle, time: time);
    var delivered = 0;
    for (final chat in chats) {
      if (await _safeSend(chat, text)) delivered++;
    }
    if (chats.isNotEmpty && delivered == 0) {
      // Let the phone keep it queued and retry later.
      throw const _HttpError(502, 'Telegram unreachable');
    }
    _store.sentAlerts[alertId] = now.toUtc().toIso8601String();
    _pruneAlerts();
    await _store.save();
    return {'delivered': delivered};
  }

  static const sessionCookie = 'trackie_session';

  /// The header the console sends with every request. Browsers cannot add
  /// it to requests from other sites, so a cookie alone cannot act (CSRF).
  static const consoleHeader = 'x-trackie-console';

  /// The address rate limits count by.
  String _clientIp(HttpRequest request) {
    if (_config.trustProxy) {
      final forwarded = request.headers['x-forwarded-for'];
      if (forwarded != null && forwarded.isNotEmpty) {
        final last = forwarded.last.split(',').last.trim();
        if (last.isNotEmpty) return last;
      }
    }
    return request.connectionInfo?.remoteAddress.address ?? '?';
  }

  /// The device (phone, or web console session) a request comes from.
  String _authenticate(HttpRequest request) {
    final header = request.headers.value(HttpHeaders.authorizationHeader);
    if (header == null) {
      final session = _session(request);
      if (session != null) {
        if (!{'GET', 'HEAD'}.contains(request.method) &&
            request.headers.value(consoleHeader) != '1') {
          throw const _HttpError(403, 'Missing console header', code: 'csrf');
        }
        return session;
      }
    }
    final match =
        RegExp(r'^Bearer ([A-Za-z0-9_-]+)\.([A-Za-z0-9_-]+)$').firstMatch(header ?? '');
    if (match == null) throw const _HttpError(401, 'Missing credentials');
    final device = _store.devices[match[1]] as Map?;
    if (device == null ||
        device['web'] == true ||
        !_constantTimeEquals(device['secretHash'] as String, _hash(match[2]!))) {
      throw const _HttpError(401, 'Bad credentials');
    }
    return match[1]!;
  }

  /// The web session in the request's cookie, if it is valid.
  String? _session(HttpRequest request) {
    final value = request.cookies
        .where((c) => c.name == sessionCookie)
        .map((c) => c.value)
        .firstOrNull;
    final match = RegExp(r'^([A-Za-z0-9_-]+)\.([A-Za-z0-9_-]+)$').firstMatch(value ?? '');
    if (match == null) return null;
    final device = _store.devices[match[1]] as Map?;
    if (device == null ||
        device['web'] != true ||
        !_constantTimeEquals(device['secretHash'] as String, _hash(match[2]!))) {
      return null;
    }
    if (_clock().isAfter(DateTime.parse(device['expiresAt'] as String))) return null;
    return match[1]!;
  }

  Future<Map<String, Object?>?> _routeWebAuth(HttpRequest request, String step) async {
    final ip = _clientIp(request);
    switch (step) {
      case 'email':
        final body = await _body(request);
        await _sendLoginCode(AccountsApi.normalizeEmail(_string(body, 'email', 254)),
            body['language'] == 'am' ? 'am' : 'en', ip);
        return null;
      case 'verify':
        final body = await _body(request);
        final accountId = _accountForCode(
            AccountsApi.normalizeEmail(_string(body, 'email', 254)),
            _string(body, 'code', 12));
        final id = _token(12);
        final secret = _token(32);
        final now = _clock();
        _store.devices[id] = <String, Object?>{
          'secretHash': _hash(secret),
          'web': true,
          'accountId': accountId,
          'createdAt': now.toUtc().toIso8601String(),
          'expiresAt': now.add(_config.webSessionLifetime).toUtc().toIso8601String(),
        };
        await _store.save();
        request.response.cookies.add(_cookie('$id.$secret', _config.webSessionLifetime));
        return {'account': _accountJson(accountId)};
      case 'logout':
        await _drain(request);
        final session = _session(request);
        if (session != null) {
          _store.devices.remove(session);
          await _store.save();
        }
        request.response.cookies.add(_cookie('', Duration.zero));
        return null;
    }
    throw const _HttpError(404, 'Not found');
  }

  Cookie _cookie(String value, Duration maxAge) => Cookie(sessionCookie, value)
    ..httpOnly = true
    ..secure = _config.secureCookies
    ..sameSite = SameSite.strict
    ..path = '/'
    ..maxAge = maxAge.inSeconds;

  void _pruneSessions() {
    final now = _clock();
    _store.devices.removeWhere((_, d) =>
        (d as Map)['web'] == true &&
        now.isAfter(DateTime.parse(d['expiresAt'] as String)));
  }

  // ---------------------------------------------------------- Telegram bot

  /// Handles one message sent to the bot.
  Future<void> onTelegramMessage(TelegramMessage m) async {
    if (m.chatId == 0) return;
    final text = m.text.trim();
    final start = RegExp(r'^/start(?:@\w+)?(?:\s+([A-Za-z0-9_-]{1,64}))?$').firstMatch(text);
    if (start != null) {
      final code = start[1];
      if (code == null) {
        await _safeSend(m.chatId, Messages.help);
        return;
      }
      _expirePairings();
      if (await _linkMemberTelegram(code, m.chatId)) return;
      final entry = _store.contacts.entries
          .where((e) => (e.value as Map)['code'] == code)
          .firstOrNull;
      if (entry == null) {
        await _safeSend(m.chatId, Messages.badCode);
        return;
      }
      final contact = entry.value as Map;
      contact['chatId'] = m.chatId;
      contact['code'] = null; // single use
      await _store.save();
      await _safeSend(m.chatId, Messages.connected(contact['name'] as String));
      return;
    }
    if (RegExp(r'^/stop(?:@\w+)?$').hasMatch(text)) {
      _store.contacts.removeWhere((_, c) => (c as Map)['chatId'] == m.chatId);
      for (final member in _store.members.values.cast<Map>()) {
        if (member['chatId'] == m.chatId) member['chatId'] = null;
      }
      await _store.save();
      await _safeSend(m.chatId, Messages.stopped);
      return;
    }
    await _safeSend(m.chatId, Messages.help);
  }

  /// Long-polls Telegram until [stop] completes.
  Future<void> pollTelegram({Future<void>? stop}) async {
    _polling = true;
    var stopped = false;
    stop?.then((_) => stopped = true);
    while (_polling && !stopped) {
      try {
        final updates = await _telegram.getUpdates(_store.telegramOffset);
        for (final u in updates) {
          _store.telegramOffset = max(_store.telegramOffset, u.updateId + 1);
          await onTelegramMessage(u);
        }
        if (updates.isNotEmpty) await _store.save();
      } catch (e) {
        stderr.writeln('Telegram polling error: $e');
        await Future<void>.delayed(const Duration(seconds: 5));
      }
    }
  }

  void stopPolling() => _polling = false;

  /// Deletes what has outlived its retention period (expired invite links,
  /// alert delivery records, old finished assignments, stale rate-limit
  /// counters and login codes). Run daily, so the periods hold even for
  /// orgs with no activity.
  Future<void> housekeeping() async {
    _expirePairings();
    _pruneAlerts();
    _pruneAssignments();
    _pruneTasks();
    _pruneAudit();
    _pruneSessions();
    _pruneRateLimits();
    await _store.save();
  }

  /// Drops expired in-memory rate-limit windows and login codes so they do
  /// not grow without bound over the server's lifetime.
  void _pruneRateLimits() {
    final now = _clock();
    void prune(Map<String, List<DateTime>> map, Duration window) {
      map.removeWhere((_, times) {
        times.removeWhere((t) => now.difference(t) > window);
        return times.isEmpty;
      });
    }

    prune(_registrations, const Duration(hours: 1));
    prune(_joinAttempts, const Duration(hours: 1));
    prune(_codeSendsByEmail, const Duration(hours: 1));
    prune(_codeSendsByIp, const Duration(hours: 1));
    prune(_alertCounts, const Duration(days: 1));
    prune(_assignCounts, const Duration(days: 1));
    _loginCodes.removeWhere((_, code) => now.isAfter(code.expiresAt));
  }

  // ---------------------------------------------------------------- helpers

  Future<bool> _safeSend(int chatId, String text) async {
    try {
      await _telegram.sendMessage(chatId, text);
      return true;
    } catch (e) {
      stderr.writeln('sendMessage to $chatId failed: $e');
      return false;
    }
  }

  void _expirePairings() {
    final now = _clock();
    _store.contacts.removeWhere((_, c) {
      final contact = c as Map;
      if (contact['chatId'] != null) return false;
      final created = DateTime.parse(contact['createdAt'] as String);
      return now.difference(created) > _config.pairingLifetime;
    });
  }

  void _pruneAlerts() {
    final now = _clock();
    _store.sentAlerts.removeWhere(
        (_, at) => now.difference(DateTime.parse(at as String)) > const Duration(days: 7));
  }

  String _token(int bytes) => base64Url
      .encode(List<int>.generate(bytes, (_) => _random.nextInt(256)))
      .replaceAll('=', '');

  static String _hash(String secret) => sha256.convert(utf8.encode(secret)).toString();

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  static Future<void> _drain(HttpRequest request) => request.drain<void>();

  static Future<Map<String, Object?>> _body(HttpRequest request,
      {int maxBytes = 8192}) async {
    final bytes = await _rawBody(request, maxBytes);
    try {
      return (jsonDecode(utf8.decode(bytes)) as Map).cast<String, Object?>();
    } catch (_) {
      throw const _HttpError(400, 'Expected a JSON object');
    }
  }

  static Future<Uint8List> _rawBody(HttpRequest request, int maxBytes) async {
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in request) {
      bytes.add(chunk);
      if (bytes.length > maxBytes) throw const _HttpError(413, 'Body too large');
    }
    return bytes.takeBytes();
  }

  static String _string(Map<String, Object?> body, String key, int maxLength,
      {bool allowEmpty = false}) {
    final value = body[key];
    if (value is! String || (!allowEmpty && value.trim().isEmpty)) {
      throw _HttpError(400, 'Missing $key');
    }
    final trimmed = value.trim();
    return trimmed.length > maxLength ? trimmed.substring(0, maxLength) : trimmed;
  }
}

/// Bot texts, in Amharic and English (the bot does not know a caregiver's
/// language before they reply, so first contact uses both).
abstract final class Messages {
  static const help =
      'ይህ የTrackie ቦት ነው። የሚንከባከቧቸው ሰው የላከልዎትን ሊንክ ይክፈቱ።\n\n'
      'This is the Trackie bot. Open the link the person you care for sent you.';

  static const badCode =
      'ይህ ሊንክ ጊዜው አልፏል ወይም ጥቅም ላይ ውሏል። አዲስ ሊንክ ይጠይቁ።\n\n'
      'This link has expired or was already used. Ask for a new one.';

  static String connected(String name) =>
      'ሰላም $name! ✅ ተገናኝተዋል። የጋበዘዎት ሰው አስፈላጊ ብሎ የያዘውን ተግባር ካመለጠው እዚህ መልእክት ይደርስዎታል። ለማቆም /stop ይላኩ።\n\n'
      'Hi $name! ✅ You are connected. You will get a message here if the '
      'person who invited you misses a task they marked important. Send /stop to stop.';

  static const stopped =
      'ከእንግዲህ የTrackie መልእክቶች አይደርስዎትም።\n\nYou will no longer get Trackie alerts.';

  static const removed =
      'ከተንከባካቢዎች ዝርዝር ተወግደዋል። ከእንግዲህ መልእክቶች አይደርስዎትም።\n\n'
      'You were removed as a caregiver and will no longer get alerts.';

  static String missed({
    required String language,
    required String userName,
    required String taskTitle,
    required String time,
  }) {
    final when = time.isEmpty ? '' : ' ($time)';
    if (language == 'am') {
      final who = userName.isEmpty ? 'የሚንከባከቧቸው ሰው' : userName;
      return '⚠️ $who “$taskTitle”$when አላከናወኑም።';
    }
    final who = userName.isEmpty ? 'The person you care for' : userName;
    return '⚠️ $who missed “$taskTitle”$when.';
  }

  // ---------------------------------------------------------------- sign-in

  static String loginSubject(String lang, String code) =>
      lang == 'am' ? 'የTrackie መግቢያ ኮድ፦ $code' : 'Your Trackie sign-in code: $code';

  static String loginBody(String lang, String code, int minutes) => lang == 'am'
      ? 'ወደ Trackie ለመግባት ይህን ኮድ ያስገቡ፦\n\n    $code\n\n'
          'ኮዱ ለ$minutes ደቂቃ ያገለግላል። ይህን ያልጠየቁ ከሆነ ይህን መልእክት ችላ ይበሉ።'
      : 'Enter this code to sign in to Trackie:\n\n    $code\n\n'
          'It works for $minutes minutes. If you did not ask for it, ignore this email.';

  // ------------------------------------------------------------------ orgs

  static String teamAssigned(String lang, String from, String title, String due) =>
      lang == 'am'
          ? '📋 ከ$from አዲስ ተግባር፦ “$title”\nየሚጠበቅበት፦ $due'
          : '📋 New task from $from: “$title”\nDue: $due';

  static String teamSubmitted(String lang, String who, String title, String report) =>
      lang == 'am'
          ? '📨 $who “$title”ን አጠናቀው ለማረጋገጫ ልከዋል።\n💬 $report'
          : '📨 $who submitted “$title” for your approval.\n💬 $report';

  static String teamApproved(String lang, String by, String title, String? note) {
    final extra = note == null ? '' : '\n💬 $note';
    return lang == 'am'
        ? '✅ “$title” በ$by ተረጋግጧል።$extra'
        : '✅ $by approved “$title”.$extra';
  }

  static String teamReturned(String lang, String by, String title, String reason) =>
      lang == 'am'
          ? '↩️ $by “$title”ን እንዲስተካከል መልሰዋል።\n💬 $reason'
          : '↩️ $by sent “$title” back.\n💬 $reason';

  static String teamDeclined(String lang, String who, String title, String? note) {
    final extra = note == null ? '' : '\n💬 $note';
    return lang == 'am'
        ? '↩️ $who “$title”ን አልተቀበሉም።$extra'
        : '↩️ $who declined “$title”.$extra';
  }

  static String teamCancelled(String lang, String title) => lang == 'am'
      ? '🚫 “$title” ተሰርዟል።'
      : '🚫 “$title” was cancelled.';

  static String teamJoined(String lang, String who, String org) => lang == 'am'
      ? '👋 $who $org ን ተቀላቅለዋል።'
      : '👋 $who joined $org.';

  static String teamDeleted(String lang, String org) => lang == 'am'
      ? '$org ከTrackie Pro ተዘግቷል።'
      : '$org was closed on Trackie Pro.';

  static String teamLinked(String lang, String name, String org) => lang == 'am'
      ? 'ሰላም $name! ✅ የ$org ዝማኔዎች እዚህ ይደርስዎታል። ለማቆም /stop ይላኩ።'
      : 'Hi $name! ✅ You will get $org updates here. Send /stop to stop.';
}
