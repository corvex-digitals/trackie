import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/providers.dart';
import '../../../app/ui/widgets.dart';
import '../../../core/database/app_database.dart';
import '../../../core/utils/date_display.dart';
import '../../../core/utils/local_date.dart';
import '../../../l10n/app_localizations.dart';
import '../data/team_service.dart';
import 'team_ui.dart';

/// One team task in full: details, the admin's review, the checklist, proof
/// photos, and what this person may do next. The assignee works on it here;
/// an admin reviews it.
class AssignmentSheet extends ConsumerStatefulWidget {
  const AssignmentSheet({super.key, required this.assignmentId, this.askReport = false});

  final String assignmentId;

  /// Opens the report dialog at once (the task was just marked done).
  final bool askReport;

  static Future<void> show(BuildContext context, String assignmentId,
          {bool askReport = false}) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        useSafeArea: true,
        builder: (_) => AssignmentSheet(
            assignmentId: assignmentId, askReport: askReport),
      );

  @override
  ConsumerState<AssignmentSheet> createState() => _AssignmentSheetState();
}

class _AssignmentSheetState extends ConsumerState<AssignmentSheet> {
  late final Stream<AssignmentRow?> _stream =
      ref.read(teamServiceProvider).watchAssignment(widget.assignmentId);
  bool _busy = false;
  bool _askedReport = false;

