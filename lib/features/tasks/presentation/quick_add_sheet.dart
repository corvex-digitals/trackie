import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../app/providers.dart';
import '../../../app/ui/widgets.dart';
import '../../../core/utils/date_display.dart';
import '../../../core/utils/local_date.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/quick_add_parser.dart';
import '../domain/task_draft.dart';
import '../../routines/presentation/routines_screen.dart';
import 'rule_label.dart';
import 'task_editor_screen.dart';

/// One-line task entry in English or Amharic ("gym tomorrow 7pm", "ነገ ጠዋት
/// 3 ሰዓት ጂም"). Shows what was understood as the user types, then adds the
/// task or opens the full editor with it filled in.
class QuickAddSheet extends ConsumerStatefulWidget {
  const QuickAddSheet({super.key, this.day});

  /// The day on screen; used when the text names no date.
  final LocalDate? day;

  static Future<void> show(BuildContext context, {LocalDate? day}) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => QuickAddSheet(day: day),
      );

  @override
  ConsumerState<QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends ConsumerState<QuickAddSheet> {
  final _text = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  ({QuickAddResult result, TaskDraft? draft}) _parse() {
    final location = ref.read(locationProvider);
    final now = tz.TZDateTime.now(location);
    final today = LocalDate.fromDateTime(now);
    final result = QuickAddParser(
      today: today,
      nowMinute: now.hour * 60 + now.minute,
    ).parse(_text.text);
    if (!result.hasTitle) return (result: result, draft: null);
    // Without a date in the text, the task goes on the day being viewed.
    final day = widget.day;
    final date = !result.dateGiven && day != null && day != today
        ? day
        : result.date;

    final user = ref.read(userProvider).value;
    return (
      result: result,
      draft: TaskDraft(
        title: result.title,
        startDate: date,
        startMinute: result.startMinute ?? _defaultMinute(now),
        durationMin: result.durationMin ?? 30,
        timezone: ref.read(timezoneProvider),
        priority: result.priority,
        rule: result.rule,
        reminderOffsets: [user?.defaultReminderOffset ?? 10],
      ),
    );
  }

  /// Same default as the editor: the next full hour.
  static int _defaultMinute(DateTime now) => ((now.hour + 1) % 24) * 60;

  Future<void> _add(TaskDraft draft) async {
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final l = AppLocalizations.of(context);
    try {
      await ref.read(taskRepositoryProvider).createTask(draft);
      HapticFeedback.lightImpact();
      if (mounted) Navigator.pop(context);
      messenger?.showSnackBar(SnackBar(content: Text(l.quickAddAdded(draft.title))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _moreOptions(TaskDraft? draft) async {
    final navigator = Navigator.of(context);
    final day = widget.day;
    navigator.pop();
    await TaskEditorScreen.open(navigator.context,
        prefill: draft, initialDate: draft == null ? day : null);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context).languageCode;
    final ethiopian = ref.watch(userProvider).value?.calendarType == 'ethiopian';
    final (:result, :draft) = _parse();
    final today = LocalDate.fromDateTime(
        tz.TZDateTime.now(ref.watch(locationProvider)));

    String dateLabel(LocalDate d) => switch (d.epochDay - today.epochDay) {
          0 => l.tabToday,
          1 => l.tomorrow,
          _ => '${DateFormat.E(locale).format(DateTime(d.year, d.month, d.day))} '
              '${formatShortDate(context, d, ethiopian: ethiopian)}',
        };

    final chips = <Widget>[
      if (draft != null) ...[
        Pill(icon: Icons.event_rounded, label: dateLabel(draft.startDate)),
        Pill(
          icon: Icons.schedule_rounded,
          label: result.startMinute == null
              ? l.quickAddNoTime(formatMinuteOfDay(context, draft.startMinute))
              : formatMinuteOfDay(context, draft.startMinute),
        ),
        if (result.durationMin != null)
          Pill(
              icon: Icons.timelapse_rounded,
              label: formatDuration(l, Duration(minutes: draft.durationMin))),
        if (result.rule != null)
          Pill(
              icon: Icons.repeat_rounded,
              label: describeRule(l, locale, result.rule)),
        if (result.priority == Priority.high)
          Pill(
              icon: Icons.flag_rounded,
              label: l.priorityHigh,
              color: scheme.error),
      ],
    ];

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
            20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(
                  child: Text(l.quickAddTitle, style: theme.textTheme.titleLarge)),
              TextButton.icon(
                onPressed: () {
                  final navigator = Navigator.of(context);
                  navigator.pop();
                  RoutinesScreen.open(navigator.context, day: widget.day);
                },
                icon: const Icon(Icons.playlist_add_check_rounded, size: 18),
                label: Text(l.routinesTitle),
              ),
            ]),
            const SizedBox(height: 4),
            Text(l.quickAddHelp,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('quick-add-field'),
              controller: _text,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                hintText: l.quickAddHint,
                prefixIcon: const Icon(Icons.bolt_rounded),
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) {
                if (draft != null && !_saving) _add(draft);
              },
            ),
            const SizedBox(height: 12),
            AnimatedSize(
              duration: const Duration(milliseconds: 150),
              alignment: Alignment.topLeft,
              child: chips.isEmpty
                  ? const SizedBox(width: double.infinity)
                  : Wrap(spacing: 6, runSpacing: 6, children: chips),
            ),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _saving ? null : () => _moreOptions(draft),
                  child: Text(l.quickAddMoreOptions),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: draft == null || _saving ? null : () => _add(draft),
                  child: Text(l.quickAddAdd),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}
