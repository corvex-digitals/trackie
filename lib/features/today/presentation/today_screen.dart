import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../app/providers.dart';
import '../../../app/ui/widgets.dart';
import '../../../core/utils/calendar_month.dart';
import '../../../core/utils/date_display.dart';
import '../../../core/utils/ethiopian_calendar.dart';
import '../../../core/utils/local_date.dart';
import '../../../l10n/app_localizations.dart';
import '../../goals/presentation/plans_screen.dart';
import '../../insights/domain/monthly_achievements.dart';
import '../../insights/presentation/monthly_recap_screen.dart';
import '../../observances/presentation/observance_strip.dart';
import '../../tasks/data/task_repository.dart';
import '../../tasks/domain/scheduling.dart';
import '../../tasks/presentation/occurrence_sheet.dart';
import '../../tasks/presentation/quick_add_sheet.dart';
import '../../tasks/presentation/task_editor_screen.dart';
import 'day_timeline.dart';

/// Today tab (FR-12): the day's progress, a week strip to look at nearby
/// days, the next task, and the day's timeline.
class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key});

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen> {
  late final Timer _ticker;

  /// The day shown; null follows today (and rolls over at midnight).
  LocalDate? _selected;

  @override
  void initState() {
    super.initState();
    // Refreshes the next-up card and rolls over to the next day at midnight.
    _ticker = Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  void _select(LocalDate day, LocalDate today) =>
      setState(() => _selected = day == today ? null : day);

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    final location = ref.watch(locationProvider);
    final now = tz.TZDateTime.now(location);
    final today = LocalDate.fromDateTime(now);
    final day = _selected ?? today;
    final ethiopian = ref.watch(userProvider).value?.calendarType == 'ethiopian';
    final occurrences = ref.watch(dayOccurrencesProvider(day));
    final weekStart = day.startOfWeek;
    final week = ref.watch(
        rangeOccurrencesProvider((from: weekStart, to: weekStart.addDays(6))));

    final weekday =
        DateFormat.EEEE(locale).format(DateTime(day.year, day.month, day.day));
    final title = switch (day.epochDay - today.epochDay) {
      0 => l.tabToday,
      1 => l.tomorrow,
      -1 => l.yesterday,
      _ => weekday,
    };
    final eyebrow = '$weekday · ${formatShortDate(context, day, ethiopian: ethiopian)}';

    final items = occurrences.value ?? const <OccurrenceView>[];
    final tracked = items.where((i) => !i.isProjected).toList();
    final done = tracked.where((i) => i.status == OccurrenceStatus.done).length;
    final currentMonth = CalendarMonth.containing(today, ethiopian: ethiopian);
    final monthSlug = monthlyRecapFileSlug(currentMonth);
    final dismissedSlug = ref.watch(monthlyRecapDismissedProvider).value;
    final showRecapPrompt = day == today &&
        isEndOfMonthWindow(today, ethiopian: ethiopian) &&
        dismissedSlug != monthSlug;

    return Scaffold(
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FloatingActionButton.small(
            heroTag: 'today-quick-add',
            tooltip: l.quickAddTitle,
            onPressed: () => QuickAddSheet.show(context, day: day),
            child: const Icon(Icons.bolt_rounded),
          ),
          const SizedBox(height: 12),
          FloatingActionButton(
            heroTag: 'today-fab',
            tooltip: l.newTask,
            onPressed: () => TaskEditorScreen.open(context, initialDate: day),
            child: const Icon(Icons.add_rounded, size: 28),
          ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            ScreenHeader(
              eyebrow: eyebrow,
              title: title,
              trailing: tracked.isEmpty
                  ? null
                  : Semantics(
                      label: l.tasksDoneOf(done, tracked.length),
                      child: ExcludeSemantics(
                        child: ProgressRing(
                          value: done / tracked.length,
                          size: 58,
                          stroke: 6,
                          color: Theme.of(context).colorScheme.secondary,
                          child: Text('$done/${tracked.length}',
                              style: Theme.of(context).textTheme.labelLarge),
                        ),
                      ),
                    ),
            ),
            WeekStrip(
              selected: day,
              today: today,
              ethiopian: ethiopian,
              busyDays: {
                for (final o in week.value ?? const <OccurrenceView>[])
                  LocalDate.fromDateTime(
                      tz.TZDateTime.from(o.occurrence.scheduledStart, location)),
              },
              onSelect: (d) => _select(d, today),
            ),
            ObservanceStrip(day: day),
            GoalsSummaryStrip(day: day),
            if (showRecapPrompt)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
                child: SurfaceCard(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                  onTap: () async {
                    await ref
                        .read(goalsRepositoryProvider)
                        .dismissRecapPrompt(monthSlug);
                    if (context.mounted) {
                      await MonthlyRecapScreen.open(context,
                          initialAnchor: currentMonth.first);
                    }
                  },
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.asset(
                          'assets/branding/trackie-icon-1024.png',
                          width: 28,
                          height: 28,
                          filterQuality: FilterQuality.high,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          l.recapEndOfMonthTitle(
                              formatMonthTitle(context, currentMonth)),
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                      ),
                      IconButton(
                        tooltip: l.cancel,
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () => ref
                            .read(goalsRepositoryProvider)
                            .dismissRecapPrompt(monthSlug),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 6),
            Expanded(
              child: switch (occurrences) {
                AsyncData(:final value) when value.isEmpty => EmptyState(
                    icon: day == today
                        ? Icons.wb_sunny_rounded
                        : Icons.event_available_rounded,
                    title: day == today ? l.emptyTodayTitle : l.noTasks,
                    body: day == today ? l.emptyTodayBody : l.emptyDayBody,
                    action: FilledButton.icon(
                      onPressed: () =>
                          TaskEditorScreen.open(context, initialDate: day),
                      icon: const Icon(Icons.add_rounded),
                      label: Text(l.planDay),
                    ),
                  ),
                AsyncData(:final value) => DayTimeline(
                    key: ValueKey(day),
                    items: value,
                    day: day,
                    location: location,
                    leading: [
                      if (day == today)
                        _NextUpCard(items: value, now: now, location: location),
                    ],
                  ),
                AsyncError(:final error) => Center(child: Text('$error')),
                _ => const Center(child: CircularProgressIndicator()),
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Seven days of the selected day's week. Tap a day to show it, swipe to
/// move a week.
class WeekStrip extends StatelessWidget {
  const WeekStrip({
    super.key,
    required this.selected,
    required this.today,
    required this.ethiopian,
    required this.busyDays,
    required this.onSelect,
  });

  final LocalDate selected;
  final LocalDate today;
  final bool ethiopian;
  final Set<LocalDate> busyDays;
  final ValueChanged<LocalDate> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final names = weekdayInitials(context);
    final start = selected.startOfWeek;

    return GestureDetector(
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v.abs() < 200) return;
        HapticFeedback.selectionClick();
        onSelect(selected.addDays(v < 0 ? 7 : -7));
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: _DayPill(
                  name: names[i],
                  number: ethiopian
                      ? EthiopianDate.fromGregorian(start.addDays(i)).day
                      : start.addDays(i).day,
                  selected: start.addDays(i) == selected,
                  isToday: start.addDays(i) == today,
                  busy: busyDays.contains(start.addDays(i)),
                  semantic: formatLongDate(context, start.addDays(i),
                      ethiopian: ethiopian),
                  onTap: () => onSelect(start.addDays(i)),
                  scheme: scheme,
                  theme: theme,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DayPill extends StatelessWidget {
  const _DayPill({
    required this.name,
    required this.number,
    required this.selected,
    required this.isToday,
    required this.busy,
    required this.semantic,
    required this.onTap,
    required this.scheme,
    required this.theme,
  });

  final String name;
  final int number;
  final bool selected;
  final bool isToday;
  final bool busy;
  final String semantic;
  final VoidCallback onTap;
  final ColorScheme scheme;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final fg = selected
        ? scheme.surface
        : isToday
            ? scheme.primary
            : scheme.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      label: semantic,
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Material(
            color: selected ? scheme.onSurface : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(children: [
                  Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: selected
                            ? scheme.surface.withValues(alpha: 0.7)
                            : scheme.onSurfaceVariant,
                      )),
                  const SizedBox(height: 4),
                  Text('$number',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: fg,
                        fontWeight: FontWeight.w800,
                      )),
                  const SizedBox(height: 4),
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: busy
                          ? (selected ? scheme.primary : scheme.outline)
                          : Colors.transparent,
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The next (or current) task, with how long until it starts.
class _NextUpCard extends StatelessWidget {
  const _NextUpCard({required this.items, required this.now, required this.location});
  final List<OccurrenceView> items;
  final DateTime now;
  final tz.Location location;

  @override
  Widget build(BuildContext context) {
    final next = items
        .where((i) =>
            !i.task.isAllDay &&
            i.status == OccurrenceStatus.pending &&
            i.occurrence.scheduledEnd.isAfter(now))
        .firstOrNull;
    if (next == null) return const SizedBox.shrink();

    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final start = tz.TZDateTime.from(next.occurrence.scheduledStart, location);
    final end = tz.TZDateTime.from(next.occurrence.scheduledEnd, location);
    final untilStart = next.occurrence.scheduledStart.difference(now);
    final when = untilStart.isNegative
        ? l.inProgress
        : l.startsIn(formatDuration(
            l, Duration(minutes: (untilStart.inSeconds / 60).ceil())));

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: SurfaceCard(
        color: scheme.inverseSurface,
        onTap: () => OccurrenceSheet.show(context, next),
        child: Row(children: [
          CategoryTile(
              category: next.category,
              color: categoryColor(context, next.category),
              size: 46),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${l.nextUp} · $when',
                    style: theme.textTheme.labelMedium
                        ?.copyWith(color: scheme.inversePrimary)),
                const SizedBox(height: 2),
                Text(next.task.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium
                        ?.copyWith(color: scheme.onInverseSurface)),
                Text(l.timeRange(formatTime(context, start), formatTime(context, end)),
                    style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onInverseSurface.withValues(alpha: 0.7))),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: scheme.onInverseSurface),
        ]),
      ),
    );
  }
}
