import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/ui/time_picker.dart';
import '../../../app/ui/widgets.dart';
import '../../../core/utils/date_display.dart';
import '../../../l10n/app_localizations.dart';
import '../data/routine_repository.dart';
import '../domain/routine_templates.dart';

/// Creates or edits a routine: its name and its steps (time, title,
/// duration).
class RoutineEditorScreen extends ConsumerStatefulWidget {
  const RoutineEditorScreen({super.key, this.existing, this.template});

  final RoutineWithSteps? existing;

  /// Steps to start from for a new routine.
  final RoutineTemplate? template;

  static Future<void> open(BuildContext context,
          {RoutineWithSteps? existing, RoutineTemplate? template}) =>
      Navigator.of(context).push(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) =>
            RoutineEditorScreen(existing: existing, template: template),
      ));

  @override
  ConsumerState<RoutineEditorScreen> createState() =>
      _RoutineEditorScreenState();
}

class _Step {
  _Step(this.startMinute, this.durationMin, String title)
      : title = TextEditingController(text: title);
  int startMinute;
  int durationMin;
  final TextEditingController title;
}

class _RoutineEditorScreenState extends ConsumerState<RoutineEditorScreen> {
  static const _durations = [5, 10, 15, 20, 30, 45, 60, 90, 120];

  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _steps = <_Step>[];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      _name.text = existing.routine.name;
      _steps.addAll([
        for (final s in existing.steps) _Step(s.startMinute, s.durationMin, s.title),
      ]);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Template text depends on the language, so it is filled in here.
    final template = widget.template;
    if (template != null && _steps.isEmpty && _name.text.isEmpty) {
      final amharic = Localizations.localeOf(context).languageCode == 'am';
      _name.text = template.name(amharic: amharic);
      _steps.addAll([
        for (final s in template.stepsFor(amharic: amharic))
          _Step(s.startMinute, s.durationMin, s.title),
      ]);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    for (final s in _steps) {
      s.title.dispose();
    }
    super.dispose();
  }

  void _addStep() {
    final last = _steps.lastOrNull;
    final start = last == null
        ? 7 * 60
        : (last.startMinute + last.durationMin) % (24 * 60);
    setState(() => _steps.add(_Step(start, 30, '')));
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final l = AppLocalizations.of(context);
    final steps = [
      for (final s in _steps)
        if (s.title.text.trim().isNotEmpty)
          RoutineStep(
            title: s.title.text,
            startMinute: s.startMinute,
            durationMin: s.durationMin,
          ),
    ];
    if (steps.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l.routineNeedsStep)));
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(routineRepositoryProvider).save(
            id: widget.existing?.routine.id,
            name: _name.text,
            steps: steps,
          );
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final l = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(l.routineDeleteConfirm),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l.cancel)),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l.delete)),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(routineRepositoryProvider).delete(widget.existing!.routine.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.maybePop(context),
        ),
        title: Text(widget.existing == null ? l.routineNew : l.routineEdit),
        actions: [
          if (widget.existing != null)
            IconButton(
              tooltip: l.delete,
              icon: Icon(Icons.delete_outline_rounded, color: scheme.error),
              onPressed: _saving ? null : _delete,
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(l.save),
          ),
        ),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            TextFormField(
              controller: _name,
              autofocus: widget.existing == null && widget.template == null,
              textCapitalization: TextCapitalization.sentences,
              style: theme.textTheme.headlineSmall,
              decoration: InputDecoration(
                hintText: l.routineNameHint,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
              validator: (v) =>
                  v == null || v.trim().isEmpty ? l.routineNameRequired : null,
            ),
            SectionLabel(l.routineSteps),
            for (final (i, step) in _steps.indexed)
              Padding(
                key: ObjectKey(step),
                padding: const EdgeInsets.only(bottom: 10),
                child: SurfaceCard(
                  padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                  child: Column(children: [
                    Row(children: [
                      ActionChip(
                        avatar: const Icon(Icons.schedule_rounded, size: 18),
                        label: Text(formatMinuteOfDay(context, step.startMinute)),
                        onPressed: () async {
                          final picked =
                              await pickMinuteOfDay(context, step.startMinute);
                          if (picked != null) {
                            setState(() => step.startMinute = picked);
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      PopupMenuButton<int>(
                        initialValue: step.durationMin,
                        onSelected: (d) => setState(() => step.durationMin = d),
                        itemBuilder: (_) => [
                          for (final d in {..._durations, step.durationMin}.toList()..sort())
                            PopupMenuItem(
                              value: d,
                              child: Text(formatDuration(l, Duration(minutes: d))),
                            ),
                        ],
                        child: Chip(
                          avatar: const Icon(Icons.timelapse_rounded, size: 18),
                          label: Text(
                              formatDuration(l, Duration(minutes: step.durationMin))),
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: l.delete,
                        icon: const Icon(Icons.remove_circle_outline_rounded),
                        onPressed: () => setState(() {
                          _steps.removeAt(i).title.dispose();
                        }),
                      ),
                    ]),
                    TextField(
                      controller: step.title,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        hintText: l.routineStepHint,
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                      ),
                    ),
                  ]),
                ),
              ),
            OutlinedButton.icon(
              onPressed: _addStep,
              icon: const Icon(Icons.add_rounded),
              label: Text(l.routineAddStep),
            ),
          ],
        ),
      ),
    );
  }
}