  Future<void> _do(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AssignmentRow?>(
      stream: _stream,
      builder: (context, snapshot) {
        final a = snapshot.data;
        if (a == null) {
          return const SizedBox(
              height: 160, child: Center(child: CircularProgressIndicator()));
        }
        final team = ref.watch(teamProvider).value;
        final mine = team != null && a.assigneeId == team.memberId;
        if (widget.askReport && !_askedReport && mine && a.state.isOpen) {
          _askedReport = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _do(() => submitWithReport(context, ref.read(teamServiceProvider), a));
          });
        }
        return _body(context, a, mine: mine, admin: team?.isAdmin ?? false);
      },
    );
  }

  Widget _body(BuildContext context, AssignmentRow a,
      {required bool mine, required bool admin}) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final service = ref.read(teamServiceProvider);
    final ethiopian =
        ref.watch(userProvider).value?.calendarType == 'ethiopian';
    final state = a.state;
    final (statusText, statusColor, statusIcon) = statusLook(context, state);
    final checklist = a.checklistItems;
    final photos = a.photoRefs;
    final canWork = mine && state.isOpen;

    final when = [
      formatShortDate(context, LocalDate.parse(a.dueDate), ethiopian: ethiopian),
      a.dueMinute == null ? l.teamAnyTime : formatMinuteOfDay(context, a.dueMinute!),
    ].join(' · ');

    final actions = <Widget>[
      if (mine && state.isOpen) ...[
        TextButton(
          onPressed: _busy
              ? null
              : () => _do(() async {
                    final note = await askTeamNote(context,
                        title: l.teamDecline,
                        action: l.teamDecline,
                        hint: l.teamNoteHint);
                    if (note == null || !context.mounted) return;
                    await runTeamAction(
                        context, () => service.decline(a.id, note: note));
                  }),
          child: Text(l.teamDecline),
        ),
        FilledButton.icon(
          key: const Key('assignment-submit'),
          onPressed:
              _busy ? null : () => _do(() => submitWithReport(context, service, a)),
          icon: const Icon(Icons.send_rounded, size: 18),
          label: Text(l.teamSubmit),
        ),
      ],
      if (mine && state == AssignmentStatus.submitted)
        TextButton(
          onPressed: _busy
              ? null
              : () => _do(() => runTeamAction(context, () => service.withdraw(a.id))),
          child: Text(l.teamWithdraw),
        ),
      if (mine && state == AssignmentStatus.declined)
        TextButton(
          onPressed: _busy
              ? null
              : () => _do(() => runTeamAction(context, () => service.undoDecline(a.id))),
          child: Text(l.teamUndoDecline),
        ),
      if (admin && (state == AssignmentStatus.submitted || state == AssignmentStatus.approved))
        TextButton(
          key: const Key('assignment-send-back'),
          onPressed:
              _busy ? null : () => _do(() => sendBackWork(context, service, a)),
          child: Text(l.teamSendBack),
        ),
      if (admin && state == AssignmentStatus.submitted)
        FilledButton.icon(
          key: const Key('assignment-approve'),
          onPressed: _busy ? null : () => _do(() => approveWork(context, service, a)),
          icon: const Icon(Icons.verified_rounded, size: 18),
          label: Text(l.teamApprove),
        ),
      if (admin && !state.isClosed)
        TextButton(
          style: TextButton.styleFrom(foregroundColor: scheme.error),
          onPressed: _busy
              ? null
              : () => _do(() async {
                    final ok = await confirmTeamAction(
                        context, a.title, l.teamCancelTask);
                    if (!ok || !context.mounted) return;
                    await runTeamAction(context,
                        () => service.setAdminStatus(a.id, AssignmentStatus.cancelled));
                  }),
          child: Text(l.teamCancelTask),
        ),
      if (admin && (state == AssignmentStatus.cancelled || state == AssignmentStatus.declined))
        TextButton(
          onPressed: _busy
              ? null
              : () => _do(() => runTeamAction(context,
                  () => service.setAdminStatus(a.id, AssignmentStatus.assigned))),
          child: Text(l.teamReopen),
        ),
    ];

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text(a.title, style: theme.textTheme.titleLarge)),
            if (a.priority == 'high')
              Padding(
                padding: const EdgeInsets.only(left: 8, top: 4),
                child: Icon(Icons.flag_rounded, size: 20, color: scheme.error),
              ),
          ]),
          const SizedBox(height: 4),
          Text(mine ? l.teamFrom(a.creatorName) : l.teamTo(a.assigneeName),
              style: theme.textTheme.bodySmall),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            Pill(label: statusText, icon: statusIcon, color: statusColor),
            Pill(label: when, icon: Icons.event_rounded),
            if (a.needsReport && state.isOpen)
              Pill(
                  label: l.teamNeedsReport,
                  icon: Icons.edit_note_rounded,
                  color: scheme.tertiary),
            if (a.hasPendingChanges)
              Pill(label: l.teamWaitingToSend, icon: Icons.cloud_upload_outlined),
          ]),
          if (a.notes != null && a.notes!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(a.notes!, style: theme.textTheme.bodyMedium),
          ],
          if (state == AssignmentStatus.returned && a.reviewNote != null) ...[
            const SizedBox(height: 12),
            _Quote(
              label: l.teamReturnedBy(a.reviewerName ?? ''),
              text: a.reviewNote!,
              color: scheme.errorContainer,
              onColor: scheme.onErrorContainer,
            ),
          ],
          if (a.report != null &&
              a.report!.isNotEmpty &&
              state != AssignmentStatus.declined) ...[
            const SizedBox(height: 12),
            _Quote(
              label: l.teamReport,
              text: a.report!,
              color: scheme.surfaceContainerHighest,
              onColor: scheme.onSurface,
            ),
          ],
          if (state == AssignmentStatus.approved) ...[
            const SizedBox(height: 12),
            _Quote(
              label: l.teamApprovedBy(a.reviewerName ?? ''),
              text: a.reviewNote ?? '',
              color: scheme.secondaryContainer,
              onColor: scheme.onSecondaryContainer,
            ),
          ],
          if (state == AssignmentStatus.declined && (a.note ?? '').isNotEmpty) ...[
            const SizedBox(height: 12),
            _Quote(
              label: l.teamStatusDeclined,
              text: a.note!,
              color: scheme.errorContainer,
              onColor: scheme.onErrorContainer,
            ),
          ],
          if (checklist.isNotEmpty) ...[
            SectionLabel(l.teamChecklist,
                trailing: Text(
                    l.teamChecklistProgress(
                        checklist.where((i) => i.done).length, checklist.length),
                    style: theme.textTheme.bodySmall),
                padding: const EdgeInsets.only(top: 16, bottom: 4)),
            for (final item in checklist)
              CheckboxListTile(
                key: Key('assignment-step-${item.id}'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                dense: true,
                value: item.done,
                title: Text(item.text),
                onChanged: canWork
                    ? (v) => runTeamAction(
                        context, () => service.tick(a.id, item.id, v ?? false))
                    : null,
              ),
          ],
          if (photos.isNotEmpty || canWork) ...[
            SectionLabel(l.teamPhotos,
                padding: const EdgeInsets.only(top: 16, bottom: 8)),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final p in photos)
                _PhotoThumb(
                  assignmentId: a.id,
                  photo: p,
                  onDelete: canWork
                      ? () => _do(() => runTeamAction(
                          context, () => service.deletePhoto(a.id, p.id)))
                      : null,
                ),
              if (canWork && photos.length < 4)
                _AddPhoto(
                  busy: _busy,
                  onPick: (source) => _do(() => _addPhoto(a, source)),
                ),
            ]),
          ],
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 4,
              children: actions,
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _addPhoto(AssignmentRow a, ImageSource source) async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final XFile? file;
    try {
      // Small enough for a slow connection and the server's 3 MB limit.
      file = await ImagePicker().pickImage(
          source: source, maxWidth: 1600, maxHeight: 1600, imageQuality: 80);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l.teamPhotoFailed)));
      return;
    }
    if (file == null) return;
    final bytes = await file.readAsBytes();
    final mime = switch (file.name.split('.').last.toLowerCase()) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };
    try {
      await ref.read(teamServiceProvider).addPhoto(a.id, bytes, mimeType: mime);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l.teamPhotoFailed)));
    }
  }
}

