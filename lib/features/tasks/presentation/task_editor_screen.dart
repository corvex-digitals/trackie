import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../app/providers.dart';
import '../../../app/ui/time_picker.dart';
import '../../../app/ui/widgets.dart';
import '../../../core/utils/date_display.dart';
import '../../../core/utils/local_date.dart';
import '../../../l10n/app_localizations.dart';
import '../data/task_repository.dart';
import '../domain/recurrence.dart';
import '../domain/scheduling.dart';
import '../domain/task_draft.dart';
import 'rule_label.dart';

enum _Repeat { none, daily, weekdays, weekly, monthly, custom }

enum _Scope { single, series }

/// Full-screen task editor (FR-03, FR-04, FR-05, FR-07, FR-19). Opened
/// from the + button (new task) or from an occurrence (edit).
class TaskEditorScreen extends ConsumerStatefulWidget {
  const TaskEditorScreen(
      {super.key, this.existing, this.initialDate, this.prefill});

  final OccurrenceView? existing;

  /// Values for a new task, e.g. from quick add.
  final TaskDraft? prefill;

  /// Date for a new task (e.g. the day open in the calendar); default today.
  final LocalDate? initialDate;

  static Future<void> open(BuildContext context,
          {OccurrenceView? existing,
          LocalDate? initialDate,
          TaskDraft? prefill}) =>
      Navigator.of(context).push(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => TaskEditorScreen(
            existing: existing, initialDate: initialDate, prefill: prefill),
      ));

  @override
  ConsumerState<TaskEditorScreen> createState() => _TaskEditorScreenState();
}

class _TaskEditorScreenState extends ConsumerState<TaskEditorScreen> {
  static const _durations = [15, 30, 45, 60, 90, 120, 180];

  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _notes = TextEditingController();

  late LocalDate _date;
  late int _startMinute;
  int _duration = 30;
  Priority _priority = Priority.normal;
  String? _categoryId;
  _Repeat _repeat = _Repeat.none;
  RecurrenceRule? _originalRule;
  Set<int> _reminders = {10};
  bool _caregiverAlert = false;
  bool _loading = false;
  bool _saving = false;

  tz.Location get _location => ref.read(locationProvider);
  bool get _isEdit => widget.existing != null;
  bool get _wasRecurring => _isEdit && _originalRule != null;

