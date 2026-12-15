part of '../relay.dart';

/// Email accounts for Trackie Pro. A phone signs in by proving it can read
/// the mailbox: the server emails a 6-digit code, and the phone sends it
/// back. Its device token is then bound to the account, so every request
/// from that phone acts for that person. One account can be signed in on
/// several phones; org membership and history belong to the account, so
/// a new phone picks up where the old one left off.
///
/// API (device bearer token required):
///
/// * `POST /v1/auth/email {email, language}`: emails a code (204)
/// * `POST /v1/auth/verify {email, code}` → `{account}`; creates the
///   account on first sign-in
/// * `POST /v1/auth/logout`: this phone only (204)
/// * `GET /v1/me` → `{account, orgs: [{org, me}]}`
/// * `DELETE /v1/me`: deletes the account and leaves every organization.
///   Where it is the owner, the longest-serving admin takes over, or the
///   organization is closed if there is none.
///
/// The web console signs in the same way but holds a session cookie
/// instead of a device token (see `Relay`):
///
/// * `POST /v1/web/auth/email {email, language}` (204)
/// * `POST /v1/web/auth/verify {email, code}` → `{account}` + cookie
/// * `POST /v1/web/auth/logout` (204), ends the session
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
          'orgs': [
            for (final e in _store.members.entries)
              if ((e.value as Map)['accountId'] == accountId &&
                  _store.orgs[(e.value as Map)['orgId']] != null)
                {
                  'org': OrgsApi._orgJson(
                      (e.value as Map)['orgId'] as String,
                      _store.orgs[(e.value as Map)['orgId']] as Map,
                      isAdmin: OrgsApi._isAdmin(e.value as Map)),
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
    final accountId = _accountForCode(email, code);
    (_store.devices[deviceId] as Map)['accountId'] = accountId;
    await _store.save();
    return {'account': _accountJson(accountId)};
  }

  /// Checks an emailed code and returns the account for [email], creating
  /// it on first sign-in. Does not save.
  String _accountForCode(String email, String code) {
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
    // Organizations that added this email are joined on first sign-in.
    _claimInvitations(accountId, email);
    return accountId;
  }

  Future<void> _deleteAccount(String accountId) async {
    final memberships = [
      for (final e in _store.members.entries)
        if ((e.value as Map)['accountId'] == accountId) e,
    ];
    for (final e in memberships) {
      final member = e.value as Map;
      final orgId = member['orgId'] as String;
      final org = _store.orgs[orgId] as Map?;
      if (org == null) continue;
      if (member['role'] == 'owner') {
        // The longest-serving admin who has signed in takes over; with
        // nobody to take over, the organization is closed.
        final heir = _orgMembers(orgId)
            .where((m) => m.value['role'] == 'admin' && m.value['accountId'] != null)
            .fold<MapEntry<String, Map>?>(null, (best, m) =>
                best == null ||
                        (m.value['joinedAt'] as String)
                                .compareTo(best.value['joinedAt'] as String) <
                            0
                    ? m
                    : best);
        if (heir == null) {
          await _deleteOrg(orgId);
          continue;
        }
        heir.value['role'] = 'owner';
        member['role'] = 'admin';
        _audit(orgId, e.key, member, 'org.owner_changed', target: heir.key,
            summary: '${heir.value['name']} (the owner deleted their account)');
      }
      await _removeMember(orgId, org, e.key, e.key, member);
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
