import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../app/providers.dart';
import '../../../app/ui/widgets.dart';
import '../../../core/database/app_database.dart';
import '../../../core/utils/date_display.dart';
import '../../../core/utils/ethiopian_calendar.dart';
import '../../../core/utils/local_date.dart';
import '../../../l10n/app_localizations.dart';
import '../../tasks/domain/scheduling.dart' show OccurrenceStatus;
import '../domain/period_key.dart';
import '../domain/special_day_math.dart';
import 'special_day_sheet.dart';

enum PlansTab { week, month, specialDays }

/// Weekly & monthly achievable goals plus yearly special-day reminders.
class PlansScreen extends ConsumerStatefulWidget {
  const PlansScreen({super.key, this.initialTab = PlansTab.week});

  final PlansTab initialTab;

  static Future<void> open(BuildContext context,
          {PlansTab initialTab = PlansTab.week}) =>
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => PlansScreen(initialTab: initialTab)),
      );

  @override
  ConsumerState<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends ConsumerState<PlansScreen> {
  late PlansTab _tab = widget.initialTab;
  int _weekOffset = 0;
  int _monthOffset = 0;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final ethiopian =
        ref.watch(userProvider).value?.calendarType == 'ethiopian';
    final location = ref.watch(locationProvider);
    final today = LocalDate.fromDateTime(tz.TZDateTime.now(location));

    final hasSpecialDays =
        (ref.watch(specialDaysProvider).value ?? const <SpecialDay>[])
            .isNotEmpty;

    return Scaffold(
      appBar: AppBar(title: Text(l.plansTitle)),
      floatingActionButton: _tab == PlansTab.specialDays && hasSpecialDays
          ? FloatingActionButton.extended(
              heroTag: 'plans-special-fab',
              onPressed: () => SpecialDaySheet.show(context),
              icon: const Icon(Icons.cake_rounded),
              label: Text(l.specialDayNew),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: PillToggle<PlansTab>(
              expand: true,
              value: _tab,
              options: {
                PlansTab.week: l.plansTabWeek,
                PlansTab.month: l.plansTabMonth,
                PlansTab.specialDays: l.plansTabSpecialDays,
              },
              onChanged: (t) => setState(() => _tab = t),
            ),
          ),
          Expanded(
            child: switch (_tab) {
              PlansTab.week => _GoalsView(
                  period: GoalPeriod.week,
                  anchor: PeriodKeys.shiftWeek(today, _weekOffset),
                  offset: _weekOffset,
                  ethiopian: ethiopian,
                  onShift: (delta) => setState(() => _weekOffset += delta),
                ),
              PlansTab.month => _GoalsView(
                  period: GoalPeriod.month,
                  anchor: PeriodKeys.shiftMonth(today, _monthOffset,
                      ethiopian: ethiopian),
                  offset: _monthOffset,
                  ethiopian: ethiopian,
                  onShift: (delta) => setState(() => _monthOffset += delta),
                ),
              PlansTab.specialDays =>
                _SpecialDaysView(today: today, ethiopian: ethiopian),
            },
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ goals tab

class _GoalsView extends ConsumerStatefulWidget {
  const _GoalsView({
    required this.period,
    required this.anchor,
    required this.offset,
    required this.ethiopian,
    required this.onShift,
  });

  final GoalPeriod period;
  final LocalDate anchor;
  final int offset;
  final bool ethiopian;
  final ValueChanged<int> onShift;

  @override
  ConsumerState<_GoalsView> createState() => _GoalsViewState();
}

class _GoalsViewState extends ConsumerState<_GoalsView> {
  final _controller = TextEditingController();
  bool _adding = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _periodKey => widget.period == GoalPeriod.week
      ? PeriodKeys.weekKey(widget.anchor)
      : PeriodKeys.monthKey(widget.anchor, ethiopian: widget.ethiopian);

  String _periodTitle(BuildContext context) {
    final locale = Localizations.localeOf(context).languageCode;
    if (widget.period == GoalPeriod.week) {
      final (start, end) = PeriodKeys.weekRange(widget.anchor);
      return '${formatShortDate(context, start, ethiopian: widget.ethiopian)} – '
          '${formatShortDate(context, end, ethiopian: widget.ethiopian)}';
    }
    if (widget.ethiopian) {
      final et = EthiopianDate.fromGregorian(widget.anchor);
      final name = locale == 'am'
          ? EthiopianDate.monthNamesAm[et.month - 1]
          : EthiopianDate.monthNamesEn[et.month - 1];
      return '$name ${et.year}';
    }
    return DateFormat.yMMMM(locale)
        .format(DateTime(widget.anchor.year, widget.anchor.month, 1));
  }

  Future<void> _add() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _adding) return;
    setState(() => _adding = true);
    try {
      await ref.read(goalsRepositoryProvider).addGoal(
            period: widget.period,
            periodKey: _periodKey,
            title: text,
          );
      _controller.clear();
      HapticFeedback.lightImpact();
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _edit(PeriodGoal goal) async {
    final l = AppLocalizations.of(context);
    final title = TextEditingController(text: goal.title);
    final notes = TextEditingController(text: goal.notes ?? '');
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (context) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              0,
              20,
              MediaQuery.viewInsetsOf(context).bottom + 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                        child: Text(l.goalsEdit,
                            style: Theme.of(context).textTheme.titleLarge)),
                    IconButton(
                      tooltip: l.delete,
                      icon: Icon(Icons.delete_outline_rounded,
                          color: Theme.of(context).colorScheme.error),
                      onPressed: () async {
                        await ref
                            .read(goalsRepositoryProvider)
                            .deleteGoal(goal.id);
                        if (context.mounted) Navigator.pop(context);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: title,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(labelText: l.goalsTitleLabel),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notes,
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(labelText: l.fieldNotes),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () async {
                    final next = title.text.trim();
                    if (next.isEmpty) return;
                    await ref.read(goalsRepositoryProvider).updateGoal(
                          id: goal.id,
                          title: next,
                          notes: notes.text,
                          categoryId: goal.categoryId,
                        );
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: Text(l.save),
                ),
              ],
            ),
          ),
        ),
      );
    } finally {
      title.dispose();
      notes.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final goals =
        ref.watch(periodGoalsProvider((period: widget.period, key: _periodKey)));

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
      children: [
        // Period header with progress ring and previous/next chevrons.
        SurfaceCard(
          child: Row(
            children: [
              IconButton(
                tooltip: l.previous,
                onPressed: () => widget.onShift(-1),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Expanded(
                child: Column(
                  children: [
                    if (widget.offset == 0)
                      Text(
                        widget.period == GoalPeriod.week
                            ? l.goalsWeekTitle
                            : l.goalsMonthTitle,
                        style: theme.textTheme.labelMedium
                            ?.copyWith(color: scheme.primary),
                      ),
                    Text(
                      _periodTitle(context),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium,
                    ),
                    if (goals case AsyncData(:final value)
                        when value.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          l.goalsProgress(
                            value.where((g) => g.completedAt != null).length,
                            value.length,
                          ),
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                  ],
                ),
              ),
              if (goals case AsyncData(:final value) when value.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: ProgressRing(
                    value: value.where((g) => g.completedAt != null).length /
                        value.length,
                    size: 40,
                    stroke: 5,
                    color: scheme.secondary,
                  ),
                ),
              IconButton(
                tooltip: l.next,
                onPressed: () => widget.onShift(1),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Quick-add input row.
        SurfaceCard(
          padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    hintText: l.goalsAddHint,
                    border: InputBorder.none,
                    filled: false,
                  ),
                  onSubmitted: (_) => _add(),
                ),
              ),
              IconButton.filled(
                tooltip: l.goalsAdd,
                onPressed: _adding ? null : _add,
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
        ),

        const SizedBox(height: 8),
        switch (goals) {
          AsyncData(:final value) when value.isEmpty => Padding(
              padding: const EdgeInsets.only(top: 24),
              child: EmptyState(
                icon: widget.period == GoalPeriod.week
                    ? Icons.view_week_rounded
                    : Icons.calendar_view_month_rounded,
                title: widget.period == GoalPeriod.week
                    ? l.goalsEmptyWeekTitle
                    : l.goalsEmptyMonthTitle,
                body: widget.period == GoalPeriod.week
                    ? l.goalsEmptyWeekBody
                    : l.goalsEmptyMonthBody,
              ),
            ),
          AsyncData(:final value) => _GoalSections(
              goals: value,
              onToggle: (g) => ref.read(goalsRepositoryProvider).toggleGoal(g),
              onTap: _edit,
            ),
          AsyncError(:final error) => Padding(
              padding: const EdgeInsets.all(24),
              child: Text('$error'),
            ),
          _ => const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
        },
      ],
    );
  }
}

class _GoalSections extends StatelessWidget {
  const _GoalSections({
    required this.goals,
    required this.onToggle,
    required this.onTap,
  });

  final List<PeriodGoal> goals;
  final ValueChanged<PeriodGoal> onToggle;
  final ValueChanged<PeriodGoal> onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final open = goals.where((g) => g.completedAt == null).toList();
    final done = goals.where((g) => g.completedAt != null).toList();

    Widget card(PeriodGoal g) {
      final isDone = g.completedAt != null;
      final theme = Theme.of(context);
      final scheme = theme.colorScheme;
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: SurfaceCard(
          padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
          onTap: () => onTap(g),
          child: Row(
            children: [
              CompletionCircle(
                status: isDone
                    ? OccurrenceStatus.done
                    : OccurrenceStatus.pending,
                color: isDone ? scheme.secondary : scheme.primary,
                onTap: () => onToggle(g),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      g.title,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        decoration: isDone ? TextDecoration.lineThrough : null,
                        color: isDone
                            ? scheme.onSurfaceVariant
                            : scheme.onSurface,
                      ),
                    ),
                    if (g.notes != null && g.notes!.isNotEmpty)
                      Text(
                        g.notes!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (open.isNotEmpty) ...[
          SectionLabel(l.goalsOpenSection),
          for (final g in open) card(g),
        ],
        if (done.isNotEmpty) ...[
          SectionLabel(l.goalsDoneSection),
          for (final g in done) card(g),
        ],
      ],
    );
  }
}

// ------------------------------------------------------------ special days tab

class _SpecialDaysView extends ConsumerWidget {
  const _SpecialDaysView({required this.today, required this.ethiopian});

  final LocalDate today;
  final bool ethiopian;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final items = ref.watch(specialDaysProvider);

    return switch (items) {
      AsyncData(:final value) when value.isEmpty => EmptyState(
          icon: Icons.cake_rounded,
          title: l.specialDayEmptyTitle,
          body: l.specialDayEmptyBody,
          action: FilledButton.icon(
            onPressed: () => SpecialDaySheet.show(context),
            icon: const Icon(Icons.add_rounded),
            label: Text(l.specialDayNew),
          ),
        ),
      AsyncData(:final value) => Builder(builder: (context) {
          final entries = [
            for (final s in value)
              (
                day: s,
                next: nextSpecialDayOccurrence(
                  ethiopian: s.calendarType == 'ethiopian',
                  month: s.month,
                  day: s.day,
                  startYear: s.startYear,
                  today: today,
                ),
              ),
          ]..sort((a, b) => a.next.daysUntil.compareTo(b.next.daysUntil));

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
            itemCount: entries.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) => _SpecialDayCard(
              specialDay: entries[i].day,
              next: entries[i].next,
            ),
          );
        }),
      AsyncError(:final error) => Center(child: Text('$error')),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }
}

class _SpecialDayCard extends StatelessWidget {
  const _SpecialDayCard({required this.specialDay, required this.next});

  final SpecialDay specialDay;
  final NextSpecialDay next;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final kind = SpecialDayKind.parse(specialDay.kind);
    final (IconData icon, Color color) = switch (kind) {
      SpecialDayKind.birthday => (Icons.cake_rounded, const Color(0xFFE0533D)),
      SpecialDayKind.anniversary => (
          Icons.favorite_rounded,
          const Color(0xFFD9468F)
        ),
      SpecialDayKind.other => (
          Icons.celebration_rounded,
          const Color(0xFF8A5CF5)
        ),
    };

    final countdown = switch (next.daysUntil) {
      0 => l.specialDayToday,
      1 => l.specialDayTomorrow,
      final d => l.specialDayInDays(d),
    };
    final milestone = switch (next.yearsCount) {
      null || <= 0 => null,
      final y => switch (kind) {
          SpecialDayKind.birthday => l.specialDayTurns(y),
          SpecialDayKind.anniversary => l.specialDayAnniversaryYear(y),
          SpecialDayKind.other => l.specialDayOtherYear(y),
        },
    };
    final isEt = specialDay.calendarType == 'ethiopian';
    final dateText = formatShortDate(context, next.date, ethiopian: isEt);

    return SurfaceCard(
      onTap: () => SpecialDaySheet.show(context, existing: specialDay),
      child: Row(
        children: [
          CategoryTile(color: color, icon: icon, size: 46),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  specialDay.title,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    dateText,
                    ?milestone,
                    if (specialDay.remindDaysBefore > 0)
                      l.specialDayRemindBefore(specialDay.remindDaysBefore),
                  ].join(' · '),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Pill(
            label: countdown,
            color: next.daysUntil == 0 ? scheme.onPrimary : color,
            background: next.daysUntil == 0 ? scheme.primary : null,
          ),
        ],
      ),
    );
  }
}

