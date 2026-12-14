import 'dart:convert';
import 'dart:io';

import 'package:caregiver_relay/relay.dart';
import 'package:test/test.dart';

/// Captures sign-in emails so tests can read the code.
class FakeMailer implements Mailer {
  final sent = <(String, String)>[]; // (to, text)

  String lastCode(String to) => RegExp(r'\b(\d{6})\b')
      .firstMatch(sent.lastWhere((m) => m.$1 == to).$2)![1]!;

  @override
  Future<void> send(
      {required String to, required String subject, required String text}) async {
    sent.add((to, text));
  }
}

class FakeTelegram implements TelegramApi {
  final sent = <(int, String)>[];

  @override
  Future<List<TelegramMessage>> getUpdates(int offset) async => const [];

  @override
  Future<void> sendMessage(int chatId, String text) async => sent.add((chatId, text));
}

void main() {
  late HttpServer server;
  late Relay relay;
  late FakeTelegram telegram;
  late FakeMailer mailer;
  var people = 0;
  late HttpClient client;
  late Uri base;

  setUp(() async {
    telegram = FakeTelegram();
    mailer = FakeMailer();
    people = 0;
    relay = Relay(await RelayStore.open(null), telegram,
        const RelayConfig(
            botUsername: 'TrackieBot',
            maxRegistrationsPerIpPerHour: 100,
            maxJoinAttemptsPerIpPerHour: 3,
            maxLoginEmailsPerIpPerHour: 100),
        mailer: mailer);
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen(relay.handle);
    client = HttpClient();
    base = Uri.parse('http://127.0.0.1:${server.port}/');
  });

  tearDown(() async {
    client.close(force: true);
    await server.close(force: true);
  });

  Future<(int, Map<String, dynamic>)> call(String method, String path,
      {Map<String, Object?>? body, String? auth}) async {
    final request = await client.openUrl(method, base.resolve(path));
    request.headers.contentType = ContentType.json;
    if (auth != null) request.headers.set('authorization', 'Bearer $auth');
    if (body != null) request.write(jsonEncode(body));
    final response = await request.close();
    final text = await response.transform(utf8.decoder).join();
    return (
      response.statusCode,
      text.isEmpty ? <String, dynamic>{} : jsonDecode(text) as Map<String, dynamic>,
    );
  }

  Future<String> newDevice() async {
    final (_, json) = await call('POST', 'v1/devices', body: {});
    return '${json['deviceId']}.${json['secret']}';
  }

  /// Signs [auth] in as [email] with the emailed code.
  Future<Map<String, dynamic>> signIn(String auth, String email) async {
    final (s1, _) = await call('POST', 'v1/auth/email',
        body: {'email': email, 'language': 'en'}, auth: auth);
    expect(s1, 204);
    final (s2, json) = await call('POST', 'v1/auth/verify',
        body: {'email': email, 'code': mailer.lastCode(email.trim().toLowerCase())},
        auth: auth);
    expect(s2, 200, reason: '$json');
    return json;
  }

  /// A new phone signed in to a new account.
  Future<String> device() async {
    final auth = await newDevice();
    await signIn(auth, 'person${++people}@example.com');
    return auth;
  }

  /// Manager creates "Sales"; Abebe joins. Returns (teamId, manager auth,
  /// member auth, member id).
  Future<(String, String, String, String)> team() async {
    final boss = await device();
    final (s1, created) = await call('POST', 'v1/teams',
        body: {'name': 'Sales', 'displayName': 'Almaz', 'language': 'en'}, auth: boss);
    expect(s1, 200);
    expect(created['me']['role'], 'manager');
    final code = created['team']['inviteCode'] as String;
    final teamId = created['team']['id'] as String;

    final worker = await device();
    final formatted = '${code.substring(0, 4).toLowerCase()}-${code.substring(4)}';
    final (s2, joined) = await call('POST', 'v1/teams/join',
        body: {'code': formatted, 'displayName': 'Abebe', 'language': 'am'}, auth: worker);
    expect(s2, 200);
    expect(joined['team']['id'], teamId);
    expect(joined['team'].containsKey('inviteCode'), isFalse);
    expect(joined['me']['role'], 'member');
    return (teamId, boss, worker, joined['me']['id'] as String);
  }

  Future<Map<String, dynamic>> assign(String teamId, String boss, String memberId,
      {String title = 'Prepare the report'}) async {
    final (status, a) = await call('POST', 'v1/teams/$teamId/assignments',
        body: {
          'assigneeId': memberId,
          'title': title,
          'notes': 'Q4 numbers',
          'dueDate': '2026-12-12',
          'dueMinute': 14 * 60,
          'durationMin': 60,
          'priority': 'high',
        },
        auth: boss);
    expect(status, 200, reason: '$a');
    return a;
  }

  Future<void> linkTelegram(String teamId, String auth, int chat) async {
    final (_, r) = await call('POST', 'v1/teams/$teamId/telegram', body: {}, auth: auth);
    final code = Uri.parse(r['link'] as String).queryParameters['start']!;
    await relay.onTelegramMessage(TelegramMessage(1, chat, '/start $code'));
  }

  test('assign → member syncs it → completes → manager is told', () async {
    final (teamId, boss, worker, memberId) = await team();
    await linkTelegram(teamId, boss, 100);
    await linkTelegram(teamId, worker, 200);

    final a = await assign(teamId, boss, memberId);
    expect(a['status'], 'assigned');
    expect(a['creatorName'], 'Almaz');
    expect(telegram.sent.last.$1, 200);
    expect(telegram.sent.last.$2, contains('Prepare the report'));
    expect(telegram.sent.last.$2, contains('2026-12-12 14:00'));

    final (_, mine) = await call('GET', 'v1/teams/$teamId/assignments?since=0', auth: worker);
    expect((mine['assignments'] as List).single['id'], a['id']);
    final seq = mine['seq'] as int;

    final (s, done) = await call('POST', 'v1/teams/$teamId/assignments/${a['id']}/status',
        body: {'status': 'done', 'note': 'Sent by email'}, auth: worker);
    expect(s, 200);
    expect(done['status'], 'done');
    expect(done['completedAt'], isNotNull);
    expect(telegram.sent.last,
        (100, '✅ Abebe completed “Prepare the report”.\n💬 Sent by email'));

    final (_, changes) =
        await call('GET', 'v1/teams/$teamId/assignments?since=$seq', auth: boss);
    expect((changes['assignments'] as List).single['status'], 'done');

    // Retrying the same change is harmless and does not notify again.
    final before = telegram.sent.length;
    await call('POST', 'v1/teams/$teamId/assignments/${a['id']}/status',
        body: {'status': 'done', 'note': 'Sent by email'}, auth: worker);
    expect(telegram.sent.length, before);
  });

  test('roles: members cannot assign, cancel or see others\' tasks', () async {
    final (teamId, boss, worker, memberId) = await team();
    final other = await device();
    final (_, joined) = await call('POST', 'v1/teams/join',
        body: {'code': await _code(call, teamId, boss), 'displayName': 'Sara'}, auth: other);
    final a = await assign(teamId, boss, memberId);

    expect((await call('POST', 'v1/teams/$teamId/assignments',
            body: {'assigneeId': memberId, 'title': 'x', 'dueDate': '2026-12-12'},
            auth: worker))
        .$1, 403);
    expect((await call('POST', 'v1/teams/$teamId/assignments/${a['id']}/status',
            body: {'status': 'cancelled'}, auth: worker))
        .$1, 403);
    expect((await call('POST', 'v1/teams/$teamId/assignments/${a['id']}/status',
            body: {'status': 'done'}, auth: other))
        .$1, 403);
    final (_, sara) = await call('GET', 'v1/teams/$teamId/assignments', auth: other);
    expect(sara['assignments'], isEmpty);
    expect(joined['me']['name'], 'Sara');

    final outsider = await device();
    expect((await call('GET', 'v1/teams/$teamId', auth: outsider)).$1, 404);
  });

  test('cancelling tells the member; cancelled tasks cannot be completed', () async {
    final (teamId, boss, worker, memberId) = await team();
    await linkTelegram(teamId, worker, 200);
    final a = await assign(teamId, boss, memberId);
    await call('POST', 'v1/teams/$teamId/assignments/${a['id']}/status',
        body: {'status': 'cancelled'}, auth: boss);
    expect(telegram.sent.last, (200, '🚫 “Prepare the report” ተሰርዟል።'));
    expect((await call('POST', 'v1/teams/$teamId/assignments/${a['id']}/status',
            body: {'status': 'done'}, auth: worker))
        .$1, 403);
  });

  test('a member who leaves loses access and their open tasks are cancelled', () async {
    final (teamId, boss, worker, memberId) = await team();
    final a = await assign(teamId, boss, memberId);
    expect((await call('DELETE', 'v1/teams/$teamId/members/$memberId', auth: worker)).$1, 204);
    expect((await call('GET', 'v1/teams/$teamId/assignments', auth: worker)).$1, 404);
    final (_, all) = await call('GET', 'v1/teams/$teamId/assignments', auth: boss);
    expect((all['assignments'] as List).single,
        containsPair('id', a['id']));
    expect((all['assignments'] as List).single['status'], 'cancelled');
  });

  test('team info: manager sees the invite code and the roster', () async {
    final (teamId, boss, worker, _) = await team();
    final (_, info) = await call('GET', 'v1/teams/$teamId', auth: boss);
    expect(info['team']['inviteCode'], isNotNull);
    expect((info['members'] as List).map((m) => m['name']), ['Almaz', 'Abebe']);

    final old = info['team']['inviteCode'];
    final (_, rotated) = await call('POST', 'v1/teams/$teamId/invite', body: {}, auth: boss);
    expect(rotated['inviteCode'], isNot(old));
    expect((await call('POST', 'v1/teams/$teamId/invite', body: {}, auth: worker)).$1, 403);
  });

  test('wrong invite codes are rate limited', () async {
    final auth = await device();
    for (var i = 0; i < 3; i++) {
      expect((await call('POST', 'v1/teams/join',
              body: {'code': 'XXXX-XXX$i', 'displayName': 'x'}, auth: auth))
          .$1, 404);
    }
    expect((await call('POST', 'v1/teams/join',
            body: {'code': 'XXXX-XXXX', 'displayName': 'x'}, auth: auth))
        .$1, 429);
  });

  test('deleting the team removes it for everyone', () async {
    final (teamId, boss, worker, memberId) = await team();
    await assign(teamId, boss, memberId);
    expect((await call('DELETE', 'v1/teams/$teamId', auth: worker)).$1, 403);
    expect((await call('DELETE', 'v1/teams/$teamId', auth: boss)).$1, 204);
    expect((await call('GET', 'v1/teams/$teamId', auth: worker)).$1, 404);
  });

  test('bad input is rejected', () async {
    final (teamId, boss, _, memberId) = await team();
    Future<int> post(Map<String, Object?> body) async =>
        (await call('POST', 'v1/teams/$teamId/assignments', body: body, auth: boss)).$1;
    expect(await post({'assigneeId': memberId, 'title': 'x', 'dueDate': '12/12/2026'}), 400);
    expect(await post({'assigneeId': 'nobody', 'title': 'x', 'dueDate': '2026-12-12'}), 400);
    expect(await post({'assigneeId': memberId, 'title': ' ', 'dueDate': '2026-12-12'}), 400);
    expect(await post({'assigneeId': memberId, 'title': 'x', 'dueDate': '2026-12-12', 'dueMinute': 2000}), 400);
  });

  // ---------------------------------------------------------------- sign-in

  test('teams need a signed-in account', () async {
    final auth = await newDevice();
    final (status, json) = await call('POST', 'v1/teams',
        body: {'name': 'X', 'displayName': 'Y'}, auth: auth);
    expect(status, 401);
    expect(json['code'], 'login_required');
    final (meStatus, _) = await call('GET', 'v1/me', auth: auth);
    expect(meStatus, 401);
  });

  test('email code: wrong tries are limited, the right code signs in', () async {
    final auth = await newDevice();
    await call('POST', 'v1/auth/email',
        body: {'email': ' Sara@Example.com ', 'language': 'am'}, auth: auth);
    expect(mailer.sent.single.$1, 'sara@example.com');
    expect(mailer.sent.single.$2, contains('ወደ Trackie'));
    final code = mailer.lastCode('sara@example.com');
    final wrong = code == '000000' ? '111111' : '000000';

    final (s1, j1) = await call('POST', 'v1/auth/verify',
        body: {'email': 'sara@example.com', 'code': wrong}, auth: auth);
    expect((s1, j1['code']), (400, 'wrong_code'));
    final (s2, j2) = await call('POST', 'v1/auth/verify',
        body: {'email': 'SARA@example.com', 'code': '${code.substring(0, 3)} ${code.substring(3)}'},
        auth: auth);
    expect(s2, 200);
    expect(j2['account']['email'], 'sara@example.com');

    // Codes are single use.
    final (s3, j3) = await call('POST', 'v1/auth/verify',
        body: {'email': 'sara@example.com', 'code': code}, auth: auth);
    expect((s3, j3['code']), (400, 'code_expired'));
  });

  test('five wrong codes burn the code', () async {
    final auth = await newDevice();
    await call('POST', 'v1/auth/email', body: {'email': 'a@b.co'}, auth: auth);
    final code = mailer.lastCode('a@b.co');
    final wrong = code == '000000' ? '111111' : '000000';
    for (var i = 0; i < 5; i++) {
      await call('POST', 'v1/auth/verify', body: {'email': 'a@b.co', 'code': wrong}, auth: auth);
    }
    final (status, json) = await call('POST', 'v1/auth/verify',
        body: {'email': 'a@b.co', 'code': code}, auth: auth);
    expect((status, json['code']), (400, 'code_expired'));
  });

  test('codes per address are rate limited and bad addresses refused', () async {
    final auth = await newDevice();
    for (var i = 0; i < 5; i++) {
      final (s, _) = await call('POST', 'v1/auth/email', body: {'email': 'x@y.co'}, auth: auth);
      expect(s, 204);
    }
    final (limited, j) = await call('POST', 'v1/auth/email', body: {'email': 'x@y.co'}, auth: auth);
    expect((limited, j['code']), (429, 'rate_limited'));
    final (bad, j2) = await call('POST', 'v1/auth/email', body: {'email': 'not-an-email'}, auth: auth);
    expect((bad, j2['code']), (400, 'bad_email'));
  });

  test('a new phone signed in to the same account gets the same membership',
      () async {
    final (teamId, _, _, memberId) = await team();
    // Abebe is person2@example.com; his new phone signs in.
    final phone = await newDevice();
    await signIn(phone, 'person2@example.com');
    final (status, me) = await call('GET', 'v1/me', auth: phone);
    expect(status, 200);
    expect(me['account']['email'], 'person2@example.com');
    final teams = me['teams'] as List;
    expect(teams.single['team']['id'], teamId);
    expect(teams.single['me']['id'], memberId);

    // After signing out, this phone can no longer act for him.
    await call('POST', 'v1/auth/logout', body: {}, auth: phone);
    final (after, _) = await call('GET', 'v1/teams/$teamId', auth: phone);
    expect(after, 401);
  });

  test('the roster shows emails so the manager knows who is who', () async {
    final (teamId, boss, _, _) = await team();
    final (_, info) = await call('GET', 'v1/teams/$teamId', auth: boss);
    final emails = [for (final m in info['members'] as List) m['email']];
    expect(emails, containsAll(['person1@example.com', 'person2@example.com']));
  });

  test('deleting an account closes the teams it manages', () async {
    final (teamId, boss, worker, _) = await team();
    final (status, _) = await call('DELETE', 'v1/me', auth: boss);
    expect(status, 204);
    final (gone, _) = await call('GET', 'v1/teams/$teamId', auth: worker);
    expect(gone, 404);
    final (signedOut, _) = await call('GET', 'v1/me', auth: boss);
    expect(signedOut, 401);
  });

  test('without a mailer, sign-in is unavailable', () async {
    final bare = Relay(await RelayStore.open(null), telegram,
        const RelayConfig(botUsername: 'TrackieBot'));
    final s2 = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    s2.listen(bare.handle);
    final c = HttpClient();
    final reg = await (await c.post('127.0.0.1', s2.port, '/v1/devices')).close();
    final dev = jsonDecode(await reg.transform(utf8.decoder).join()) as Map;
    final req = await c.post('127.0.0.1', s2.port, '/v1/auth/email');
    req.headers.set('authorization', 'Bearer ${dev['deviceId']}.${dev['secret']}');
    req.write(jsonEncode({'email': 'a@b.co'}));
    final res = await req.close();
    await res.drain<void>();
    expect(res.statusCode, 503);
    c.close(force: true);
    await s2.close(force: true);
  });

  // ------------------------------------------------------- privacy, cleanup

  Future<HttpServer> serve(Relay r) async {
    final s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    s.listen(r.handle);
    return s;
  }

  test('the privacy policy is served as HTML at /privacy', () async {
    final withPolicy = Relay(await RelayStore.open(null), telegram,
        const RelayConfig(botUsername: 'B', privacyPolicyHtml: '<h1>Policy</h1>'));
    final s1 = await serve(withPolicy);
    final res = await (await client.get('127.0.0.1', s1.port, '/privacy')).close();
    expect(res.statusCode, 200);
    expect(res.headers.contentType?.mimeType, 'text/html');
    expect(await res.transform(utf8.decoder).join(), '<h1>Policy</h1>');
    await s1.close(force: true);

    final (status, _) = await call('GET', 'privacy'); // none configured
    expect(status, 404);
  });

  test('housekeeping deletes finished assignments after 400 days', () async {
    var now = DateTime.utc(2026, 1, 1);
    final store = await RelayStore.open(null);
    final r = Relay(store, telegram, const RelayConfig(botUsername: 'B'),
        mailer: mailer, clock: () => now);
    store.assignments['old'] = <String, Object?>{
      'teamId': 't', 'status': 'done', 'updatedAt': '2026-01-01T00:00:00.000Z'};
    store.assignments['open'] = <String, Object?>{
      'teamId': 't', 'status': 'assigned', 'updatedAt': '2026-01-01T00:00:00.000Z'};
    now = DateTime.utc(2027, 1, 1); // 365 days: still kept
    await r.housekeeping();
    expect(store.assignments.keys, containsAll(['old', 'open']));
    now = DateTime.utc(2027, 2, 10); // > 400 days
    await r.housekeeping();
    expect(store.assignments.keys, ['open']); // open tasks are never pruned
  });
}

Future<String> _code(
    Future<(int, Map<String, dynamic>)> Function(String, String,
            {Map<String, Object?>? body, String? auth})
        call,
    String teamId,
    String boss) async {
  final (_, info) = await call('GET', 'v1/teams/$teamId', auth: boss);
  return info['team']['inviteCode'] as String;
}
