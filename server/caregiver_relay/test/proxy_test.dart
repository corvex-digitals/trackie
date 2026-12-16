import 'dart:io';

import 'package:caregiver_relay/relay.dart';
import 'package:test/test.dart';

class _NoTelegram implements TelegramApi {
  @override
  Future<List<TelegramMessage>> getUpdates(int offset) async => const [];

  @override
  Future<void> sendMessage(int chatId, String text) async {}
}

void main() {
  late HttpServer server;
  late HttpClient client;

  Future<void> start({required bool trustProxy}) async {
    final relay = Relay(
        await RelayStore.open(null),
        _NoTelegram(),
        RelayConfig(
            botUsername: 'TrackieBot',
            maxRegistrationsPerIpPerHour: 2,
            trustProxy: trustProxy));
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen(relay.handle);
    client = HttpClient();
  }

  tearDown(() async {
    client.close(force: true);
    await server.close(force: true);
  });

  /// Registers a device as if the proxy had seen [clientIp].
  Future<int> register(String clientIp) async {
    final request = await client.postUrl(
        Uri.parse('http://127.0.0.1:${server.port}/v1/devices'));
    // A client's own (forged) entry first, then the one the proxy adds.
    request.headers.add('x-forwarded-for', '6.6.6.6, $clientIp');
    final response = await request.close();
    await response.drain<void>();
    return response.statusCode;
  }

  test('behind a proxy, each client has its own rate limit', () async {
    await start(trustProxy: true);
    expect([await register('1.1.1.1'), await register('1.1.1.1')], [200, 200]);
    expect(await register('1.1.1.1'), 429);
    expect(await register('2.2.2.2'), 200); // someone else is not blocked
  });

  test('without TRUST_PROXY the header is ignored', () async {
    await start(trustProxy: false);
    expect([await register('1.1.1.1'), await register('2.2.2.2')], [200, 200]);
    // A forged header does not get around the limit.
    expect(await register('3.3.3.3'), 429);
  });
}