/// Compact summary strip on Today showing this week's & month's progress and
/// tapping straight into [PlansScreen].
class GoalsSummaryStrip extends ConsumerWidget {
  const GoalsSummaryStrip({super.key, required this.day});

  final LocalDate day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final ethiopian =
        ref.watch(userProvider).value?.calendarType == 'ethiopian';
    final weekKey = PeriodKeys.weekKey(day);
    final monthKey = PeriodKeys.monthKey(day, ethiopian: ethiopian);
    final weekGoals = ref
            .watch(periodGoalsProvider((period: GoalPeriod.week, key: weekKey)))
            .value ??
        const <PeriodGoal>[];
    final monthGoals = ref
            .watch(
                periodGoalsProvider((period: GoalPeriod.month, key: monthKey)))
            .value ??
        const <PeriodGoal>[];
    final specialDays =
        ref.watch(specialDaysProvider).value ?? const <SpecialDay>[];
    final upcoming = specialDays
        .map((s) => (
              day: s,
              next: nextSpecialDayOccurrence(
                ethiopian: s.calendarType == 'ethiopian',
                month: s.month,
                day: s.day,
                startYear: s.startYear,
                today: day,
              ),
            ))
        .where((e) => e.next.daysUntil <= 14)
        .toList()
      ..sort((a, b) => a.next.daysUntil.compareTo(b.next.daysUntil));

