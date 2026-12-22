import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:caregiver_relay/relay.dart';

/// Runs the Trackie server (caregiver relay and teams).
///
/// Environment:
///   TELEGRAM_BOT_TOKEN     token from @BotFather (without it, caregiver
///                          alerts and Telegram updates are off)
///   TELEGRAM_BOT_USERNAME  the bot's username, without @
///   PORT                   default 8080
///   DATA_FILE              default relay-data.json
///   PHOTO_DIR              where proof photos are kept, default photos
///                          (beside DATA_FILE in Docker: /data/photos)
///
/// Email sign-in (needed for teams):
///   SMTP_HOST, SMTP_PORT (default 587), SMTP_USERNAME, SMTP_PASSWORD,
///   SMTP_SSL=1 for implicit TLS (port 465; otherwise STARTTLS),
///   MAIL_FROM (sender address, defaults to SMTP_USERNAME)
///   MAIL_LOG_CODES=1 prints emails instead of sending them (development
///   only: anyone could then sign in as anyone who can read the log)
///
/// Web console for admins, served at /console:
///   CONSOLE_DIR            default web/console
///
/// Privacy policy, served at /privacy:
///   PRIVACY_EFFECTIVE_DATE e.g. "1 January 2027" (default: file's date)
///   PRIVACY_FILE           default web/privacy.html
///
/// Put it behind HTTPS (a reverse proxy or a platform that terminates TLS):
/// the app sends its relay secret in every request. Behind a proxy, set
///   TRUST_PROXY=1          rate limits use the client address the proxy
///                          adds to X-Forwarded-For (deploy/ does this)
Future<void> main() async {
  final env = Platform.environment;
  final token = env['TELEGRAM_BOT_TOKEN'] ?? '';
  var username = env['TELEGRAM_BOT_USERNAME'] ?? '';
  final telegram = token.isNotEmpty;
  if (!telegram) {
    // Fine for trying the server out; caregiver alerts and Telegram updates
    // need the bot.
    stdout.writeln('WARNING: no TELEGRAM_BOT_TOKEN: caregiver alerts and Telegram '
        'updates are off.');
    username = username.isEmpty ? 'TrackieBot' : username;
  } else if (username.isEmpty) {
    stderr.writeln('Set TELEGRAM_BOT_USERNAME too.');
    exitCode = 64;
    return;
  }
  final port = int.tryParse(env['PORT'] ?? '') ?? 8080;
  final store = await RelayStore.open(File(env['DATA_FILE'] ?? 'relay-data.json'));
  final mailer = _mailer(env);
  if (mailer == null) {
    stdout.writeln('Email sign-in is off (no SMTP_HOST): team mode is unavailable.');
  }
  final relay = Relay(
      store,
      telegram ? HttpTelegramApi(token) : const _NoTelegram(),
      RelayConfig(
          botUsername: username,
          privacyPolicyHtml: await _privacyPolicy(env),
          consoleFiles: await _console(env),
          trustProxy: env['TRUST_PROXY'] == '1'),
      mailer: mailer,
      photos: DirectoryPhotoStore(Directory(env['PHOTO_DIR'] ?? 'photos')));

  final server = await HttpServer.bind(InternetAddress.anyIPv4, port);
  stdout.writeln('Caregiver relay listening on :$port');
  if (telegram) unawaited(relay.pollTelegram());
  await relay.housekeeping();
  final housekeepingTimer = Timer.periodic(const Duration(hours: 24), (_) async {
    try {
      await relay.housekeeping();
    } catch (e, st) {
      stderr.writeln('Housekeeping failed: $e\n$st');
    }
  });

  var shuttingDown = false;
  Future<void> shutdown(ProcessSignal signal) async {
    if (shuttingDown) return;
    shuttingDown = true;
    housekeepingTimer.cancel();
    relay.stopPolling();
    await server.close();
    await store.save();
    exit(0);
  }

  ProcessSignal.sigterm.watch().listen(shutdown);
  ProcessSignal.sigint.watch().listen(shutdown);

  await for (final request in server) {
    unawaited(relay.handle(request));
  }
}

Mailer? _mailer(Map<String, String> env) {
  final host = env['SMTP_HOST'];
  if (host != null && host.isNotEmpty) {
    final user = env['SMTP_USERNAME'];
    final from = env['MAIL_FROM'] ?? user;
    if (from == null || from.isEmpty) {
      stderr.writeln('Set MAIL_FROM (or SMTP_USERNAME) for the sender address.');
      exit(64);
    }
    return SmtpMailer(
      host: host,
      port: int.tryParse(env['SMTP_PORT'] ?? '') ?? 587,
      ssl: env['SMTP_SSL'] == '1',
      username: user,
      password: env['SMTP_PASSWORD'],
      from: from,
    );
  }
  if (env['MAIL_LOG_CODES'] == '1') {
    stdout.writeln('WARNING: MAIL_LOG_CODES=1, sign-in codes go to the log.');
    return LogMailer();
  }
  return null;
}

/// The web console's files, read once at start.
Future<Map<String, StaticFile>> _console(Map<String, String> env) async {
  final dir = Directory(env['CONSOLE_DIR'] ?? 'web/console');
  if (!await dir.exists()) {
    stderr.writeln('No console at ${dir.path}: /console will be 404.');
    return const {};
  }
  return {
    await for (final entry in dir.list())
      if (entry is File && StaticFile.typeFor(entry.path) != null)
        entry.uri.pathSegments.last:
            StaticFile(StaticFile.typeFor(entry.path)!, await entry.readAsBytes()),
  };
}

/// The policy page with its effective date filled in.
Future<String?> _privacyPolicy(Map<String, String> env) async {
  final file = File(env['PRIVACY_FILE'] ?? 'web/privacy.html');
  if (!await file.exists()) {
    stderr.writeln('No privacy policy at ${file.path}: /privacy will be 404.');
    return null;
  }
  final modified = await file.lastModified();
  const months = ['January', 'February', 'March', 'April', 'May', 'June', 'July',
      'August', 'September', 'October', 'November', 'December'];
  String escape(String v) => const HtmlEscape().convert(v);
  return (await file.readAsString())
      .replaceAll('{{EFFECTIVE_DATE}}', escape(env['PRIVACY_EFFECTIVE_DATE'] ??
          '${modified.day} ${months[modified.month - 1]} ${modified.year}'));
}

/// Telegram switched off: messages are dropped.
class _NoTelegram implements TelegramApi {
  const _NoTelegram();

  @override
  Future<List<TelegramMessage>> getUpdates(int offset) async => const [];

  @override
  Future<void> sendMessage(int chatId, String text) async {}
}
