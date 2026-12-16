import 'package:flutter/material.dart';

import '../../../core/database/app_database.dart';
import '../../../core/server/trackie_server.dart';
import '../../../l10n/app_localizations.dart';
import '../data/team_service.dart';

/// Shared bits of the team screens.

/// Runs a server action; shows a friendly message and returns null when it
/// fails.
/// [joining]: a 404 or 429 means a wrong invite code.
Future<T?> runTeamAction<T>(BuildContext context, Future<T> Function() action,
    {bool joining = false}) async {
  final messenger = ScaffoldMessenger.of(context);
  final l = AppLocalizations.of(context);
  try {
    return await action();
  } on RelayException catch (e) {
    messenger.showSnackBar(
        SnackBar(content: Text(teamErrorText(l, e, joining: joining))));
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(l.teamOffline)));
  }
  return null;
}

String teamErrorText(AppLocalizations l, RelayException e, {bool joining = false}) =>
    switch (e.status) {
      404 || 429 when joining => l.teamBadCode,
      403 => l.teamNotAllowed,
      404 || 409 => l.teamChanged,
      _ => l.teamOffline,
    };

/// Text, colour and icon for an assignment's status.
(String, Color, IconData) statusLook(
    BuildContext context, AssignmentStatus status, {bool overdue = false}) {
  final l = AppLocalizations.of(context);
  final scheme = Theme.of(context).colorScheme;
  return switch (status) {
    AssignmentStatus.approved =>
      (l.teamStatusApproved, scheme.secondary, Icons.verified_rounded),
    AssignmentStatus.submitted =>
      (l.teamStatusSubmitted, scheme.tertiary, Icons.hourglass_top_rounded),
    AssignmentStatus.returned =>
      (l.teamStatusReturned, scheme.error, Icons.replay_rounded),
    AssignmentStatus.declined =>
      (l.teamStatusDeclined, scheme.error, Icons.block_rounded),
    AssignmentStatus.cancelled =>
      (l.teamStatusCancelled, scheme.outline, Icons.cancel_outlined),
    _ when overdue => (l.teamOverdue, scheme.error, Icons.schedule_rounded),
    AssignmentStatus.inProgress =>
      (l.teamStatusInProgress, scheme.primary, Icons.timelapse_rounded),
    _ => (l.teamStatusAssigned, scheme.primary, Icons.radio_button_unchecked),
  };
}

Future<bool> confirmTeamAction(
    BuildContext context, String message, String action) async {
  final l = AppLocalizations.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      content: Text(message),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel)),
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error),
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Asks for a note. Null when dismissed; '' when left empty (only possible
/// when not [required]).
Future<String?> askTeamNote(
  BuildContext context, {
  required String title,
  required String action,
  required String hint,
  bool required = false,
  String? initial,
}) async {
  final note = await showDialog<String>(
    context: context,
    builder: (_) => _NoteDialog(
        title: title, action: action, hint: hint, required: required, initial: initial),
  );
  return note;
}

class _NoteDialog extends StatefulWidget {
  const _NoteDialog({
    required this.title,
    required this.action,
    required this.hint,
    required this.required,
    this.initial,
  });

  final String title;
  final String action;
  final String hint;
  final bool required;
  final String? initial;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final ok = !widget.required || _controller.text.trim().isNotEmpty;
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: const Key('team-note-field'),
        controller: _controller,
        autofocus: true,
        maxLines: 5,
        minLines: widget.required ? 3 : 1,
        maxLength: 1000,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: widget.hint),
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        FilledButton(
          key: const Key('team-note-send'),
          onPressed:
              ok ? () => Navigator.pop(context, _controller.text.trim()) : null,
          child: Text(widget.action),
        ),
      ],
    );
  }
}

/// Member: asks for the report and hands the work in.
Future<void> submitWithReport(
    BuildContext context, TeamService service, AssignmentRow a) async {
  final l = AppLocalizations.of(context);
  final report = await askTeamNote(context,
      title: a.title,
      action: l.teamSubmit,
      hint: l.teamReportHint,
      required: true,
      initial: a.report);
  if (report == null || report.isEmpty || !context.mounted) return;
  await runTeamAction(context, () => service.submit(a.id, report));
}

/// Admin: approves, with an optional comment.
Future<void> approveWork(
    BuildContext context, TeamService service, AssignmentRow a) async {
  final l = AppLocalizations.of(context);
  final note = await askTeamNote(context,
      title: a.title, action: l.teamApprove, hint: l.teamApproveHint);
  if (note == null || !context.mounted) return;
  await runTeamAction(
      context, () => service.review(a.id, approve: true, note: note));
}

/// Admin: sends the work back with what to fix.
Future<void> sendBackWork(
    BuildContext context, TeamService service, AssignmentRow a) async {
  final l = AppLocalizations.of(context);
  final note = await askTeamNote(context,
      title: a.title,
      action: l.teamSendBack,
      hint: l.teamSendBackHint,
      required: true);
  if (note == null || note.isEmpty || !context.mounted) return;
  await runTeamAction(
      context, () => service.review(a.id, approve: false, note: note));
}