  /// A projected (future, not yet stored) occurrence can only be changed
  /// through its series.
  bool get _canEditSingle =>
      _wasRecurring && !(widget.existing?.isProjected ?? false);

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing == null) {
      final now = tz.TZDateTime.now(_location);
      _date = widget.initialDate ?? LocalDate.fromDateTime(now);
      _startMinute = ((now.hour + 1) % 24) * 60;
      final defaultOffset = ref.read(userProvider).value?.defaultReminderOffset;
      if (defaultOffset != null) _reminders = {defaultOffset};
      final prefill = widget.prefill;
      if (prefill != null) {
        _title.text = prefill.title;
        _notes.text = prefill.notes ?? '';
        _date = prefill.startDate;
        _startMinute = prefill.startMinute;
        _duration = prefill.durationMin;
        _priority = prefill.priority;
        _categoryId = prefill.categoryId;
        // Rules the presets cannot express are kept as "custom".
        _originalRule = prefill.rule;
        _repeat = _presetOf(prefill.rule);
        _reminders = prefill.reminderOffsets.toSet();
        _caregiverAlert = prefill.caregiverAlert;
      }
      return;
    }

    final task = existing.task;
    final start = tz.TZDateTime.from(existing.occurrence.scheduledStart, _location);
    _title.text = task.title;
    _notes.text = task.notes ?? '';
    _date = LocalDate.fromDateTime(start);
    _startMinute = start.hour * 60 + start.minute;
    _duration = existing.occurrence.scheduledEnd
        .difference(existing.occurrence.scheduledStart)
        .inMinutes;
    _priority = Priority.values.byName(task.priority);
    _categoryId = task.categoryId;
    _caregiverAlert = task.caregiverAlert;
    _loading = true;
    _loadSeries(task.id);
  }

  Future<void> _loadSeries(String taskId) async {
    final repo = ref.read(taskRepositoryProvider);
    final rule = await repo.ruleFor(taskId);
    final offsets = await repo.reminderOffsetsFor(taskId);
    if (!mounted) return;
    setState(() {
      _originalRule = rule;
      _repeat = _presetOf(rule);
      _reminders = offsets.toSet();
      _loading = false;
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  static _Repeat _presetOf(RecurrenceRule? rule) {
    if (rule == null) return _Repeat.none;
    if (rule.interval != 1 || rule.count != null) return _Repeat.custom;
    return switch (rule.frequency) {
      Frequency.daily => _Repeat.daily,
      Frequency.monthly => _Repeat.monthly,
      Frequency.weekly when rule.byWeekdays.isEmpty => _Repeat.weekly,
      Frequency.weekly
          when rule.byWeekdays.length == 5 && !rule.byWeekdays.contains(6) &&
              !rule.byWeekdays.contains(7) =>
        _Repeat.weekdays,
      Frequency.weekly => _Repeat.custom,
    };
  }

  RecurrenceRule? _ruleFromPreset() => switch (_repeat) {
        _Repeat.none => null,
        _Repeat.daily => RecurrenceRule(frequency: Frequency.daily),
        _Repeat.weekdays => RecurrenceRule.weekdays(),
        _Repeat.weekly => RecurrenceRule(frequency: Frequency.weekly),
        _Repeat.monthly => RecurrenceRule(frequency: Frequency.monthly),
        _Repeat.custom => _originalRule,
      };

  Future<_Scope?> _askScope() {
    final l = AppLocalizations.of(context);
    return showDialog<_Scope>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l.applyToWhich),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, _Scope.single),
            child: Text(l.onlyThisOne),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, _Scope.series),
            child: Text(l.wholeSeries),
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final repo = ref.read(taskRepositoryProvider);
    final existing = widget.existing;

    var scope = _Scope.series;
    if (existing != null && _canEditSingle) {
      final picked = await _askScope();
      if (picked == null) return;
      scope = picked;
    }

    setState(() => _saving = true);
    try {
      if (existing != null && scope == _Scope.single) {
        await repo.rescheduleOccurrence(
          existing.occurrence.id,
          newStartUtc: wallClockToUtc(_date, _startMinute, _location),
          durationMin: _duration,
        );
      } else {
        final occurrenceDate = existing == null
            ? null
            : LocalDate.fromDateTime(tz.TZDateTime.from(
                existing.occurrence.scheduledStart, _location));
        // Keep the series anchor unless the user moved the date.
        final startDate = existing != null && _date == occurrenceDate
            ? LocalDate.parse(existing.task.startDate)
            : _date;
        final draft = TaskDraft(
          title: _title.text,
          notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
          startDate: startDate,
          startMinute: _startMinute,
          durationMin: _duration,
          timezone: ref.read(timezoneProvider),
          priority: _priority,
          rule: _ruleFromPreset(),
          reminderOffsets: _reminders.toList()..sort(),
          categoryId: _categoryId,
          caregiverAlert: _caregiverAlert,
        );
        if (existing == null) {
          await repo.createTask(draft);
        } else {
          await repo.updateSeries(existing.task.id, draft);
        }
      }
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final existing = widget.existing!;
    final repo = ref.read(taskRepositoryProvider);
    final scope = _canEditSingle ? await _askScope() : _Scope.series;
    if (scope == null) return;
    if (scope == _Scope.single) {
      await repo.deleteOccurrence(existing.occurrence.id);
    } else {
      await repo.deleteSeries(existing.task.id);
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(_date.year, _date.month, _date.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _date = LocalDate.fromDateTime(picked));
  }

  Future<void> _pickTime() async {
    final picked = await pickMinuteOfDay(context, _startMinute);
    if (picked != null) setState(() => _startMinute = picked);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ethiopian = ref.watch(userProvider).value?.calendarType == 'ethiopian';
    final durations = {..._durations, _duration}.toList()..sort();
    final reminderOptions =
        {...SchedulingPolicy.reminderChoices, ..._reminders}.toList()..sort();
    final caregivers = ref.watch(caregiverContactsProvider).value ?? const [];

    Widget chips(List<Widget> children) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(children: [
            for (final c in children)
              Padding(padding: const EdgeInsets.only(right: 8), child: c),
          ]),
        );

    Widget label(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 10),
          child: Text(text,
              style: theme.textTheme.labelLarge
                  ?.copyWith(color: scheme.onSurfaceVariant)),
        );

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.maybePop(context),
        ),
        title: Text(_isEdit ? l.editTask : l.newTask),
        actions: [
          if (_isEdit)
            IconButton(
              tooltip: l.delete,
              icon: Icon(Icons.delete_outline_rounded, color: scheme.error),
              onPressed: _saving ? null : _delete,
            ),
          const SizedBox(width: 4),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: FilledButton(
            onPressed: _saving || _loading ? null : _save,
            child: _saving
                ? SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(
                        strokeWidth: 2.5, color: scheme.onPrimary))
                : Text(l.save),
          ),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: TextFormField(
                      controller: _title,
                      autofocus: !_isEdit,
                      textCapitalization: TextCapitalization.sentences,
                      style: theme.textTheme.headlineSmall,
                      maxLines: null,
                      decoration: InputDecoration(
                        hintText: l.titleHint,
                        hintStyle: theme.textTheme.headlineSmall
                            ?.copyWith(color: scheme.outline),
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                      validator: (v) =>
                          v == null || v.trim().isEmpty ? l.titleRequired : null,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: TextFormField(
                      controller: _notes,
                      minLines: 1,
                      maxLines: 5,
                      textCapitalization: TextCapitalization.sentences,
                      style: theme.textTheme.bodyLarge,
                      decoration: InputDecoration(
                        hintText: l.notesHint,
                        prefixIcon: Icon(Icons.notes_rounded, color: scheme.outline),
                        prefixIconConstraints:
                            const BoxConstraints(minWidth: 32, minHeight: 24),
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                    ),
                  ),
                  label(l.sectionWhen),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(children: [
                      Expanded(
                        child: _PickerTile(
                          icon: Icons.event_rounded,
                          label: l.fieldDate,
                          value: formatShortDate(context, _date, ethiopian: ethiopian),
                          onTap: _pickDate,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _PickerTile(
                          icon: Icons.schedule_rounded,
                          label: l.fieldTime,
                          value: formatMinuteOfDay(context, _startMinute),
                          onTap: _pickTime,
                        ),
                      ),
                    ]),
                  ),
                  label(l.fieldDuration),
                  chips([
                    for (final d in durations)
                      ChoicePill(
                        label: formatDuration(l, Duration(minutes: d)),
                        selected: d == _duration,
                        onTap: () => setState(() => _duration = d),
                      ),
                  ]),
                  label(l.fieldRepeat),
                  chips([
                    for (final r in _Repeat.values)
                      if (r != _Repeat.custom || _repeat == _Repeat.custom)
                        ChoicePill(
                          leading: r == _Repeat.none
                              ? null
                              : Icon(Icons.repeat_rounded,
                                  size: 18,
                                  color: r == _repeat ? scheme.surface : scheme.onSurfaceVariant),
                          label: r == _Repeat.custom
                              ? describeRule(
                                  l,
                                  Localizations.localeOf(context).languageCode,
                                  _originalRule)
                              : _repeatLabel(l, r),
                          selected: r == _repeat,
                          onTap: () => setState(() => _repeat = r),
                        ),
                  ]),
                  label(l.fieldCategory),
                  _CategoryChips(
                    value: _categoryId,
                    onChanged: (id) => setState(() => _categoryId = id),
                  ),
                  label(l.fieldPriority),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(children: [
                      for (final p in Priority.values)
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(
                                right: p == Priority.high ? 0 : 8),
                            child: _PriorityOption(
                              priority: p,
                              selected: p == _priority,
                              onTap: () => setState(() => _priority = p),
                            ),
                          ),
                        ),
                    ]),
                  ),
                  label(l.fieldReminders),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final offset in reminderOptions)
                          ChoicePill(
                            leading: Icon(
                              _reminders.contains(offset)
                                  ? Icons.notifications_active_rounded
                                  : Icons.notifications_none_rounded,
                              size: 18,
                              color: _reminders.contains(offset)
                                  ? scheme.surface
                                  : scheme.onSurfaceVariant,
                            ),
                            label: offset == 0
                                ? l.reminderAtStart
                                : l.reminderBefore(offset),
                            selected: _reminders.contains(offset),
                            onTap: () => setState(() => _reminders.contains(offset)
                                ? _reminders.remove(offset)
                                : _reminders.add(offset)),
                          ),
                      ],
                    ),
                  ),
                  if (caregivers.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                      secondary: Icon(Icons.family_restroom_rounded,
                          color: scheme.primary),
                      title: Text(l.caregiverTaskToggle),
                      subtitle: Text(l.caregiverTaskToggleBody(
                          caregivers.map((c) => c.name).join(', '))),
                      value: _caregiverAlert,
                      onChanged: (v) => setState(() => _caregiverAlert = v),
                    ),
                  ],
                ],
              ),
            ),
    );
  }

  static String _repeatLabel(AppLocalizations l, _Repeat r) => switch (r) {
        _Repeat.none => l.repeatNone,
        _Repeat.daily => l.repeatDaily,
        _Repeat.weekdays => l.repeatWeekdays,
        _Repeat.weekly => l.repeatWeekly,
        _Repeat.monthly => l.repeatMonthly,
        _Repeat.custom => '…',
      };
}

