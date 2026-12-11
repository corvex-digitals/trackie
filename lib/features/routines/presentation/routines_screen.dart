import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../app/providers.dart';
import '../../../app/ui/widgets.dart';
import '../../../core/utils/date_display.dart';
import '../../../core/utils/local_date.dart';
import '../../../l10n/app_localizations.dart';
import '../../tasks/domain/recurrence.dart';
import '../data/routine_repository.dart';
import '../domain/routine_templates.dart';
import 'routine_editor_screen.dart';

/// The user's routines, ready to add to the calendar, and templates to
/// start from.
class RoutinesScreen extends ConsumerWidget {
  const RoutinesScreen({super.key, this.day});

  /// Default start date when applying a routine; today when null.
  final LocalDate? day;

  static Future<void> open(BuildContext context, {LocalDate? day}) =>
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => RoutinesScreen(day: day)));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final amharic = Localizations.localeOf(context).languageCode == 'am';
    final routines = ref.watch(routinesProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l.routinesTitle)),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'routine-fab',
        onPressed: () => RoutineEditorScreen.open(context),
        icon: const Icon(Icons.add_rounded),
        label: Text(l.routineNew),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Text(l.routinesBody,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ),
          switch (routines) {
            AsyncData(:final value) when value.isEmpty => Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: SurfaceCard(child: Text(l.routinesEmpty)),
              ),
            AsyncData(:final value) => Column(children: [
                for (final r in value)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _RoutineCard(routine: r, day: day),
                  ),
              ]),
            AsyncError(:final error) => Text('$error'),
            _ => const Center(child: CircularProgressIndicator()),
          },
          SectionLabel(l.routineTemplates),
          for (final t in kRoutineTemplates)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SurfaceCard(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                child: Row(children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t.name(amharic: amharic),
                            style: theme.textTheme.titleSmall),
                        Text(
                          t.stepsFor(amharic: amharic).map((s) => s.title).join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => RoutineEditorScreen.open(context,
                        template: t),
                    child: Text(l.routineUseTemplate),
                  ),
                ]),
              ),
            ),
        ],
      ),
    );
  }
}

class _RoutineCard extends ConsumerWidget {
  const _RoutineCard({required this.routine, this.day});
  final RoutineWithSteps routine;
  final LocalDate? day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final steps = routine.steps;
    final span = steps.isEmpty
        ? null
        : l.timeRange(
            formatMinuteOfDay(context, steps.first.startMinute),
            formatMinuteOfDay(context,
                (steps.last.startMinute + steps.last.durationMin) % (24 * 60)));

    return SurfaceCard(
      onTap: () => RoutineEditorScreen.open(context, existing: routine),
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(routine.routine.name, style: theme.textTheme.titleMedium),
          const SizedBox(height: 2),
          Text(
            [l.routineStepsCount(steps.length), ?span].join(' · '),
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          for (final s in steps.take(5))
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                '${formatMinuteOfDay(context, s.startMinute)}  ${s.title}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium,
              ),
            ),
          if (steps.length > 5) Text('…', style: theme.textTheme.bodyMedium),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.tonalIcon(
              onPressed: steps.isEmpty
                  ? null
                  : () => ApplyRoutineSheet.show(context, routine, day: day),
              icon: const Icon(Icons.playlist_add_rounded),
              label: Text(l.routineApply),
            ),
          ),
        ],
      ),
    );
  }
}

enum _ApplyRepeat { once, daily, weekdays, weekly }

/// Puts a routine on the calendar from a start date, once or repeating.
class ApplyRoutineSheet extends ConsumerStatefulWidget {
  const ApplyRoutineSheet({super.key, required this.routine, this.day});

  final RoutineWithSteps routine;
  final LocalDate? day;

  static Future<void> show(BuildContext context, RoutineWithSteps routine,
          {LocalDate? day}) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => ApplyRoutineSheet(routine: routine, day: day),
      );

  @override
  ConsumerState<ApplyRoutineSheet> createState() => _ApplyRoutineSheetState();
}

class _ApplyRoutineSheetState extends ConsumerState<ApplyRoutineSheet> {
  late LocalDate _date = widget.day ??
      LocalDate.fromDateTime(tz.TZDateTime.now(ref.read(locationProvider)));
  _ApplyRepeat _repeat = _ApplyRepeat.once;
  bool _saving = false;

  RecurrenceRule? get _rule => switch (_repeat) {
        _ApplyRepeat.once => null,
        _ApplyRepeat.daily => RecurrenceRule(frequency: Frequency.daily),
        _ApplyRepeat.weekdays => RecurrenceRule.weekdays(),
        _ApplyRepeat.weekly => RecurrenceRule(frequency: Frequency.weekly),
      };

  Future<void> _apply() async {
    setState(() => _saving = true);
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final count = await ref.read(routineRepositoryProvider).apply(
            widget.routine,
            date: _date,
            rule: _rule,
            timezone: ref.read(timezoneProvider),
            reminderOffsets: [
              ref.read(userProvider).value?.defaultReminderOffset ?? 10,
            ],
          );
      if (mounted) Navigator.pop(context);
      messenger?.showSnackBar(SnackBar(content: Text(l.routineApplied(count))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final ethiopian = ref.watch(userProvider).value?.calendarType == 'ethiopian';

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.routine.routine.name, style: theme.textTheme.titleLarge),
            const SizedBox(height: 16),
            Text(l.routineStartDate, style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.event_rounded),
              label: Text(formatLongDate(context, _date, ethiopian: ethiopian)),
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: DateTime(_date.year, _date.month, _date.day),
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                );
                if (picked != null) {
                  setState(() => _date = LocalDate.fromDateTime(picked));
                }
              },
            ),
            const SizedBox(height: 16),
            Text(l.fieldRepeat, style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final r in _ApplyRepeat.values)
                ChoicePill(
                  label: switch (r) {
                    _ApplyRepeat.once => l.routineOnce,
                    _ApplyRepeat.daily => l.repeatDaily,
                    _ApplyRepeat.weekdays => l.repeatWeekdays,
                    _ApplyRepeat.weekly => l.repeatWeekly,
                  },
                  selected: r == _repeat,
                  onTap: () => setState(() => _repeat = r),
                ),
            ]),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _saving ? null : _apply,
              child: Text(l.routineApply),
            ),
          ],
        ),
      ),
    );
  }
}
