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
  late MemoryPhotoStore photos;
  var people = 0;
  late HttpClient client;
  late Uri base;

  setUp(() async {
    telegram = FakeTelegram();
    mailer = FakeMailer();
    photos = MemoryPhotoStore();
    people = 0;
    relay = Relay(await RelayStore.open(null), telegram,
        const RelayConfig(
            botUsername: 'TrackieBot',
            maxRegistrationsPerIpPerHour: 100,
            maxJoinAttemptsPerIpPerHour: 3,
            maxLoginEmailsPerIpPerHour: 100,
            maxPhotoBytes: 1024,
            secureCookies: false),
        mailer: mailer,
        photos: photos);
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

  /// Almaz creates "Sales" (she is the owner); Abebe joins. Returns (orgId, owner auth,
  /// member auth, member id).
  Future<(String, String, String, String)> org() async {
    final boss = await device();
    final (s1, created) = await call('POST', 'v1/orgs',
        body: {'name': 'Sales', 'displayName': 'Almaz', 'language': 'en'}, auth: boss);
    expect(s1, 200);
    expect(created['me']['role'], 'owner');
    final code = created['org']['inviteCode'] as String;
    final orgId = created['org']['id'] as String;

    final worker = await device();
    final formatted = '${code.substring(0, 4).toLowerCase()}-${code.substring(4)}';
    final (s2, joined) = await call('POST', 'v1/orgs/join',
        body: {'code': formatted, 'displayName': 'Abebe', 'language': 'am'}, auth: worker);
    expect(s2, 200);
    expect(joined['org']['id'], orgId);
    expect(joined['org'].containsKey('inviteCode'), isFalse);
    expect(joined['me']['role'], 'member');
    return (orgId, boss, worker, joined['me']['id'] as String);
  }

  Future<Map<String, dynamic>> assign(String orgId, String boss, String memberId,
      {String title = 'Prepare the report'}) async {
    final (status, a) = await call('POST', 'v1/orgs/$orgId/assignments',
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

  Future<void> linkTelegram(String orgId, String auth, int chat) async {
    final (_, r) = await call('POST', 'v1/orgs/$orgId/telegram', body: {}, auth: auth);
    final code = Uri.parse(r['link'] as String).queryParameters['start']!;
    await relay.onTelegramMessage(TelegramMessage(1, chat, '/start $code'));
  }

  Future<(int, Map<String, dynamic>)> setStatus(
          String orgId, String id, String auth, String status, [String? note]) =>
      call('POST', 'v1/orgs/$orgId/assignments/$id/status',
          body: {'status': status, 'note': ?note}, auth: auth);

  test('assign → member syncs it → submits a report → admin approves', () async {
    final (orgId, boss, worker, memberId) = await org();
    await linkTelegram(orgId, boss, 100);
    await linkTelegram(orgId, worker, 200);

    final a = await assign(orgId, boss, memberId);
    expect(a['status'], 'assigned');
    expect(a['creatorName'], 'Almaz');
    expect(telegram.sent.last.$1, 200);
    expect(telegram.sent.last.$2, contains('Prepare the report'));
    expect(telegram.sent.last.$2, contains('2026-12-12 14:00'));

    final (_, mine) = await call('GET', 'v1/orgs/$orgId/assignments?since=0', auth: worker);
    expect((mine['assignments'] as List).single['id'], a['id']);
    final seq = mine['seq'] as int;

    // A report is required.
    final (noReport, j) = await setStatus(orgId, a['id'], worker, 'submitted');
    expect((noReport, j['code']), (400, 'note_required'));

    final (s, sent) =
        await setStatus(orgId, a['id'], worker, 'submitted', 'Sent by email');
    expect(s, 200);
    expect(sent['status'], 'submitted');
    expect(sent['report'], 'Sent by email');
    expect(sent['submittedAt'], isNotNull);
    expect(sent['approvedAt'], isNull);
    expect(telegram.sent.last, (
      100,
      '📨 Abebe submitted “Prepare the report” for your approval.\n💬 Sent by email'
    ));

    final (_, changes) =
        await call('GET', 'v1/orgs/$orgId/assignments?since=$seq', auth: boss);
    expect((changes['assignments'] as List).single['status'], 'submitted');

    // Retrying the same change is harmless and does not notify again.
    final before = telegram.sent.length;
    await setStatus(orgId, a['id'], worker, 'submitted', 'Sent by email');
    expect(telegram.sent.length, before);

    // The member cannot approve their own work.
    expect((await setStatus(orgId, a['id'], worker, 'approved')).$1, 403);

    final (s2, ok) = await setStatus(orgId, a['id'], boss, 'approved', 'Great');
    expect(s2, 200);
    expect(ok['status'], 'approved');
    expect(ok['approvedAt'], isNotNull);
    expect(ok['reviewerName'], 'Almaz');
    expect(ok['reviewNote'], 'Great');
    expect(ok['report'], 'Sent by email');
    expect(telegram.sent.last.$1, 200);
    expect(telegram.sent.last.$2, contains('ተረጋግጧል'));

    // Approved work cannot be edited or re-submitted by the member.
    expect((await setStatus(orgId, a['id'], worker, 'submitted', 'again')).$1, 403);
    expect((await call('PATCH', 'v1/orgs/$orgId/assignments/${a['id']}',
            body: {'title': 'x'}, auth: boss))
        .$1, 409);
  });

  test('an admin sends work back with a reason; the member fixes and resubmits',
      () async {
    final (orgId, boss, worker, memberId) = await org();
    await linkTelegram(orgId, worker, 200);
    final a = await assign(orgId, boss, memberId);
    await setStatus(orgId, a['id'], worker, 'submitted', 'Done');

    final (noReason, j) = await setStatus(orgId, a['id'], boss, 'returned');
    expect((noReason, j['code']), (400, 'note_required'));
    final (s, back) =
        await setStatus(orgId, a['id'], boss, 'returned', 'Add the totals');
    expect(s, 200);
    expect(back['status'], 'returned');
    expect(back['reviewNote'], 'Add the totals');
    expect(telegram.sent.last.$2, contains('Add the totals'));

    // Admins cannot approve what is not submitted.
    expect((await setStatus(orgId, a['id'], boss, 'approved')).$1, 403);

    final (_, again) =
        await setStatus(orgId, a['id'], worker, 'submitted', 'Totals added');
    expect(again['status'], 'submitted');
    expect(again['report'], 'Totals added');
    final (_, ok) = await setStatus(orgId, a['id'], boss, 'approved');
    expect(ok['status'], 'approved');
    expect(ok['reviewNote'], isNull);

    // An approval can still be taken back.
    final (s2, undone) =
        await setStatus(orgId, a['id'], boss, 'returned', 'Wrong file');
    expect(s2, 200);
    expect(undone['approvedAt'], isNull);
  });

  test('checklist steps: ticking one starts the task; edits keep ticks', () async {
    final (orgId, boss, worker, memberId) = await org();
    final (_, a) = await call('POST', 'v1/orgs/$orgId/assignments',
        body: {
          'assigneeId': memberId,
          'title': 'Hall',
          'dueDate': '2027-03-08',
          'checklist': ['Book the hall', 'Pay the deposit', '  '],
        },
        auth: boss);
    expect(a['error'], 'Each step needs text');

    final (s, made) = await call('POST', 'v1/orgs/$orgId/assignments',
        body: {
          'assigneeId': memberId,
          'title': 'Hall',
          'dueDate': '2027-03-08',
          'checklist': ['Book the hall', 'Pay the deposit'],
        },
        auth: boss);
    expect(s, 200);
    final steps = (made['checklist'] as List).cast<Map>();
    expect(steps.map((i) => i['text']), ['Book the hall', 'Pay the deposit']);
    expect(steps.every((i) => i['done'] == false), isTrue);

    final path = 'v1/orgs/$orgId/assignments/${made['id']}/checklist/${steps[0]['id']}';
    expect((await call('POST', path, body: {'done': true}, auth: boss)).$1, 403);
    final (s2, ticked) = await call('POST', path, body: {'done': true}, auth: worker);
    expect(s2, 200);
    expect(ticked['status'], 'in_progress');
    expect(ticked['startedAt'], isNotNull);
    expect((ticked['checklist'] as List).first['done'], isTrue);

    final (s3, edited) = await call('PATCH', 'v1/orgs/$orgId/assignments/${made['id']}',
        body: {
          'dueDate': '2027-03-01',
          'checklist': [
            {'id': steps[0]['id'], 'text': 'Book the big hall'},
            {'text': 'Get the keys'},
          ],
        },
        auth: boss);
    expect(s3, 200);
    expect(edited['dueDate'], '2027-03-01');
    final after = (edited['checklist'] as List).cast<Map>();
    expect(after.map((i) => (i['text'], i['done'])),
        [('Book the big hall', true), ('Get the keys', false)]);

    // A bad field rejects the whole edit.
    final (s4, _) = await call('PATCH', 'v1/orgs/$orgId/assignments/${made['id']}',
        body: {'title': 'Changed', 'dueDate': 'soon'}, auth: boss);
    expect(s4, 400);
    final (_, list) = await call('GET', 'v1/orgs/$orgId/assignments', auth: boss);
    expect((list['assignments'] as List).single['title'], 'Hall');

    // Members cannot edit.
    expect((await call('PATCH', 'v1/orgs/$orgId/assignments/${made['id']}',
            body: {'title': 'x'}, auth: worker))
        .$1, 403);
  });

  test('one task for several people at once', () async {
    final (orgId, boss, _, memberId) = await org();
    final (_, info) = await call('GET', 'v1/orgs/$orgId', auth: boss);
    final bossId = info['me']['id'];
    final (s, r) = await call('POST', 'v1/orgs/$orgId/assignments',
        body: {'assigneeIds': [memberId, bossId, memberId], 'title': 'Rehearsal',
            'dueDate': '2027-03-07'},
        auth: boss);
    expect(s, 200);
    final list = (r['assignments'] as List).cast<Map>();
    expect(list.map((a) => a['assigneeName']), ['Abebe', 'Almaz']);
    expect(list[0]['id'], isNot(list[1]['id']));

    final (bad, _) = await call('POST', 'v1/orgs/$orgId/assignments',
        body: {'assigneeIds': [memberId, 'nobody'], 'title': 'x', 'dueDate': '2027-03-07'},
        auth: boss);
    expect(bad, 400);
    final (_, all) = await call('GET', 'v1/orgs/$orgId/assignments', auth: boss);
    expect((all['assignments'] as List), hasLength(2)); // nothing half-created
  });

  test('proof photos: the assignee adds them, admins can view them', () async {
    final (orgId, boss, worker, memberId) = await org();
    final a = await assign(orgId, boss, memberId);
    final photosPath = 'v1/orgs/$orgId/assignments/${a['id']}/photos';

    Future<(int, Map<String, dynamic>)> upload(String auth, List<int> bytes) async {
      final request = await client.openUrl('POST', base.resolve(photosPath));
      request.headers.set('authorization', 'Bearer $auth');
      request.headers.contentType = ContentType('image', 'jpeg');
      request.add(bytes);
      final response = await request.close();
      final text = await response.transform(utf8.decoder).join();
      return (response.statusCode, jsonDecode(text) as Map<String, dynamic>);
    }

    final jpeg = [0xFF, 0xD8, 0xFF, 0xE0, ...List.filled(100, 7)];
    expect((await upload(boss, jpeg)).$1, 403);
    final (bad, badJson) = await upload(worker, utf8.encode('<html>not a photo'));
    expect((bad, badJson['code']), (415, 'not_an_image'));
    expect((await upload(worker, [0xFF, 0xD8, 0xFF, ...List.filled(2000, 1)])).$1, 413);

    final (s, r) = await upload(worker, jpeg);
    expect(s, 200);
    final photoId = r['photo']['id'] as String;
    expect(r['assignment']['status'], 'in_progress');
    expect(photos.photos[photoId], jpeg);

    for (final auth in [boss, worker]) {
      final request = await client.openUrl('GET', base.resolve('$photosPath/$photoId'));
      request.headers.set('authorization', 'Bearer $auth');
      final response = await request.close();
      expect(response.statusCode, 200);
      expect(response.headers.contentType?.mimeType, 'image/jpeg');
      expect(await response.fold<List<int>>([], (b, c) => b..addAll(c)), jpeg);
    }
    final outsider = await device();
    expect((await call('GET', '$photosPath/$photoId', auth: outsider)).$1, 404);
    expect((await call('GET', '$photosPath/nope', auth: boss)).$1, 404);

    // Limit per task.
    for (var i = 0; i < 3; i++) {
      expect((await upload(worker, jpeg)).$1, 200);
    }
    final (full, fullJson) = await upload(worker, jpeg);
    expect((full, fullJson['code']), (400, 'too_many_photos'));

    expect((await call('DELETE', '$photosPath/$photoId', auth: worker)).$1, 204);
    expect(photos.photos.containsKey(photoId), isFalse);

    // Once submitted, photos are fixed.
    await setStatus(orgId, a['id'], worker, 'submitted', 'Photos attached');
    expect((await upload(worker, jpeg)).$1, 409);

    // Deleting the org deletes its photos.
    expect(photos.photos, hasLength(3));
    await call('DELETE', 'v1/orgs/$orgId', auth: boss);
    expect(photos.photos, isEmpty);
  });

  test('admins add people by email; they join when they first sign in', () async {
    final (orgId, boss, _, _) = await org();
    // person2 (Abebe) is already a member; person9 has an account already.
    final existing = await newDevice();
    await signIn(existing, 'person9@example.com');

    final (s, r) = await call('POST', 'v1/orgs/$orgId/people',
        body: {
          'people': [
            {'email': ' Hana@Example.com ', 'name': 'Hana', 'department': 'Decor'},
            {'email': 'person2@example.com', 'name': 'Abebe again'},
            {'email': 'not-an-email', 'name': 'x'},
            {'email': 'person9@example.com', 'name': 'Kebede', 'role': 'admin'},
            {'email': 'hana@example.com', 'name': 'Duplicate'},
          ],
        },
        auth: boss);
    expect(s, 200);
    final added = (r['added'] as List).cast<Map>();
    expect(added.map((m) => (m['email'], m['pending'])),
        [('hana@example.com', true), ('person9@example.com', false)]);
    expect(added[0]['department'], 'Decor');
    expect(added[1]['role'], 'admin');
    expect((r['skipped'] as List).map((m) => m['reason']),
        ['already_member', 'bad_email', 'already_member']);

    // Hana can be given work before she has the app.
    final hanaId = added[0]['id'] as String;
    final task = await assign(orgId, boss, hanaId, title: 'Flowers');
    expect(task['department'], 'Decor');

    // Kebede already had an account, so he is in the org at once.
    final (_, kebede) = await call('GET', 'v1/me', auth: existing);
    expect((kebede['orgs'] as List).single['me']['role'], 'admin');

    // Hana signs in for the first time: the org and her task are there.
    final phone = await newDevice();
    await signIn(phone, 'HANA@example.com');
    final (_, me) = await call('GET', 'v1/me', auth: phone);
    final mine = (me['orgs'] as List).single;
    expect(mine['org']['id'], orgId);
    expect(mine['me']['id'], hanaId);
    expect(mine['me']['pending'], isFalse);
    final (_, tasks) = await call('GET', 'v1/orgs/$orgId/assignments', auth: phone);
    expect((tasks['assignments'] as List).single['title'], 'Flowers');

    // Members cannot add people.
    final (_, roster) = await call('GET', 'v1/orgs/$orgId', auth: boss);
    expect((roster['members'] as List), hasLength(4));
    expect((await call('POST', 'v1/orgs/$orgId/people',
            body: {'people': [{'email': 'z@z.co'}]}, auth: phone))
        .$1, 403);
  });

  test('roles: the owner picks admins; admins run the rest; departments', () async {
    final (orgId, boss, worker, memberId) = await org();
    final (_, info) = await call('GET', 'v1/orgs/$orgId', auth: boss);
    final bossId = info['me']['id'] as String;
    final a = await assign(orgId, boss, memberId);

    // The owner cannot leave or step down without handing over.
    final (s1, j1) = await call('PATCH', 'v1/orgs/$orgId/members/$bossId',
        body: {'role': 'member'}, auth: boss);
    expect((s1, j1['code']), (400, 'owner_role'));
    final (s2, j2) = await call('DELETE', 'v1/orgs/$orgId/members/$bossId', auth: boss);
    expect((s2, j2['code']), (400, 'owner_cannot_leave'));
    expect((await call('PATCH', 'v1/orgs/$orgId/members/$bossId',
            body: {'department': 'x'}, auth: worker))
        .$1, 403);

    final (s3, promoted) = await call('PATCH', 'v1/orgs/$orgId/members/$memberId',
        body: {'role': 'admin', 'department': ' Logistics ', 'name': 'Abebe K.'},
        auth: boss);
    expect(s3, 200);
    expect(promoted['role'], 'admin');
    expect(promoted['department'], 'Logistics');

    // His open task follows the new name and department.
    final (_, list) = await call('GET', 'v1/orgs/$orgId/assignments', auth: worker);
    final task = (list['assignments'] as List).cast<Map>().singleWhere((t) => t['id'] == a['id']);
    expect((task['assigneeName'], task['department']), ('Abebe K.', 'Logistics'));

    // As an admin, Abebe sees the invite code, edits people and the profile,
    // but cannot choose admins, remove the owner or delete the organization.
    final (_, his) = await call('GET', 'v1/orgs/$orgId', auth: worker);
    expect(his['org']['inviteCode'], isNotNull);
    expect(his['departments'], ['Logistics']);
    final sara = await device();
    final (_, joined) = await call('POST', 'v1/orgs/join',
        body: {'code': await _code(call, orgId, boss), 'displayName': 'Sara'}, auth: sara);
    final saraId = joined['me']['id'] as String;
    expect((await call('PATCH', 'v1/orgs/$orgId/members/$saraId',
            body: {'department': 'Decor'}, auth: worker))
        .$1, 200);
    expect((await call('PATCH', 'v1/orgs/$orgId/members/$saraId',
            body: {'role': 'admin'}, auth: worker))
        .$1, 403);
    expect((await call('DELETE', 'v1/orgs/$orgId/members/$bossId', auth: worker)).$1, 400);
    expect((await call('DELETE', 'v1/orgs/$orgId', auth: worker)).$1, 403);
    final (_, added) = await call('POST', 'v1/orgs/$orgId/people',
        body: {'people': [{'email': 'new@x.co', 'role': 'admin'}]}, auth: worker);
    expect((added['skipped'] as List).single['reason'], 'owner_only');

    // Only the owner removes an admin; an admin may leave on their own.
    await call('PATCH', 'v1/orgs/$orgId/members/$saraId', body: {'role': 'admin'}, auth: boss);
    expect((await call('DELETE', 'v1/orgs/$orgId/members/$saraId', auth: worker)).$1, 403);
    expect((await call('DELETE', 'v1/orgs/$orgId/members/$saraId', auth: sara)).$1, 204);
  });

  test('the owner hands the organization over', () async {
    final (orgId, boss, worker, memberId) = await org();
    final (_, info) = await call('GET', 'v1/orgs/$orgId', auth: boss);
    final bossId = info['me']['id'] as String;
    expect((await call('POST', 'v1/orgs/$orgId/owner',
            body: {'memberId': bossId}, auth: worker))
        .$1, 403);
    final (_, pending) = await call('POST', 'v1/orgs/$orgId/people',
        body: {'people': [{'email': 'later@x.co'}]}, auth: boss);
    final (s0, j0) = await call('POST', 'v1/orgs/$orgId/owner',
        body: {'memberId': (pending['added'] as List).single['id']}, auth: boss);
    expect((s0, j0['code']), (400, 'pending_member'));

    final (s, r) = await call('POST', 'v1/orgs/$orgId/owner',
        body: {'memberId': memberId}, auth: boss);
    expect(s, 200);
    expect(r['owner']['role'], 'owner');
    expect(r['me']['role'], 'admin');
    // Almaz is an admin now and may leave; Abebe may delete the organization.
    expect((await call('DELETE', 'v1/orgs/$orgId/members/$bossId', auth: boss)).$1, 204);
    expect((await call('DELETE', 'v1/orgs/$orgId', auth: worker)).$1, 204);
  });

  test('deleting the owner account hands the organization to an admin', () async {
    final (orgId, boss, worker, memberId) = await org();
    await call('PATCH', 'v1/orgs/$orgId/members/$memberId',
        body: {'role': 'admin'}, auth: boss);
    expect((await call('DELETE', 'v1/me', auth: boss)).$1, 204);
    final (s, info) = await call('GET', 'v1/orgs/$orgId', auth: worker);
    expect(s, 200);
    final me = (info['members'] as List).single;
    expect((me['name'], me['role']), ('Abebe', 'owner'));
  });

  test('organization profile and logo', () async {
    final owner = await device();
    final (s, created) = await call('POST', 'v1/orgs',
        body: {
          'name': 'Corvex',
          'displayName': 'Almaz',
          'industry': 'Software',
          'size': '11-50',
          'location': 'Addis Ababa',
        },
        auth: owner);
    expect(s, 200);
    final org = created['org'] as Map;
    expect((org['industry'], org['size'], org['location'], org['hasLogo'], org['plan']),
        ('Software', '11-50', 'Addis Ababa', false, 'pilot'));
    final orgId = org['id'] as String;

    final (bad, _) = await call('PATCH', 'v1/orgs/$orgId',
        body: {'website': 'javascript:alert(1)'}, auth: owner);
    expect(bad, 400);
    final (s2, updated) = await call('PATCH', 'v1/orgs/$orgId',
        body: {'name': 'Corvex Software', 'website': 'https://corvex.et'}, auth: owner);
    expect(s2, 200);
    expect((updated['org']['name'], updated['org']['website']),
        ('Corvex Software', 'https://corvex.et'));

    Future<int> sendLogo(List<int> bytes) async {
      final request = await client.openUrl('POST', base.resolve('v1/orgs/$orgId/logo'));
      request.headers.set('authorization', 'Bearer $owner');
      request.add(bytes);
      final response = await request.close();
      await response.drain<void>();
      return response.statusCode;
    }

    final png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3];
    expect(await sendLogo(utf8.encode('nope')), 415);
    expect(await sendLogo(png), 200);
    expect(await sendLogo(png), 200); // replacing deletes the old file
    expect(photos.photos, hasLength(1));
    final request = await client.openUrl('GET', base.resolve('v1/orgs/$orgId/logo'));
    request.headers.set('authorization', 'Bearer $owner');
    final response = await request.close();
    expect(response.headers.contentType?.mimeType, 'image/png');
    expect(await response.fold<List<int>>([], (b, c) => b..addAll(c)), png);

    expect((await call('DELETE', 'v1/orgs/$orgId/logo', auth: owner)).$1, 204);
    expect(photos.photos, isEmpty);
    expect((await call('GET', 'v1/orgs/$orgId/logo', auth: owner)).$1, 404);
  });

  test('the audit log records who did what, newest first, for admins only', () async {
    final (orgId, boss, worker, memberId) = await org();
    final a = await assign(orgId, boss, memberId);
    await setStatus(orgId, a['id'], worker, 'submitted', 'Done');
    await setStatus(orgId, a['id'], boss, 'approved');
    await call('PATCH', 'v1/orgs/$orgId', body: {'industry': 'Retail'}, auth: boss);

    expect((await call('GET', 'v1/orgs/$orgId/audit', auth: worker)).$1, 403);
    final (s, page) = await call('GET', 'v1/orgs/$orgId/audit?limit=3', auth: boss);
    expect(s, 200);
    final entries = (page['entries'] as List).cast<Map>();
    expect(entries.map((e) => (e['action'], e['actorName'])), [
      ('org.updated', 'Almaz'),
      ('assignment.approved', 'Almaz'),
      ('assignment.submitted', 'Abebe'),
    ]);
    expect(entries[1]['summary'], '“Prepare the report” (Abebe)');
    final (_, rest) = await call('GET', 'v1/orgs/$orgId/audit?before=${page['next']}',
        auth: boss);
    expect((rest['entries'] as List).map((e) => e['action']),
        ['task.assigned', 'member.joined', 'org.created']);
    expect(rest['next'], isNull);
  });

  test('web console: email code → session cookie, which needs the console header',
      () async {
    final (orgId, boss, _, _) = await org();
    Future<(int, Map<String, dynamic>, HttpClientResponse)> web(String method, String path,
        {Map<String, Object?>? body, String? cookie, bool header = true}) async {
      final request = await client.openUrl(method, base.resolve(path));
      request.headers.contentType = ContentType.json;
      if (cookie != null) request.headers.set('cookie', cookie);
      if (header) request.headers.set('x-trackie-console', '1');
      if (body != null) request.write(jsonEncode(body));
      final response = await request.close();
      final text = await response.transform(utf8.decoder).join();
      return (
        response.statusCode,
        text.isEmpty ? <String, dynamic>{} : jsonDecode(text) as Map<String, dynamic>,
        response,
      );
    }

    expect((await web('POST', 'v1/web/auth/email', body: {'email': 'person1@example.com'})).$1,
        204);
    final (bad, badJson, _) = await web('POST', 'v1/web/auth/verify',
        body: {'email': 'person1@example.com', 'code': '12345x'});
    expect((bad, badJson['code']), (400, 'wrong_code'));
    final (s, json, response) = await web('POST', 'v1/web/auth/verify',
        body: {'email': 'person1@example.com', 'code': mailer.lastCode('person1@example.com')});
    expect(s, 200);
    expect(json['account']['email'], 'person1@example.com');
    final cookie = response.cookies.single;
    expect((cookie.name, cookie.httpOnly, cookie.sameSite, cookie.path),
        ('trackie_session', true, SameSite.strict, '/'));
    final session = 'trackie_session=${cookie.value}';

    final (s2, me, _) = await web('GET', 'v1/me', cookie: session, header: false);
    expect(s2, 200); // reads work without the header (e.g. <img> for photos)
    expect((me['orgs'] as List).single['org']['id'], orgId);

    // Changes need the console header, so another site cannot forge them.
    final (s3, csrf, _) = await web('PATCH', 'v1/orgs/$orgId',
        body: {'industry': 'x'}, cookie: session, header: false);
    expect((s3, csrf['code']), (403, 'csrf'));
    expect((await web('PATCH', 'v1/orgs/$orgId', body: {'industry': 'x'}, cookie: session)).$1,
        200);

    // A session cookie is not a bearer token, and vice versa.
    expect((await call('GET', 'v1/me', auth: cookie.value)).$1, 401);
    expect((await web('GET', 'v1/me', cookie: 'trackie_session=$boss')).$1, 401);

    final (s4, _, out) = await web('POST', 'v1/web/auth/logout', cookie: session);
    expect(s4, 204);
    expect(out.cookies.single.maxAge, 0);
    expect((await web('GET', 'v1/me', cookie: session)).$1, 401);
  });

  test('web sessions expire', () async {
    var now = DateTime.utc(2027, 1, 1);
    final store = await RelayStore.open(null);
    final r = Relay(store, telegram,
        const RelayConfig(botUsername: 'B', secureCookies: false), mailer: mailer, clock: () => now);
    final s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    s.listen(r.handle);
    final at = Uri.parse('http://127.0.0.1:${s.port}/');
    Future<HttpClientResponse> post(String path, Map<String, Object?> body, [String? cookie]) async {
      final request = await client.openUrl(cookie == null ? 'POST' : 'GET', at.resolve(path));
      if (cookie != null) {
        request.headers.set('cookie', cookie);
      } else {
        request.write(jsonEncode(body));
      }
      return request.close();
    }

    await (await post('v1/web/auth/email', {'email': 'a@b.co'})).drain<void>();
    final verified = await post('v1/web/auth/verify', {'email': 'a@b.co', 'code': mailer.lastCode('a@b.co')});
    await verified.drain<void>();
    final cookie = 'trackie_session=${verified.cookies.single.value}';
    final ok = await post('v1/me', {}, cookie);
    await ok.drain<void>();
    expect(ok.statusCode, 200);
    now = now.add(const Duration(days: 8));
    final late = await post('v1/me', {}, cookie);
    await late.drain<void>();
    expect(late.statusCode, 401);
    await r.housekeeping();
    expect(store.devices.values.where((d) => (d as Map)['web'] == true), isEmpty);
    await s.close(force: true);
  });

  // -------------------------------------------------------------- task pool

  test('task pool: list the work, then assign people; state follows their work',
      () async {
    final (orgId, boss, worker, memberId) = await org();
    final sara = await device();
    final (_, joined) = await call('POST', 'v1/orgs/join',
        body: {'code': await _code(call, orgId, boss), 'displayName': 'Sara'}, auth: sara);
    final saraId = joined['me']['id'] as String;

    // Members cannot see or change the pool.
    expect((await call('GET', 'v1/orgs/$orgId/tasks', auth: worker)).$1, 403);
    expect((await call('POST', 'v1/orgs/$orgId/tasks', body: {'title': 'x'}, auth: worker)).$1,
        403);

    final (s, task) = await call('POST', 'v1/orgs/$orgId/tasks',
        body: {
          'title': 'Decorate the hall',
          'department': 'Decor',
          'needed': 2,
          'checklist': ['Flowers', 'Banners'],
        },
        auth: boss);
    expect(s, 200, reason: '$task');
    expect((task['state'], task['dueDate'], task['assignedCount']), ('unassigned', null, 0));
    final taskId = task['id'] as String;
    final (_, before) = await call('GET', 'v1/orgs/$orgId/assignments', auth: worker);
    expect(before['assignments'], isEmpty); // nobody has it yet

    // No date yet, so assigning needs one.
    final (s1, j1) = await call('POST', 'v1/orgs/$orgId/tasks/$taskId/assign',
        body: {'memberIds': [memberId]}, auth: boss);
    expect((s1, j1['code']), (400, 'due_date_required'));
    final (s2, r) = await call('POST', 'v1/orgs/$orgId/tasks/$taskId/assign',
        body: {'memberIds': [memberId], 'dueDate': '2027-03-07', 'dueMinute': 9 * 60},
        auth: boss);
    expect(s2, 200);
    expect((r['task']['state'], r['task']['assignedCount']), ('assigned', 1));
    final abebeCopy = (r['assignments'] as List).single as Map;
    expect((abebeCopy['taskId'], abebeCopy['title'], abebeCopy['dueDate']),
        (taskId, 'Decorate the hall', '2027-03-07'));
    expect((abebeCopy['checklist'] as List).map((i) => i['text']), ['Flowers', 'Banners']);

    // Assigning the same person again is skipped.
    final (_, again) = await call('POST', 'v1/orgs/$orgId/tasks/$taskId/assign',
        body: {'memberIds': [memberId, saraId], 'dueDate': '2027-03-07'}, auth: boss);
    expect((again['skipped'] as List).single['reason'], 'already_assigned');
    final saraCopy = (again['assignments'] as List).single as Map;
    expect(saraCopy['assigneeName'], 'Sara');

    // Editing the task reaches both copies and keeps their ticks.
    final steps = (abebeCopy['checklist'] as List).cast<Map>();
    await call('POST',
        'v1/orgs/$orgId/assignments/${abebeCopy['id']}/checklist/${steps[0]['id']}',
        body: {'done': true}, auth: worker);
    final (s3, edited) = await call('PATCH', 'v1/orgs/$orgId/tasks/$taskId',
        body: {
          'title': 'Decorate the main hall',
          'dueDate': '2027-03-06',
          'checklist': [
            {'id': steps[0]['id'], 'text': 'Flowers'},
            {'text': 'Balloons'},
          ],
        },
        auth: boss);
    expect(s3, 200);
    expect(edited['title'], 'Decorate the main hall');
    final (_, mine) = await call('GET', 'v1/orgs/$orgId/assignments', auth: worker);
    final copy = (mine['assignments'] as List).single as Map;
    expect((copy['title'], copy['dueDate'], copy['dueMinute']),
        ('Decorate the main hall', '2027-03-06', 9 * 60));
    expect((copy['checklist'] as List).map((i) => (i['text'], i['done'])),
        [('Flowers', true), ('Balloons', false)]);

    // Both submit; the task is done once both are approved.
    for (final (auth, id) in [(worker, abebeCopy['id']), (sara, saraCopy['id'])]) {
      await setStatus(orgId, id, auth, 'submitted', 'Done');
    }
    await setStatus(orgId, abebeCopy['id'], boss, 'approved');
    final (_, list1) = await call('GET', 'v1/orgs/$orgId/tasks', auth: boss);
    Map pooled(Map list) =>
        (list['tasks'] as List).cast<Map>().singleWhere((t) => t['id'] == taskId);
    expect((pooled(list1)['state'], pooled(list1)['approvedCount']), ('assigned', 1));
    final seq = list1['seq'] as int;
    await setStatus(orgId, saraCopy['id'], boss, 'approved');

    // A change to someone's work brings the task back in the next sync.
    final (_, list2) = await call('GET', 'v1/orgs/$orgId/tasks?since=$seq', auth: boss);
    expect(pooled(list2)['state'], 'done');
    expect((pooled(list2)['people'] as List).map((p) => (p['name'], p['status'])),
        [('Abebe', 'approved'), ('Sara', 'approved')]);
  });

  test('task pool: people who decline or leave free their place', () async {
    final (orgId, boss, worker, memberId) = await org();
    final (_, task) = await call('POST', 'v1/orgs/$orgId/tasks',
        body: {'title': 'Sound check', 'dueDate': '2027-03-08'}, auth: boss);
    final (_, r) = await call('POST', 'v1/orgs/$orgId/tasks/${task['id']}/assign',
        body: {'memberIds': [memberId]}, auth: boss);
    final copy = (r['assignments'] as List).single as Map;
    expect(copy['dueDate'], '2027-03-08'); // the task's own date
    await setStatus(orgId, copy['id'], worker, 'declined', 'I am away');
    final (_, list) = await call('GET', 'v1/orgs/$orgId/tasks', auth: boss);
    final t = (list['tasks'] as List).single as Map;
    expect((t['state'], t['assignedCount']), ('unassigned', 0));
    expect((t['people'] as List).single['status'], 'declined');
    // They can be given it again.
    final (_, again) = await call('POST', 'v1/orgs/$orgId/tasks/${task['id']}/assign',
        body: {'memberIds': [memberId]}, auth: boss);
    expect((again['assignments'] as List), hasLength(1));
    // Undoing the old decline now would give them the task twice.
    final (s2, j2) = await setStatus(orgId, copy['id'], worker, 'assigned');
    expect((s2, j2['code']), (409, 'already_assigned'));
  });

  test('task pool: cancelling a task cancels the unfinished copies only', () async {
    final (orgId, boss, worker, memberId) = await org();
    await linkTelegram(orgId, worker, 200);
    final (_, made) = await call('POST', 'v1/orgs/$orgId/assignments',
        body: {'assigneeId': memberId, 'title': 'Print invitations', 'dueDate': '2027-03-01'},
        auth: boss);
    // Direct assignment created a task in the pool.
    final taskId = made['taskId'] as String;
    final (_, list) = await call('GET', 'v1/orgs/$orgId/tasks', auth: boss);
    expect((list['tasks'] as List).single['title'], 'Print invitations');

    expect((await call('DELETE', 'v1/orgs/$orgId/tasks/$taskId', auth: boss)).$1, 204);
    expect(telegram.sent.last.$2, contains('Print invitations'));
    final (_, mine) = await call('GET', 'v1/orgs/$orgId/assignments', auth: worker);
    expect((mine['assignments'] as List).single['status'], 'cancelled');
    final (_, after) = await call('GET', 'v1/orgs/$orgId/tasks', auth: boss);
    expect((after['tasks'] as List).single['state'], 'cancelled');
    final (s, j) = await call('POST', 'v1/orgs/$orgId/tasks/$taskId/assign',
        body: {'memberIds': [memberId]}, auth: boss);
    expect((s, j['code']), (409, 'task_cancelled'));
    final (s2, j2) = await setStatus(orgId, made['id'], boss, 'assigned');
    expect((s2, j2['code']), (409, 'task_cancelled'));
  });

  test('task pool: many tasks at once, all or nothing', () async {
    final (orgId, boss, _, _) = await org();
    final (bad, j) = await call('POST', 'v1/orgs/$orgId/tasks',
        body: {
          'tasks': [
            {'title': 'Venue'},
            {'title': 'Catering', 'dueDate': '8 March'},
          ],
        },
        auth: boss);
    expect((bad, j['error']), (400, 'Task 2: dueDate must be YYYY-MM-DD'));
    final (_, none) = await call('GET', 'v1/orgs/$orgId/tasks', auth: boss);
    expect(none['tasks'], isEmpty);

    final (s, r) = await call('POST', 'v1/orgs/$orgId/tasks',
        body: {
          'tasks': [
            {'title': 'Venue', 'department': 'Logistics'},
            {'title': 'Catering', 'dueDate': '2027-03-08', 'needed': 3},
          ],
        },
        auth: boss);
    expect(s, 200);
    expect((r['tasks'] as List).map((t) => (t['title'], t['needed'])),
        [('Venue', 1), ('Catering', 3)]);
  });

  test('status rules', () {
    bool can(String from, String to, {bool assignee = false, bool admin = false}) =>
        OrgsApi.canSetStatus(from, to, isAssignee: assignee, isAdmin: admin);
    expect(can('assigned', 'submitted', assignee: true), isTrue);
    expect(can('returned', 'submitted', assignee: true), isTrue);
    expect(can('submitted', 'in_progress', assignee: true), isTrue); // withdraw
    expect(can('approved', 'in_progress', assignee: true), isFalse);
    expect(can('cancelled', 'submitted', assignee: true), isFalse);
    expect(can('assigned', 'approved', admin: true), isFalse);
    expect(can('submitted', 'approved', admin: true), isTrue);
    expect(can('submitted', 'approved', assignee: true), isFalse);
    expect(can('approved', 'cancelled', admin: true), isTrue);
    expect(can('declined', 'assigned', admin: true), isTrue);
    expect(can('assigned', 'submitted', admin: true), isFalse);
    // An admin who is also the assignee may do both.
    expect(can('assigned', 'submitted', assignee: true, admin: true), isTrue);
  });

  test('roles: members cannot assign, cancel or see others\' tasks', () async {
    final (orgId, boss, worker, memberId) = await org();
    final other = await device();
    final (_, joined) = await call('POST', 'v1/orgs/join',
        body: {'code': await _code(call, orgId, boss), 'displayName': 'Sara'}, auth: other);
    final a = await assign(orgId, boss, memberId);

    expect((await call('POST', 'v1/orgs/$orgId/assignments',
            body: {'assigneeId': memberId, 'title': 'x', 'dueDate': '2026-12-12'},
            auth: worker))
        .$1, 403);
    expect((await call('POST', 'v1/orgs/$orgId/assignments/${a['id']}/status',
            body: {'status': 'cancelled'}, auth: worker))
        .$1, 403);
    expect((await setStatus(orgId, a['id'], other, 'submitted', 'x')).$1, 403);
    final (_, sara) = await call('GET', 'v1/orgs/$orgId/assignments', auth: other);
    expect(sara['assignments'], isEmpty);
    expect(joined['me']['name'], 'Sara');

    final outsider = await device();
    expect((await call('GET', 'v1/orgs/$orgId', auth: outsider)).$1, 404);
  });

  test('cancelling tells the member; cancelled tasks cannot be completed', () async {
    final (orgId, boss, worker, memberId) = await org();
    await linkTelegram(orgId, worker, 200);
    final a = await assign(orgId, boss, memberId);
    await call('POST', 'v1/orgs/$orgId/assignments/${a['id']}/status',
        body: {'status': 'cancelled'}, auth: boss);
    expect(telegram.sent.last, (200, '🚫 “Prepare the report” ተሰርዟል።'));
    expect((await setStatus(orgId, a['id'], worker, 'submitted', 'x')).$1, 403);
  });

  test('a member who leaves loses access and their open tasks are cancelled', () async {
    final (orgId, boss, worker, memberId) = await org();
    final a = await assign(orgId, boss, memberId);
    expect((await call('DELETE', 'v1/orgs/$orgId/members/$memberId', auth: worker)).$1, 204);
    expect((await call('GET', 'v1/orgs/$orgId/assignments', auth: worker)).$1, 404);
    final (_, all) = await call('GET', 'v1/orgs/$orgId/assignments', auth: boss);
    expect((all['assignments'] as List).single,
        containsPair('id', a['id']));
    expect((all['assignments'] as List).single['status'], 'cancelled');
  });

  test('org info: admins see the invite code and the roster', () async {
    final (orgId, boss, worker, _) = await org();
    final (_, info) = await call('GET', 'v1/orgs/$orgId', auth: boss);
    expect(info['org']['inviteCode'], isNotNull);
    expect((info['members'] as List).map((m) => m['name']), ['Almaz', 'Abebe']);

    final old = info['org']['inviteCode'];
    final (_, rotated) = await call('POST', 'v1/orgs/$orgId/invite', body: {}, auth: boss);
    expect(rotated['inviteCode'], isNot(old));
    expect((await call('POST', 'v1/orgs/$orgId/invite', body: {}, auth: worker)).$1, 403);
  });

  test('wrong invite codes are rate limited', () async {
    final auth = await device();
    for (var i = 0; i < 3; i++) {
      expect((await call('POST', 'v1/orgs/join',
              body: {'code': 'XXXX-XXX$i', 'displayName': 'x'}, auth: auth))
          .$1, 404);
    }
    expect((await call('POST', 'v1/orgs/join',
            body: {'code': 'XXXX-XXXX', 'displayName': 'x'}, auth: auth))
        .$1, 429);
  });

  test('deleting the org removes it for everyone', () async {
    final (orgId, boss, worker, memberId) = await org();
    await assign(orgId, boss, memberId);
    expect((await call('DELETE', 'v1/orgs/$orgId', auth: worker)).$1, 403);
    expect((await call('DELETE', 'v1/orgs/$orgId', auth: boss)).$1, 204);
    expect((await call('GET', 'v1/orgs/$orgId', auth: worker)).$1, 404);
  });

  test('bad input is rejected', () async {
    final (orgId, boss, _, memberId) = await org();
    Future<int> post(Map<String, Object?> body) async =>
        (await call('POST', 'v1/orgs/$orgId/assignments', body: body, auth: boss)).$1;
    expect(await post({'assigneeId': memberId, 'title': 'x', 'dueDate': '12/12/2026'}), 400);
    expect(await post({'assigneeId': 'nobody', 'title': 'x', 'dueDate': '2026-12-12'}), 400);
    expect(await post({'assigneeId': memberId, 'title': ' ', 'dueDate': '2026-12-12'}), 400);
    expect(await post({'assigneeId': memberId, 'title': 'x', 'dueDate': '2026-12-12', 'dueMinute': 2000}), 400);
  });

  // ---------------------------------------------------------------- sign-in

  test('orgs need a signed-in account', () async {
    final auth = await newDevice();
    final (status, json) = await call('POST', 'v1/orgs',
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
    final (orgId, _, _, memberId) = await org();
    // Abebe is person2@example.com; his new phone signs in.
    final phone = await newDevice();
    await signIn(phone, 'person2@example.com');
    final (status, me) = await call('GET', 'v1/me', auth: phone);
    expect(status, 200);
    expect(me['account']['email'], 'person2@example.com');
    final orgs = me['orgs'] as List;
    expect(orgs.single['org']['id'], orgId);
    expect(orgs.single['me']['id'], memberId);

    // After signing out, this phone can no longer act for him.
    await call('POST', 'v1/auth/logout', body: {}, auth: phone);
    final (after, _) = await call('GET', 'v1/orgs/$orgId', auth: phone);
    expect(after, 401);
  });

  test('the roster shows emails so admins know who is who', () async {
    final (orgId, boss, _, _) = await org();
    final (_, info) = await call('GET', 'v1/orgs/$orgId', auth: boss);
    final emails = [for (final m in info['members'] as List) m['email']];
    expect(emails, containsAll(['person1@example.com', 'person2@example.com']));
  });

  test('deleting the only admin\'s account closes the organization', () async {
    final (orgId, boss, worker, _) = await org();
    final (status, _) = await call('DELETE', 'v1/me', auth: boss);
    expect(status, 204);
    final (gone, _) = await call('GET', 'v1/orgs/$orgId', auth: worker);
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
      'orgId': 't', 'status': 'approved', 'updatedAt': '2026-01-01T00:00:00.000Z'};
    store.assignments['open'] = <String, Object?>{
      'orgId': 't', 'status': 'assigned', 'updatedAt': '2026-01-01T00:00:00.000Z'};
    store.assignments['waiting'] = <String, Object?>{
      'orgId': 't', 'status': 'submitted', 'updatedAt': '2026-01-01T00:00:00.000Z'};
    now = DateTime.utc(2027, 1, 1); // 365 days: still kept
    await r.housekeeping();
    expect(store.assignments.keys, containsAll(['old', 'open', 'waiting']));
    now = DateTime.utc(2027, 2, 10); // > 400 days
    await r.housekeeping();
    // Open tasks and work waiting for review are never pruned.
    expect(store.assignments.keys, ['open', 'waiting']);
  });

  test('a data file from before Trackie Pro is converted', () async {
    final dir = await Directory.systemTemp.createTemp('trackie');
    final file = File('${dir.path}/data.json');
    await file.writeAsString(jsonEncode({
      'teams': {'t': {'name': 'Sales', 'seq': 3}},
      'members': {
        'm1': {'teamId': 't', 'role': 'manager', 'joinedAt': '2026-12-02T00:00:00.000Z'},
        'm2': {'teamId': 't', 'role': 'manager', 'joinedAt': '2026-12-01T00:00:00.000Z'},
        'm3': {'teamId': 't', 'role': 'member', 'joinedAt': '2026-12-03T00:00:00.000Z'},
      },
      'assignments': {
        'a': {'teamId': 't', 'status': 'done', 'note': 'Sent', 'seq': 1,
            'completedAt': '2026-12-01T10:00:00.000Z'},
      },
    }));
    final store = await RelayStore.open(file);
    expect(store.orgs.keys, ['t']);
    final roles = {for (final e in store.members.entries) e.key: (e.value as Map)['role']};
    expect(roles, {'m1': 'admin', 'm2': 'owner', 'm3': 'member'});
    expect((store.members['m1'] as Map)['orgId'], 't');
    final a = store.assignments['a'] as Map;
    expect((a['orgId'], a.containsKey('teamId')), ('t', false));
    expect(a['taskId'], 'a-a');
    expect((store.tasks['a-a'] as Map)['orgId'], 't');
    expect((a['status'], a['report'], a['note']), ('approved', 'Sent', null));
    expect(a['approvedAt'], '2026-12-01T10:00:00.000Z');

    // Saving and loading again changes nothing.
    await store.save();
    final again = await RelayStore.open(file);
    expect({for (final e in again.members.entries) e.key: (e.value as Map)['role']}, roles);
    await dir.delete(recursive: true);
  });
}

Future<String> _code(
    Future<(int, Map<String, dynamic>)> Function(String, String,
            {Map<String, Object?>? body, String? auth})
        call,
    String orgId,
    String boss) async {
  final (_, info) = await call('GET', 'v1/orgs/$orgId', auth: boss);
  return info['org']['inviteCode'] as String;
}
