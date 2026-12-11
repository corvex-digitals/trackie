import 'dart:async';
import 'dart:io';

import 'package:caregiver_relay/relay.dart';

/// Runs the Trackie server (caregiver relay and teams).
///
/// Environment:
///   TELEGRAM_BOT_TOKEN     token from @BotFather (required)
///   TELEGRAM_BOT_USERNAME  the bot's username, without @ (required)
///   PORT                   default 8080
///   DATA_FILE              default relay-data.json
///
/// Email sign-in (needed for teams):
///   SMTP_HOST, SMTP_PORT (default 587), SMTP_USERNAME, SMTP_PASSWORD,
///   SMTP_SSL=1 for implicit TLS (port 465; otherwise STARTTLS),
///   MAIL_FROM (sender address, defaults to SMTP_USERNAME)
///   MAIL_LOG_CODES=1 prints emails instead of sending them (development
///   only: anyone could then sign in as anyone who can read the log)
///
/// Put it behind HTTPS (a reverse proxy or a platform that terminates TLS):
/// the app sends its relay secret in every request.
Future<void> main() async {
  final env = Platform.environment;
  final token = env['TELEGRAM_BOT_TOKEN'];
  final username = env['TELEGRAM_BOT_USERNAME'];
  if (token == null || token.isEmpty || username == null || username.isEmpty) {
    stderr.writeln('Set TELEGRAM_BOT_TOKEN and TELEGRAM_BOT_USERNAME.');
    exitCode = 64;
    return;
  }
  final port = int.tryParse(env['PORT'] ?? '') ?? 8080;
  final store = await RelayStore.open(File(env['DATA_FILE'] ?? 'relay-data.json'));
  final mailer = _mailer(env);
  if (mailer == null) {
    stdout.writeln('Email sign-in is off (no SMTP_HOST): team mode is unavailable.');
  }
  final relay = Relay(store, HttpTelegramApi(token), RelayConfig(botUsername: username),
      mailer: mailer);

  final server = await HttpServer.bind(InternetAddress.anyIPv4, port);
  stdout.writeln('Caregiver relay listening on :$port');
  unawaited(relay.pollTelegram());

  ProcessSignal.sigterm.watch().listen((_) async {
    relay.stopPolling();
    await server.close();
    await store.save();
    exit(0);
  });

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
