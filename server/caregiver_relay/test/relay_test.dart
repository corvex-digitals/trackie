import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:caregiver_relay/relay.dart';
import 'package:test/test.dart';

class FakeTelegram implements TelegramApi {
  final sent = <(int, String)>[];
  bool failing = false;

  @override
  Future<List<TelegramMessage>> getUpdates(int offset) async => const [];

  @override
  Future<void> sendMessage(int chatId, String text) async {
    if (failing) throw const SocketException('down');
    sent.add((chatId, text));
  }
}

void main() {
  late HttpServer server;
  late Relay relay;
  late FakeTelegram telegram;
  late HttpClient client;
  late Uri base;

  setUp(() async {
    telegram = FakeTelegram();
    relay = Relay(await RelayStore.open(null), telegram,
        const RelayConfig(botUsername: 'TrackieBot', maxRegistrationsPerIpPerHour: 3));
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

  Future<String> register() async {
    final (status, json) = await call('POST', 'v1/devices', body: {});
    expect(status, 200);
    return '${json['deviceId']}.${json['secret']}';
  }

  test('pairing via the bot, then alerts reach the caregiver once', () async {
    final auth = await register();
    final (_, contact) =
        await call('POST', 'v1/contacts', body: {'name': 'Abebe'}, auth: auth);
    final link = contact['link'] as String;
    expect(link, startsWith('https://t.me/TrackieBot?start='));
    final code = Uri.parse(link).queryParameters['start']!;

    var (_, status) = await call('GET', 'v1/contacts/${contact['contactId']}', auth: auth);
    expect(status['linked'], isFalse);

    await relay.onTelegramMessage(TelegramMessage(1, 555, '/start $code'));
    expect(telegram.sent.last.$1, 555);
    expect(telegram.sent.last.$2, contains('Abebe'));
    (_, status) = await call('GET', 'v1/contacts/${contact['contactId']}', auth: auth);
    expect(status['linked'], isTrue);

    // The code is single-use.
    await relay.onTelegramMessage(TelegramMessage(2, 777, '/start $code'));
    expect(telegram.sent.last.$2, Messages.badCode);

    final alert = {
      'alertId': 'a-1',
      'userName': 'Almaz',
      'taskTitle': 'Blood pressure pill',
      'time': '08:00',
      'language': 'en',
    };
    final (s1, r1) = await call('POST', 'v1/alerts', body: alert, auth: auth);
    expect(s1, 200);
    expect(r1['delivered'], 1);
    expect(telegram.sent.last,
        (555, '⚠️ Almaz missed “Blood pressure pill” (08:00).'));

    final before = telegram.sent.length;
    final (s2, r2) = await call('POST', 'v1/alerts', body: alert, auth: auth);
    expect(s2, 200);
    expect(r2['duplicate'], isTrue);
    expect(telegram.sent.length, before);
  });

  test('Amharic alerts', () {
    expect(
      Messages.missed(language: 'am', userName: 'አልማዝ', taskTitle: 'መድኃኒት', time: 'ጠዋት 2:00'),
      '⚠️ አልማዝ “መድኃኒት” (ጠዋት 2:00) አላከናወኑም።',
    );
  });

  test('requests need valid credentials and stay within their device', () async {
    expect((await call('POST', 'v1/contacts', body: {'name': 'x'})).$1, 401);
    final auth = await register();
    final wrong = '${auth.split('.').first}.nottherightsecret';
    expect((await call('POST', 'v1/contacts', body: {'name': 'x'}, auth: wrong)).$1, 401);

    final (_, contact) =
        await call('POST', 'v1/contacts', body: {'name': 'x'}, auth: auth);
    final other = await register();
    expect((await call('GET', 'v1/contacts/${contact['contactId']}', auth: other)).$1, 404);
  });

  test('removing a linked caregiver tells them', () async {
    final auth = await register();
    final (_, contact) =
        await call('POST', 'v1/contacts', body: {'name': 'Sara'}, auth: auth);
    final code = Uri.parse(contact['link'] as String).queryParameters['start']!;
    await relay.onTelegramMessage(TelegramMessage(1, 42, '/start $code'));

    final (status, _) =
        await call('DELETE', 'v1/contacts/${contact['contactId']}', auth: auth);
    expect(status, 204);
    expect(telegram.sent.last, (42, Messages.removed));
  });

  test('/stop unlinks the chat', () async {
    final auth = await register();
    final (_, contact) =
        await call('POST', 'v1/contacts', body: {'name': 'Sara'}, auth: auth);
    final code = Uri.parse(contact['link'] as String).queryParameters['start']!;
    await relay.onTelegramMessage(TelegramMessage(1, 42, '/start $code'));
    await relay.onTelegramMessage(TelegramMessage(2, 42, '/stop'));
    expect((await call('GET', 'v1/contacts/${contact['contactId']}', auth: auth)).$1, 404);
  });

  test('alerts are refused while Telegram is down, so the phone retries', () async {
    final auth = await register();
    final (_, contact) =
        await call('POST', 'v1/contacts', body: {'name': 'Sara'}, auth: auth);
    final code = Uri.parse(contact['link'] as String).queryParameters['start']!;
    await relay.onTelegramMessage(TelegramMessage(1, 42, '/start $code'));

    telegram.failing = true;
    final alert = {'alertId': 'a-9', 'userName': '', 'taskTitle': 'Pill', 'time': '', 'language': 'en'};
    expect((await call('POST', 'v1/alerts', body: alert, auth: auth)).$1, 502);
    telegram.failing = false;
    expect((await call('POST', 'v1/alerts', body: alert, auth: auth)).$1, 200);
    expect(telegram.sent.last.$2, '⚠️ The person you care for missed “Pill”.');
  });

  test('device registration is rate limited per address', () async {
    for (var i = 0; i < 3; i++) {
      await register();
    }
    expect((await call('POST', 'v1/devices', body: {})).$1, 429);
  });

  test('housekeeping clears expired rate-limit entries', () async {
    var now = DateTime.utc(2026, 12, 1, 12);
    final timedRelay = Relay(
      await RelayStore.open(null),
      telegram,
      const RelayConfig(botUsername: 'TrackieBot', maxRegistrationsPerIpPerHour: 1),
      clock: () => now,
    );
    final timedServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    timedServer.listen(timedRelay.handle);
    addTearDown(() => timedServer.close(force: true));
    final timedBase = Uri.parse('http://127.0.0.1:${timedServer.port}/');

    Future<int> tryRegister() async {
      final req = await client.openUrl('POST', timedBase.resolve('v1/devices'));
      req.headers.contentType = ContentType.json;
      req.write('{}');
      final res = await req.close();
      await res.drain<void>();
      return res.statusCode;
    }

    expect(await tryRegister(), 200);
    expect(await tryRegister(), 429);
    now = now.add(const Duration(hours: 2));
    await timedRelay.housekeeping();
    expect(await tryRegister(), 200);
  });

  test('state survives a restart', () async {
    final dir = await Directory.systemTemp.createTemp('relay');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/data.json');
    final store = await RelayStore.open(file);
    store.devices['d'] = {'secretHash': 'h', 'createdAt': '2026-01-01T00:00:00Z'};
    store.telegramOffset = 7;
    await store.save();
    final reopened = await RelayStore.open(file);
    expect(reopened.devices.keys, ['d']);
    expect(reopened.telegramOffset, 7);
  });
}