class _Quote extends StatelessWidget {
  const _Quote({
    required this.label,
    required this.text,
    required this.color,
    required this.onColor,
  });

  final String label;
  final String text;
  final Color color;
  final Color onColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SurfaceCard(
      color: color,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      radius: 14,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: theme.textTheme.labelLarge?.copyWith(color: onColor)),
          if (text.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(text, style: theme.textTheme.bodyMedium?.copyWith(color: onColor)),
          ],
        ],
      ),
    );
  }
}

class _PhotoThumb extends ConsumerStatefulWidget {
  const _PhotoThumb({required this.assignmentId, required this.photo, this.onDelete});

  final String assignmentId;
  final PhotoRef photo;
  final VoidCallback? onDelete;

  @override
  ConsumerState<_PhotoThumb> createState() => _PhotoThumbState();
}

class _PhotoThumbState extends ConsumerState<_PhotoThumb> {
  late final _bytes = ref
      .read(teamServiceProvider)
      .photo(widget.assignmentId, widget.photo.id);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FutureBuilder(
      future: _bytes,
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        final Widget image = bytes != null
            ? Image.memory(bytes, fit: BoxFit.cover, width: 88, height: 88)
            : Container(
                width: 88,
                height: 88,
                color: scheme.surfaceContainerHighest,
                alignment: Alignment.center,
                child: snapshot.hasError
                    ? Icon(Icons.broken_image_outlined, color: scheme.outline)
                    : const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2)),
              );
        return Stack(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: bytes == null
                  ? null
                  : () => showDialog<void>(
                        context: context,
                        builder: (context) => Dialog(
                          clipBehavior: Clip.antiAlias,
                          child: InteractiveViewer(child: Image.memory(bytes)),
                        ),
                      ),
              child: image,
            ),
          ),
          if (widget.onDelete != null)
            Positioned(
              top: 2,
              right: 2,
              child: IconButton.filledTonal(
                visualDensity: VisualDensity.compact,
                iconSize: 16,
                tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
                onPressed: widget.onDelete,
                icon: const Icon(Icons.close_rounded),
              ),
            ),
        ]);
      },
    );
  }
}

class _AddPhoto extends StatelessWidget {
  const _AddPhoto({required this.busy, required this.onPick});

  final bool busy;
  final void Function(ImageSource source) onPick;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 88,
      height: 88,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        onPressed: busy
            ? null
            : () async {
                final source = await showModalBottomSheet<ImageSource>(
                  context: context,
                  showDragHandle: true,
                  builder: (context) => SafeArea(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      ListTile(
                        leading: const Icon(Icons.photo_camera_outlined),
                        title: Text(l.teamCamera),
                        onTap: () => Navigator.pop(context, ImageSource.camera),
                      ),
                      ListTile(
                        leading: const Icon(Icons.photo_library_outlined),
                        title: Text(l.teamGallery),
                        onTap: () => Navigator.pop(context, ImageSource.gallery),
                      ),
                    ]),
                  ),
                );
                if (source != null) onPick(source);
              },
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.add_a_photo_outlined, color: scheme.primary),
          const SizedBox(height: 4),
          Text(l.teamAddPhoto,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall),
        ]),
      ),
    );
  }
}
