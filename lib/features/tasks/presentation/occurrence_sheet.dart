import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../app/providers.dart';
import '../../../app/ui/time_picker.dart';
import '../../../app/ui/widgets.dart';
import '../../../core/utils/date_display.dart';
import '../../../core/utils/local_date.dart';
import '../../../l10n/app_localizations.dart';
import '../../team/presentation/assignment_sheet.dart';
import '../data/task_repository.dart';
import '../domain/scheduling.dart';
import '../domain/task_draft.dart' show Priority;
import 'occurrence_actions.dart';
import 'task_editor_screen.dart';

/// Actions for one occurrence (section 8): done / skip / snooze /
/// reschedule / edit. Opened by tapping a task or its notification.
class OccurrenceSheet extends ConsumerWidget {
  const OccurrenceSheet({super.key, required this.item});

  final OccurrenceView item;

  static Future<void> show(BuildContext context, OccurrenceView item) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => OccurrenceSheet(item: item),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final location = ref.watch(locationProvider);
    final ethiopian = ref.watch(userProvider).value?.calendarType == 'ethiopian';
    final start = tz.TZDateTime.from(item.occurrence.scheduledStart, location);
    final end = tz.TZDateTime.from(item.occurrence.scheduledEnd, location);
    final status = item.status;
    final category = item.category;
    final color = categoryColor(context, category);
    final repo = ref.read(taskRepositoryProvider);

    void close() => Navigator.of(context).pop();

    Future<void> mark(OccurrenceStatus s) async {
      // Starts (and captures context-dependent objects) before the sheet closes.
      final done = markOccurrence(context, ref, item, s);
      close();
      await done;
    }

    Future<void> snooze(Duration d) async {
      final messenger = ScaffoldMessenger.maybeOf(context);
      close();
      await repo.snooze(item.occurrence.id, d);
      messenger?.showSnackBar(SnackBar(content: Text(l.snoozedFor(d.inMinutes))));
    }

    Future<void> reschedule() async {
      final date = await showDatePicker(
        context: context,
        initialDate: DateTime(start.year, start.month, start.day),
        firstDate: DateTime(start.year - 1),
        lastDate: DateTime(start.year + 5),
      );
      if (date == null || !context.mounted) return;
      final time =
          await pickMinuteOfDay(context, start.hour * 60 + start.minute);
      if (time == null || !context.mounted) return;
      final newStart =
          wallClockToUtc(LocalDate.fromDateTime(date), time, location);
      final messenger = ScaffoldMessenger.maybeOf(context);
      final label = formatMinuteOfDay(context, time);
      close();
      await repo.rescheduleOccurrence(item.occurrence.id, newStartUtc: newStart);
      messenger?.showSnackBar(SnackBar(content: Text(l.rescheduled(label))));
    }

    void edit() {
      final navigator = Navigator.of(context);
      navigator.pop();
      TaskEditorScreen.open(navigator.context, existing: item);
    }

    final (Color statusColor, IconData statusIcon) = switch (status) {
      OccurrenceStatus.done => (scheme.secondary, Icons.check_circle_rounded),
      OccurrenceStatus.skipped => (scheme.onSurfaceVariant, Icons.redo_rounded),
      OccurrenceStatus.missed => (scheme.error, Icons.error_rounded),
      OccurrenceStatus.pending => (scheme.tertiary, Icons.schedule_rounded),
    };

    final duration = item.occurrence.scheduledEnd.difference(item.occurrence.scheduledStart);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CategoryTile(category: category, color: color, size: 52),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.task.title, style: theme.textTheme.headlineSmall),
                      const SizedBox(height: 4),
                      Text(
                        formatLongDate(context, LocalDate.fromDateTime(start),
                            ethiopian: ethiopian),
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                      Text(
                        item.task.isAllDay
                            ? l.allDay
                            : '${l.timeRange(formatTime(context, start), formatTime(context, end))}'
                                ' · ${formatDuration(l, duration)}',
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (!item.isProjected)
                Pill(label: statusLabel(l, status), icon: statusIcon, color: statusColor),
              if (category != null)
                Pill(label: category.name, color: color),
              if (item.task.priority == Priority.high.name)
                Pill(
                    label: l.priorityHighLabel,
                    icon: Icons.flag_rounded,
                    color: scheme.error),
              // Marking it done asks for the report; tapping opens the team
              // task (checklist, photos, review).
              if (item.task.assignmentId case final assignmentId?)
                InkWell(
                  key: const Key('occurrence-team-task'),
                  borderRadius: BorderRadius.circular(99),
                  onTap: () => AssignmentSheet.show(context, assignmentId),
                  child: Pill(
                      label: l.teamTaskPill,
                      icon: Icons.groups_rounded,
                      color: scheme.primary),
                ),
            ]),
            if (item.task.notes != null) ...[
              const SizedBox(height: 14),
              SurfaceCard(
                color: scheme.surfaceContainer,
                padding: const EdgeInsets.all(14),
                child: Text(item.task.notes!, style: theme.textTheme.bodyMedium),
              ),
            ],
            const SizedBox(height: 20),
            if (item.isProjected) ...[
              Text(l.projectedNote,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: scheme.onSurfaceVariant)),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: edit,
                icon: const Icon(Icons.edit_rounded),
                label: Text(l.editSeries),
              ),
            ] else ...[
              if (status != OccurrenceStatus.done)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: scheme.secondary,
                    foregroundColor: scheme.onSecondary,
                  ),
                  onPressed: () => mark(OccurrenceStatus.done),
                  icon: const Icon(Icons.check_rounded),
                  label: Text(l.actionDone),
                )
              else
                OutlinedButton.icon(
                  onPressed: () => mark(OccurrenceStatus.pending),
                  icon: const Icon(Icons.undo_rounded),
                  label: Text(l.actionReset),
                ),
              const SizedBox(height: 10),
              Row(children: [
                if (status == OccurrenceStatus.pending ||
                    status == OccurrenceStatus.missed)
                  _ActionTile(
                    icon: Icons.redo_rounded,
                    label: l.actionSkip,
                    onTap: () => mark(OccurrenceStatus.skipped),
                  ),
                if (status == OccurrenceStatus.skipped ||
                    status == OccurrenceStatus.missed)
                  _ActionTile(
                    icon: Icons.undo_rounded,
                    label: l.actionReset,
                    onTap: () => mark(OccurrenceStatus.pending),
                  ),
                _ActionTile(
                  icon: Icons.event_repeat_rounded,
                  label: l.actionReschedule,
                  onTap: reschedule,
                ),
                _ActionTile(
                  icon: Icons.edit_rounded,
                  label: l.actionEdit,
                  onTap: edit,
                ),
              ]),
              if (status == OccurrenceStatus.pending) ...[
                SectionLabel(l.actionSnooze),
                Row(children: [
                  for (final d in SchedulingPolicy.snoozeOptions)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: ChoicePill(
                          leading: Icon(Icons.snooze_rounded,
                              size: 18, color: scheme.onSurfaceVariant),
                          label: l.snoozeMinutes(d.inMinutes),
                          selected: false,
                          onTap: () => snooze(d),
                        ),
                      ),
                    ),
                ]),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// Square tonal action button: icon over label.
class _ActionTile extends StatelessWidget {
  const _ActionTile({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Material(
          color: scheme.surfaceContainer,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
              child: Column(children: [
                Icon(icon, color: scheme.onSurface),
                const SizedBox(height: 6),
                Text(label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
