import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../app/providers.dart';
import '../../../app/ui/time_picker.dart';
import '../../../app/ui/widgets.dart';
import '../../../core/server/trackie_server.dart';
import '../../../core/utils/date_display.dart';
import '../../../core/utils/local_date.dart';
import '../../../l10n/app_localizations.dart';
import '../../tasks/domain/task_draft.dart' show Priority;

/// Manager: give a team member a task.
class AssignTaskSheet extends ConsumerStatefulWidget {
  const AssignTaskSheet({super.key, this.assigneeId});

  /// Preselected member.
  final String? assigneeId;

  static Future<void> show(BuildContext context, {String? assigneeId}) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => AssignTaskSheet(assigneeId: assigneeId),
      );

  @override
  ConsumerState<AssignTaskSheet> createState() => _AssignTaskSheetState();
}

class _AssignTaskSheetState extends ConsumerState<AssignTaskSheet> {
  final _title = TextEditingController();
  final _notes = TextEditingController();
  late String? _assigneeId = widget.assigneeId;
  late LocalDate _date =
      LocalDate.fromDateTime(tz.TZDateTime.now(ref.read(locationProvider)));
  int? _minute;
  Priority _priority = Priority.normal;
  bool _sending = false;

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  bool get _valid => _title.text.trim().isNotEmpty && _assigneeId != null;

  Future<void> _send(String assigneeName) async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _sending = true);
    try {
      await ref.read(teamServiceProvider).assign(
            assigneeId: _assigneeId!,
            title: _title.text,
            notes: _notes.text.trim().isEmpty ? null : _notes.text,
            dueDate: _date,
            dueMinute: _minute,
            priority: _priority,
          );
      if (mounted) Navigator.pop(context);
      messenger.showSnackBar(SnackBar(content: Text(l.teamSent(assigneeName))));
    } on RelayException {
      messenger.showSnackBar(SnackBar(content: Text(l.teamOffline)));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l.teamOffline)));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final ethiopian =
        ref.watch(userProvider).value?.calendarType == 'ethiopian';
    final members = ref.watch(teamMembersProvider).value ?? const [];
    final selected = members.where((m) => m.id == _assigneeId).firstOrNull;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.teamAssign, style: theme.textTheme.titleLarge),
              const SizedBox(height: 16),
              TextField(
                key: const Key('assign-title'),
                controller: _title,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(labelText: l.teamWhat),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 16),
              Text(l.teamAssignTo, style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              if (members.length <= 1)
                Text(l.teamNoMembers, style: theme.textTheme.bodyMedium),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final m in members)
                  ChoicePill(
                    label: m.name,
                    selected: m.id == _assigneeId,
                    onTap: () => setState(() => _assigneeId = m.id),
                  ),
              ]),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.event_rounded),
                    label: Text(
                        formatShortDate(context, _date, ethiopian: ethiopian)),
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate:
                            DateTime(_date.year, _date.month, _date.day),
                        firstDate: DateTime.now()
                            .subtract(const Duration(days: 1)),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) {
                        setState(() => _date = LocalDate.fromDateTime(picked));
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.schedule_rounded),
                    label: Text(_minute == null
                        ? l.teamAnyTime
                        : formatMinuteOfDay(context, _minute!)),
                    onPressed: () async {
                      final picked =
                          await pickMinuteOfDay(context, _minute ?? 9 * 60);
                      if (picked != null) setState(() => _minute = picked);
                    },
                  ),
                ),
                if (_minute != null)
                  IconButton(
                    tooltip: l.teamAnyTime,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => setState(() => _minute = null),
                  ),
              ]),
              const SizedBox(height: 16),
              Text(l.fieldPriority, style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              PillToggle<Priority>(
                expand: true,
                options: {
                  Priority.low: l.priorityLow,
                  Priority.normal: l.priorityNormal,
                  Priority.high: l.priorityHigh,
                },
                value: _priority,
                onChanged: (p) => setState(() => _priority = p),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _notes,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(labelText: l.fieldNotes),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                key: const Key('assign-send'),
                onPressed: _valid && !_sending
                    ? () => _send(selected?.name ?? '')
                    : null,
                icon: _sending
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.send_rounded),
                label: Text(l.teamSend),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