    final weekDone = weekGoals.where((g) => g.completedAt != null).length;
    final monthDone = monthGoals.where((g) => g.completedAt != null).length;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _Chip(
              icon: Icons.view_week_rounded,
              color: scheme.primary,
              label: weekGoals.isEmpty
                  ? l.plansTabWeek
                  : '${l.plansTabWeek} $weekDone/${weekGoals.length}',
              onTap: () => PlansScreen.open(context, initialTab: PlansTab.week),
            ),
            const SizedBox(width: 8),
            _Chip(
              icon: Icons.calendar_view_month_rounded,
              color: const Color(0xFF8A5CF5),
              label: monthGoals.isEmpty
                  ? l.plansTabMonth
                  : '${l.plansTabMonth} $monthDone/${monthGoals.length}',
              onTap: () =>
                  PlansScreen.open(context, initialTab: PlansTab.month),
            ),
            const SizedBox(width: 8),
            _Chip(
              icon: Icons.cake_rounded,
              color: const Color(0xFFE0533D),
              label: upcoming.isEmpty
                  ? l.plansTabSpecialDays
                  : '${upcoming.first.day.title} · '
                      '${upcoming.first.next.daysUntil == 0 ? l.specialDayToday : (upcoming.first.next.daysUntil == 1 ? l.specialDayTomorrow : l.specialDayInDays(upcoming.first.next.daysUntil))}',
              onTap: () =>
                  PlansScreen.open(context, initialTab: PlansTab.specialDays),
            ),
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
