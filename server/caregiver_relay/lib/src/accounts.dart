part of '../relay.dart';

/// Email accounts for team mode. A phone signs in by proving it can read
/// the mailbox: the server emails a 6-digit code, and the phone sends it
/// back. Its device token is then bound to the account, so every request
/// from that phone acts for that person. One account can be signed in on
/// several phones; team membership and history belong to the account, so
/// a new phone picks up where the old one left off.
///
/// API (device bearer token required):
///
/// * `POST /v1/auth/email {email, language}`: emails a code (204)
/// * `POST /v1/auth/verify {email, code}` → `{account}`; creates the
///   account on first sign-in
/// * `POST /v1/auth/logout`: this phone only (204)
/// * `GET /v1/me` → `{account, teams: [{team, me}]}`
/// * `DELETE /v1/me`: deletes the account; teams where it is the only
///   admin are closed, and it leaves the others
extension AccountsApi on Relay {
  static final _emailPattern =
      RegExp(r'^[^\s@<>(),;:"\[\]\\]+@[^\s@<>(),;:"\[\]\\]+\.[^\s@<>(),;:"\[\]\\]+$');

  Future<Map<String, Object?>?> _routeAuth(
      HttpRequest request, String deviceId, List<String> rest) async {
    final method = request.method;
    final ip = request.connectionInfo?.remoteAddress.address ?? '?';
    switch (rest) {
      case ['email'] when method == 'POST':
        final body = await Relay._body(request);
        await _sendLoginCode(
            normalizeEmail(Relay._string(body, 'email', 254)),
            body['language'] == 'am' ? 'am' : 'en',
            ip);
        return null;
      case ['verify'] when method == 'POST':
        final body = await Relay._body(request);
        return _verifyLoginCode(deviceId,
            normalizeEmail(Relay._string(body, 'email', 254)),
            Relay._string(body, 'code', 12));
      case ['logout'] when method == 'POST':
        await Relay._drain(request);
        (_store.devices[deviceId] as Map).remove('accountId');
        await _store.save();
        return null;
    }
    throw const _HttpError(404, 'Not found');
  }

  Future<Map<String, Object?>?> _routeMe(HttpRequest request, String deviceId) async {
    final accountId = _accountOf(deviceId);
    await Relay._drain(request);
    switch (request.method) {
      case 'GET':
        return {
          'account': _accountJson(accountId),
          'teams': [
            for (final e in _store.members.entries)
              if ((e.value as Map)['accountId'] == accountId &&
                  _store.teams[(e.value as Map)['teamId']] != null)
                {
                  'team': TeamsApi._teamJson(
                      (e.value as Map)['teamId'] as String,
                      _store.teams[(e.value as Map)['teamId']] as Map,
                      isManager: (e.value as Map)['role'] == 'manager'),
                  'me': _memberJson(e.key, e.value as Map),
                },
          ],
        };
      case 'DELETE':
        await _deleteAccount(accountId);
        return null;
    }
    throw const _HttpError(404, 'Not found');
  }

  /// The account this phone is signed in to.
  String _accountOf(String deviceId) {
    final accountId = (_store.devices[deviceId] as Map)['accountId'] as String?;
    if (accountId == null || _store.accounts[accountId] == null) {
      throw const _HttpError(401, 'Sign in with your email first',
          code: 'login_required');
    }
    return accountId;
  }

  Future<void> _sendLoginCode(String email, String language, String ip) async {
    final mailer = _mailer;
    if (mailer == null) {
      throw const _HttpError(503, 'Email sign-in is not set up on this server');
    }
    if (!_emailPattern.hasMatch(email)) {
      throw const _HttpError(400, 'Bad email', code: 'bad_email');
    }
    final now = _clock();
    bool limited(Map<String, List<DateTime>> log, String key, int max) {
      final recent = (log[key] ?? [])
        ..removeWhere((t) => now.difference(t) > const Duration(hours: 1));
      log[key] = recent;
      return recent.length >= max;
    }

    if (limited(_codeSendsByEmail, email, _config.maxLoginEmailsPerAddressPerHour) ||
        limited(_codeSendsByIp, ip, _config.maxLoginEmailsPerIpPerHour)) {
      throw const _HttpError(429, 'Too many codes; try again later',
          code: 'rate_limited');
    }

    final code = List.generate(6, (_) => _random.nextInt(10)).join();
    _loginCodes[email] = _LoginCode(Relay._hash('$email:$code'),
        now.add(_config.loginCodeLifetime));
    try {
      await mailer.send(
        to: email,
        subject: Messages.loginSubject(language, code),
        text: Messages.loginBody(language, code, _config.loginCodeLifetime.inMinutes),
      );
    } catch (e) {
      _loginCodes.remove(email);
      stderr.writeln('Sending the sign-in email failed: $e');
      throw const _HttpError(502, 'Could not send the email');
    }
    _codeSendsByEmail[email]!.add(now);
    _codeSendsByIp[ip]!.add(now);
  }

  Future<Map<String, Object?>> _verifyLoginCode(
      String deviceId, String email, String code) async {
    final pending = _loginCodes[email];
    final now = _clock();
    if (pending == null || now.isAfter(pending.expiresAt)) {
      _loginCodes.remove(email);
      throw const _HttpError(400, 'The code has expired; ask for a new one',
          code: 'code_expired');
    }
    final digits = code.replaceAll(RegExp(r'\D'), '');
    if (!Relay._constantTimeEquals(pending.hash, Relay._hash('$email:$digits'))) {
      // A few tries per code, so six digits cannot be guessed.
      if (++pending.attempts >= _config.maxLoginAttemptsPerCode) {
        _loginCodes.remove(email);
        throw const _HttpError(400, 'Too many wrong codes; ask for a new one',
            code: 'code_expired');
      }
      throw const _HttpError(400, 'Wrong code', code: 'wrong_code');
    }
    _loginCodes.remove(email);

    var accountId = _store.accounts.entries
        .where((e) => (e.value as Map)['email'] == email)
        .firstOrNull
        ?.key;
    if (accountId == null) {
      accountId = _token(12);
      _store.accounts[accountId] = <String, Object?>{
        'email': email,
        'createdAt': now.toUtc().toIso8601String(),
      };
    }
    (_store.devices[deviceId] as Map)['accountId'] = accountId;
    // Teams an admin added this email to are joined on first sign-in.
    _claimInvitations(accountId, email);
    await _store.save();
    return {'account': _accountJson(accountId)};
  }

  Future<void> _deleteAccount(String accountId) async {
    final memberships = [
      for (final e in _store.members.entries)
        if ((e.value as Map)['accountId'] == accountId) e,
    ];
    for (final e in memberships) {
      final member = e.value as Map;
      final teamId = member['teamId'] as String;
      final team = _store.teams[teamId] as Map?;
      if (team == null) continue;
      if (member['role'] == 'manager' && _managers(teamId).length == 1) {
        await _deleteTeam(teamId);
      } else {
        await _removeMember(teamId, team, e.key);
      }
    }
    _store.accounts.remove(accountId);
    for (final device in _store.devices.values.cast<Map>()) {
      if (device['accountId'] == accountId) device.remove('accountId');
    }
    await _store.save();
  }

  Map<String, Object?> _accountJson(String id) => {
        'id': id,
        'email': (_store.accounts[id] as Map)['email'],
      };

  /// Addresses are compared without case or surrounding spaces.
  static String normalizeEmail(String email) => email.trim().toLowerCase();
}

class _LoginCode {
  _LoginCode(this.hash, this.expiresAt);
  final String hash;
  final DateTime expiresAt;
  int attempts = 0;
}
