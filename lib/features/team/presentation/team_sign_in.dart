import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/ui/privacy_link.dart';
import '../../../app/ui/widgets.dart';
import '../../../core/server/trackie_server.dart';
import '../../../l10n/app_localizations.dart';

/// Email sign-in for team mode: enter the address, then the emailed code.
class TeamSignIn extends ConsumerStatefulWidget {
  const TeamSignIn({super.key, required this.header});

  /// Shown above the form (the team-mode explanation).
  final Widget header;

  @override
  ConsumerState<TeamSignIn> createState() => _TeamSignInState();
}

class _TeamSignInState extends ConsumerState<TeamSignIn> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  String? _sentTo;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  static final _emailShape = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  String _message(AppLocalizations l, RelayException e) => switch (e.code) {
        'bad_email' => l.teamBadEmail,
        'wrong_code' => l.teamWrongCode,
        'code_expired' => l.teamCodeExpired,
        'rate_limited' => l.teamTooManyCodes,
        _ => l.teamOffline,
      };

  Future<void> _send() async {
    final l = AppLocalizations.of(context);
    final email = _email.text.trim();
    if (!_emailShape.hasMatch(email)) {
      setState(() => _error = l.teamBadEmail);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(teamServiceProvider).requestCode(email);
      _code.clear();
      setState(() => _sentTo = email);
    } on RelayException catch (e) {
      setState(() => _error = _message(l, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    final l = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(teamServiceProvider).verifyCode(_sentTo!, _code.text);
    } on RelayException catch (e) {
      if (mounted) setState(() => _error = _message(l, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sent = _sentTo != null;
    final codeReady = _code.text.replaceAll(RegExp(r'\D'), '').length == 6;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      children: [
        widget.header,
        const SizedBox(height: 16),
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.teamSignInTitle, style: theme.textTheme.titleMedium),
              const SizedBox(height: 6),
              Text(sent ? l.teamCodeSent(_sentTo!) : l.teamSignInBody,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: scheme.onSurfaceVariant)),
              const SizedBox(height: 16),
              if (!sent)
                TextField(
                  key: const Key('team-email'),
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  autocorrect: false,
                  textInputAction: TextInputAction.send,
                  decoration: InputDecoration(labelText: l.teamEmail),
                  onSubmitted: (_) => _busy ? null : _send(),
                )
              else
                TextField(
                  key: const Key('team-login-code'),
                  controller: _code,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  style: theme.textTheme.headlineSmall
                      ?.copyWith(letterSpacing: 8),
                  decoration: InputDecoration(labelText: l.teamLoginCode),
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => codeReady && !_busy ? _verify() : null,
                ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: scheme.error)),
              ],
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('team-sign-in-button'),
                onPressed: _busy || (sent && !codeReady)
                    ? null
                    : (sent ? _verify : _send),
                child: _busy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(sent ? l.teamVerify : l.teamSendCode),
              ),
              if (sent)
                Wrap(alignment: WrapAlignment.spaceBetween, children: [
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => setState(() {
                              _sentTo = null;
                              _error = null;
                            }),
                    child: Text(l.teamChangeEmail),
                  ),
                  TextButton(
                    onPressed: _busy ? null : _send,
                    child: Text(l.teamResend),
                  ),
                ]),
              PrivacyNotice(l.teamPrivacyNotice),
            ],
          ),
        ),
      ],
    );
  }
}