/// Date or time field: icon, small label and the value, on a soft tile.
class _PickerTile extends StatelessWidget {
  const _PickerTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.surfaceContainer,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Icon(icon, color: scheme.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: theme.textTheme.labelSmall
                          ?.copyWith(color: scheme.onSurfaceVariant)),
                  Text(value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Low / normal / high, each with its flag colour.
class _PriorityOption extends StatelessWidget {
  const _PriorityOption({
    required this.priority,
    required this.selected,
    required this.onTap,
  });

  final Priority priority;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (String label, Color color) = switch (priority) {
      Priority.low => (l.priorityLow, scheme.outline),
      Priority.normal => (l.priorityNormal, scheme.tertiary),
      Priority.high => (l.priorityHigh, scheme.error),
    };
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? color.withValues(alpha: 0.14) : scheme.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
              color: selected ? color : Colors.transparent, width: 1.5),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.flag_rounded, size: 18, color: color),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(label,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Category picker as a row of chips (FR-19).
class _CategoryChips extends ConsumerWidget {
  const _CategoryChips({required this.value, required this.onChanged});
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final categories = ref.watch(categoriesProvider).value ?? const [];
    // A category deleted elsewhere falls back to "none".
    final current = categories.any((c) => c.id == value) ? value : null;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(children: [
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: ChoicePill(
            label: l.categoryNone,
            selected: current == null,
            onTap: () => onChanged(null),
          ),
        ),
        for (final c in categories)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoicePill(
              leading: CategoryTile(category: c, size: 24),
              label: c.name,
              selected: c.id == current,
              onTap: () => onChanged(c.id),
            ),
          ),
      ]),
    );
  }
}
