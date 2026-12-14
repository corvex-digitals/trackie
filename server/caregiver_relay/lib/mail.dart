import 'dart:io';

import 'package:mailer/mailer.dart' as m;
import 'package:mailer/smtp_server.dart' as m;

/// Sends the sign-in emails.
abstract interface class Mailer {
  Future<void> send({required String to, required String subject, required String text});
}

/// Any SMTP provider: company mail, Gmail (app password), Amazon SES,
/// Brevo, Mailgun…
class SmtpMailer implements Mailer {
  SmtpMailer({
    required String host,
    required this.from,
    this.fromName = 'Trackie',
    int port = 587,
    bool ssl = false,
    String? username,
    String? password,
  }) : _server = m.SmtpServer(host,
            port: port, ssl: ssl, username: username, password: password);

  final m.SmtpServer _server;
  final String from;
  final String fromName;

  @override
  Future<void> send(
      {required String to, required String subject, required String text}) async {
    final message = m.Message()
      ..from = m.Address(from, fromName)
      ..recipients.add(to)
      ..subject = subject
      ..text = text;
    await m.send(message, _server, timeout: const Duration(seconds: 20));
  }
}

/// Development only: prints the email instead of sending it.
class LogMailer implements Mailer {
  @override
  Future<void> send(
      {required String to, required String subject, required String text}) async {
    stdout.writeln('--- email to $to: $subject\n$text\n---');
  }
}
