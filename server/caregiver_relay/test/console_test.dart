import 'dart:convert';
import 'dart:io';

import 'package:caregiver_relay/relay.dart';
import 'package:test/test.dart';

class _NoTelegram implements TelegramApi {
  @override
  Future<List<TelegramMessage>> getUpdates(int offset) async => const [];

  @override
  Future<void> sendMessage(int chatId, String text) async {}
}

/// The web console's files, as bin/server.dart loads them.
Map<String, StaticFile> consoleFiles() => {
      for (final f in Directory('web/console').listSync().whereType<File>())
        if (StaticFile.typeFor(f.path) != null)
          f.uri.pathSegments.last: StaticFile(StaticFile.typeFor(f.path)!, f.readAsBytesSync()),
    };

void main() {
  late HttpServer server;
  late HttpClient client;
  late Uri base;

  setUp(() async {
    final relay = Relay(await RelayStore.open(null), _NoTelegram(),
        RelayConfig(botUsername: 'TrackieBot', consoleFiles: consoleFiles()));
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen(relay.handle);
    client = HttpClient();
    base = Uri.parse('http://127.0.0.1:${server.port}/');
  });

  tearDown(() async {
    client.close(force: true);
    await server.close(force: true);
  });

  Future<(HttpClientResponse, String)> get(String path) async {
    final response = await (await client.getUrl(base.resolve(path))).close();
    return (response, await response.transform(utf8.decoder).join());
  }

  test('the console page is served with a strict policy', () async {
    for (final path in ['console', 'console/']) {
      final (r, body) = await get(path);
      expect(r.statusCode, 200, reason: path);
      expect(r.headers.contentType!.mimeType, 'text/html');
      expect(body, contains('/console/app.js'));
      final csp = r.headers.value('content-security-policy')!;
      expect(csp, contains("default-src 'self'"));
      expect(csp, contains("frame-ancestors 'none'"));
      expect(csp, isNot(contains("script-src 'unsafe-inline'")));
      expect(r.headers.value('x-frame-options'), 'DENY');
    }
  });

  test('every file the page loads exists', () async {
    final (_, page) = await get('console');
    final refs = RegExp(r'''(?:src|href)="(/console/[^"]+)"''')
        .allMatches(page)
        .map((m) => m[1]!)
        .toSet();
    expect(refs, containsAll(['/console/app.js', '/console/app.css', '/console/icon.svg']));
    for (final ref in refs) {
      final (r, _) = await get(ref.substring(1));
      expect(r.statusCode, 200, reason: ref);
    }
    final (js, _) = await get('console/app.js');
    expect(js.headers.contentType!.mimeType, 'text/javascript');
  });

  test('unknown files are 404, and nothing outside the console is served', () async {
    expect((await get('console/nope.js')).$1.statusCode, 404);
    expect((await get('console/../bin/server.dart')).$1.statusCode, 404);
    expect((await get('console/%2E%2E/pubspec.yaml')).$1.statusCode, 404);
  });

  test('the console draws with DOM methods, never innerHTML', () {
    // People's names and reports go into the page; markup from them must
    // never be parsed.
    final js = File('web/console/app.js').readAsStringSync();
    expect(js, isNot(contains('innerHTML')));
    expect(js, isNot(contains('outerHTML')));
    expect(js, isNot(contains('insertAdjacentHTML')));
    expect(js, isNot(contains('document.write')));
  });
}
