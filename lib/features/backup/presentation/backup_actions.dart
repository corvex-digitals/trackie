import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/providers.dart';
import '../../../l10n/app_localizations.dart';
import '../data/backup_service.dart';

/// Asks for a password, builds the encrypted backup and opens the share
/// sheet so the user can save it to Drive, Telegram, Files…
Future<void> createBackup(BuildContext context, WidgetRef ref) async {
  final password = await _askPassword(context, confirm: true);
  if (password == null || !context.mounted) return;
  final l = AppLocalizations.of(context);
  final service = ref.read(backupServiceProvider);

  final bytes = await _withProgress(context, () => service.export(password));
  if (bytes == null || !context.mounted) return;
  final stamp = DateFormat('yyyy-MM-dd').format(DateTime.now());
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/trackie-backup-$stamp.trackie');
  await file.writeAsBytes(bytes, flush: true);
  await SharePlus.instance.share(ShareParams(
    files: [XFile(file.path, mimeType: 'application/octet-stream')],
    subject: l.backupShareSubject,
    title: l.backupShareSubject,
  ));
}

/// Lets the user pick a backup file, checks the password, confirms, and
/// replaces the data on the phone.
Future<void> restoreBackup(BuildContext context, WidgetRef ref) async {
  final l = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final picked = await FilePicker.pickFile(dialogTitle: l.backupRestore);
  if (picked == null || !context.mounted) return;
  final Uint8List bytes = await picked.readAsBytes();
  if (!context.mounted) return;
  final password = await _askPassword(context, confirm: false);
  if (password == null || !context.mounted) return;
  final service = ref.read(backupServiceProvider);

  try {
    final summary =
        await _withProgress(context, () => service.inspect(bytes, password));
    if (summary == null || !context.mounted) return;
    final locale = Localizations.localeOf(context).languageCode;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.backupRestore),
        content: Text(l.backupRestoreConfirm(
            DateFormat.yMMMd(locale).format(summary.exportedAt.toLocal()),
            summary.tasks)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l.cancel)),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l.backupReplace)),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await _withProgress(context, () => service.restore(bytes, password));
    messenger.showSnackBar(SnackBar(content: Text(l.backupRestored)));
  } on BackupException catch (e) {
    messenger.showSnackBar(SnackBar(
      content: Text(switch (e.error) {
        BackupError.notABackup => l.backupErrorNotBackup,
        BackupError.wrongPassword => l.backupErrorPassword,
        BackupError.tooNew => l.backupErrorTooNew,
      }),
    ));
  }
}

/// Runs [work] behind a modal progress dialog (key derivation takes a
/// second or two on slower phones).
Future<T?> _withProgress<T>(BuildContext context, Future<T> Function() work) async {
  final l = AppLocalizations.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(children: [
          const CircularProgressIndicator(),
          const SizedBox(width: 20),
          Text(l.backupWorking),
        ]),
      ),
    ),
  );
  try {
    return await work();
  } finally {
    navigator.pop();
  }
}

Future<String?> _askPassword(BuildContext context, {required bool confirm}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _PasswordDialog(confirm: confirm),
    );

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.confirm});
  final bool confirm;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _repeat = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _password.dispose();
    _repeat.dispose();
    super.dispose();
  }

  void _submit() {
    if (_form.currentState!.validate()) Navigator.pop(context, _password.text);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.confirm ? l.backupCreate : l.backupRestore),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.confirm) ...[
              Text(l.backupPasswordWarning),
              const SizedBox(height: 12),
            ],
            TextFormField(
              key: const ValueKey('backup-password'),
              controller: _password,
              autofocus: true,
              obscureText: _obscure,
              decoration: InputDecoration(
                labelText: l.backupPassword,
                suffixIcon: IconButton(
                  icon: Icon(_obscure
                      ? Icons.visibility_rounded
                      : Icons.visibility_off_rounded),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
              validator: (v) => widget.confirm && (v ?? '').length < 6
                  ? l.backupPasswordShort
                  : (v ?? '').isEmpty
                      ? l.backupPasswordShort
                      : null,
              onFieldSubmitted: widget.confirm ? null : (_) => _submit(),
            ),
            if (widget.confirm) ...[
              const SizedBox(height: 10),
              TextFormField(
                key: const ValueKey('backup-password-repeat'),
                controller: _repeat,
                obscureText: _obscure,
                decoration: InputDecoration(labelText: l.backupPasswordRepeat),
                validator: (v) =>
                    v != _password.text ? l.backupPasswordMismatch : null,
                onFieldSubmitted: (_) => _submit(),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        FilledButton(onPressed: _submit, child: Text(l.backupContinue)),
      ],
    );
  }
}
