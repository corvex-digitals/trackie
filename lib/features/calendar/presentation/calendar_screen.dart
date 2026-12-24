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
import '../../observances/domain/observances.dart';
import '../../observances/presentation/observance_strip.dart';
import '../../tasks/data/task_repository.dart';
import '../../tasks/presentation/occurrence_actions.dart';
import '../../tasks/presentation/occurrence_sheet.dart';
import '../../tasks/presentation/task_editor_screen.dart';
import 'day_screen.dart';

enum _View { week, month }

/// Calendar tab (FR-12): a month grid with the selected day's agenda below
/// it, or a week as a list of days. The month grid follows the chosen
/// calendar, so in Ethiopian mode it shows Ethiopian months, including the
/// 5/6-day Pagume (FR-20).
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  _View _view = _View.month;

  /// The selected day; null = today. The period shown always contains it.
  LocalDate? _selected;

  LocalDate _today(tz.Location location) =>
      LocalDate.fromDateTime(tz.TZDateTime.now(location));

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final location = ref.watch(locationProvider);
    final ethiopian = ref.watch(userProvider).value?.calendarType == 'ethiopian';
    final showBoth = ref.watch(dualCalendarProvider).value ?? true;
    final today = _today(location);
    final selected = _selected ?? today;

    late final LocalDate from;
    late final LocalDate to;
    late final String title;
    late final String? subtitle;
    late final LocalDate Function(int step) shift;
    CalendarMonth? month;

    if (_view == _View.week) {
      from = selected.startOfWeek;
      to = from.addDays(6);
      title = '${formatShortDate(context, from, ethiopian: ethiopian)} – '
          '${formatShortDate(context, to, ethiopian: ethiopian)}';
      subtitle = showBoth
          ? '${formatShortDate(context, from, ethiopian: !ethiopian)} – '
              '${formatShortDate(context, to, ethiopian: !ethiopian)}'
          : null;
      shift = (step) => selected.addDays(7 * step);
    } else {
      month = CalendarMonth.containing(selected, ethiopian: ethiopian);
      from = month.first;
      to = month.last;
      title = formatMonthTitle(context, month);
      subtitle = showBoth
          ? formatSecondaryMonthRange(
              context,
              from,
              to,
              primaryEthiopian: ethiopian,
            )
          : null;
      shift = (step) {
        final target = step < 0 ? month!.previous : month!.next;
        // Keep today selected when moving back to its month.
        return today.isBefore(target.first) || today.isAfter(target.last)
            ? target.first
            : today;
      };
    }

    final occurrences = ref.watch(rangeOccurrencesProvider((from: from, to: to)));
    final byDay = <LocalDate, List<OccurrenceView>>{};
    for (final o in occurrences.value ?? const <OccurrenceView>[]) {
      final day = LocalDate.fromDateTime(
          tz.TZDateTime.from(o.occurrence.scheduledStart, location));
      byDay.putIfAbsent(day, () => []).add(o);
    }

    void select(LocalDate d) => setState(() => _selected = d == today ? null : d);

    return Scaffold(
      floatingActionButton: FloatingActionButton(
        heroTag: 'calendar-fab',
        tooltip: l.newTask,
        onPressed: () => TaskEditorScreen.open(context, initialDate: selected),
        child: const Icon(Icons.add_rounded, size: 28),
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            ScreenHeader(
              eyebrow: l.tabCalendar,
              title: title,
              subtitle: subtitle,
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                _RoundIconButton(
                  tooltip: l.plansTitle,
                  icon: Icons.flag_rounded,
                  onPressed: () => PlansScreen.open(context),
                ),
                const SizedBox(width: 6),
                _RoundIconButton(
                  tooltip: l.previous,
                  icon: Icons.chevron_left_rounded,
                  onPressed: () => select(shift(-1)),
                ),
                const SizedBox(width: 6),
                _RoundIconButton(
                  tooltip: l.next,
                  icon: Icons.chevron_right_rounded,
                  onPressed: () => select(shift(1)),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(children: [
                PillToggle<_View>(
                  options: {_View.week: l.viewWeek, _View.month: l.viewMonth},
                  value: _view,
                  onChanged: (v) => setState(() => _view = v),
                ),
                const Spacer(),
                if (selected != today)
                  TextButton.icon(
                    onPressed: () => setState(() => _selected = null),
                    icon: const Icon(Icons.today_rounded, size: 18),
                    label: Text(l.goToToday),
                  ),
              ]),
            ),
            Expanded(
              child: occurrences.hasError
                  ? Center(child: Text('${occurrences.error}'))
                  : _view == _View.week
                      ? _WeekView(
                          from: from,
                          today: today,
                          byDay: byDay,
                          ethiopian: ethiopian,
                          showBoth: showBoth,
                          location: location,
                        )
                      : _MonthView(
                          month: month!,
                          layers: ref.watch(calendarLayersProvider),
                          today: today,
                          selected: selected,
                          byDay: byDay,
                          showBoth: showBoth,
                          location: location,
                          onSelect: (d) => d == selected
                              ? DayScreen.open(context, d)
                              : select(d),
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });
  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton.filledTonal(
        tooltip: tooltip,
        style: IconButton.styleFrom(
          backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
        ),
        onPressed: () {
          HapticFeedback.selectionClick();
          onPressed();
        },
        icon: Icon(icon),
      );
}

/// One task in an agenda list: colour bar, title, time and status circle.
class _AgendaRow extends StatelessWidget {
  const _AgendaRow({required this.item, required this.location});
  final OccurrenceView item;
  final tz.Location location;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = categoryColor(context, item.category);
    final start = tz.TZDateTime.from(item.occurrence.scheduledStart, location);
    final end = tz.TZDateTime.from(item.occurrence.scheduledEnd, location);
    final meta = [
      if (item.task.isAllDay)
        l.allDay
      else
        l.timeRange(formatTime(context, start), formatTime(context, end)),
      if (!item.isProjected) statusLabel(l, item.status),
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SurfaceCard(
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        radius: 16,
        onTap: () => OccurrenceSheet.show(context, item),
        child: Row(children: [
          Container(
            width: 4,
            height: 36,
            decoration: BoxDecoration(
                color: color, borderRadius: BorderRadius.circular(2)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.task.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall),
                const SizedBox(height: 2),
                Text(meta, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          if (!item.isProjected)
            Padding(
              padding: const EdgeInsets.all(6),
              child: CompletionCircle(status: item.status, color: color, size: 20),
            )
          else
            Icon(Icons.repeat_rounded, size: 18, color: scheme.outline),
        ]),
      ),
    );
  }
}

class _WeekView extends StatelessWidget {
  const _WeekView({
    required this.from,
    required this.today,
    required this.byDay,
    required this.ethiopian,
    required this.showBoth,
    required this.location,
  });

  final LocalDate from;
  final LocalDate today;
  final Map<LocalDate, List<OccurrenceView>> byDay;
  final bool ethiopian;
  final bool showBoth;
  final tz.Location location;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context).languageCode;

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
      itemCount: 7,
      itemBuilder: (context, i) {
        final day = from.addDays(i);
        final items = byDay[day] ?? const [];
        final isToday = day == today;
        final number =
            ethiopian ? EthiopianDate.fromGregorian(day).day : day.day;
        final otherNumber =
            showBoth ? secondaryDayNumber(day, primaryEthiopian: ethiopian) : null;
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                button: true,
                label: showBoth
                    ? '${formatLongDate(context, day, ethiopian: ethiopian)}, '
                        '${formatShortDate(context, day, ethiopian: !ethiopian)}'
                    : formatLongDate(context, day, ethiopian: ethiopian),
                child: ExcludeSemantics(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => DayScreen.open(context, day),
                    child: Container(
                      width: showBoth ? 56 : 52,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: isToday ? scheme.primary : Colors.transparent,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(children: [
                        Text(
                          DateFormat.E(locale)
                              .format(DateTime(day.year, day.month, day.day)),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: isToday
                                ? scheme.onPrimary.withValues(alpha: 0.8)
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                        Text('$number',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                              height: 1.05,
                              color: isToday ? scheme.onPrimary : null,
                            )),
                        if (otherNumber != null)
                          Text(
                            '$otherNumber',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: isToday
                                  ? scheme.onPrimary.withValues(alpha: 0.78)
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                      ]),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ObservanceStrip(
                      day: day,
                      padding: const EdgeInsets.only(top: 6, bottom: 6),
                    ),
                    if (items.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(l.noTasks,
                            style: theme.textTheme.bodyMedium
                                ?.copyWith(color: scheme.outline)),
                      )
                    else
                      for (final item in items)
                        _AgendaRow(item: item, location: location),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MonthView extends StatelessWidget {
  const _MonthView({
    required this.month,
    required this.layers,
    required this.today,
    required this.selected,
    required this.byDay,
    required this.showBoth,
    required this.location,
    required this.onSelect,
  });

  final CalendarMonth month;
  final Set<CalendarLayer> layers;
  final LocalDate today;
  final LocalDate selected;
  final Map<LocalDate, List<OccurrenceView>> byDay;
  final bool showBoth;
  final tz.Location location;
  final ValueChanged<LocalDate> onSelect;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final cells = month.gridCells();
    final weekdays = weekdayInitials(context);
    final agenda = byDay[selected] ?? const <OccurrenceView>[];

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 120),
      children: [
        SurfaceCard(
          padding: const EdgeInsets.fromLTRB(6, 12, 6, 6),
          child: Column(children: [
            ExcludeSemantics(
              child: Row(children: [
                for (final w in weekdays)
                  Expanded(
                    child: Center(
                      child: Text(w,
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                          style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant)),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 6),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                childAspectRatio: showBoth ? 0.76 : 0.9,
              ),
              itemCount: cells.length,
              itemBuilder: (context, i) {
                final day = cells[i];
                if (day == null) return const SizedBox.shrink();
                final observances = observancesOn(day, layers);
                return _DayCell(
                  holiday:
                      observances.any((o) => o.kind == ObservanceKind.holiday),
                  fast: observances.any((o) => o.kind == ObservanceKind.fast),
                  dayNumber: month.dayOf(day),
                  secondaryDayNumber: showBoth
                      ? secondaryDayNumber(
                          day,
                          primaryEthiopian: month.ethiopian,
                        )
                      : null,
                  isToday: day == today,
                  isSelected: day == selected,
                  items: byDay[day] ?? const [],
                  onTap: () => onSelect(day),
                  semanticDate: showBoth
                      ? '${formatLongDate(context, day, ethiopian: month.ethiopian)}, '
                          '${formatShortDate(context, day, ethiopian: !month.ethiopian)}'
                      : formatLongDate(context, day, ethiopian: month.ethiopian),
                );
              },
            ),
          ]),
        ),
        SectionLabel(
          showBoth
              ? '${formatLongDate(context, selected, ethiopian: month.ethiopian)}\n'
                  '${formatShortDate(context, selected, ethiopian: !month.ethiopian)}'
              : formatLongDate(context, selected, ethiopian: month.ethiopian),
          padding: const EdgeInsets.fromLTRB(4, 20, 0, 8),
          trailing: TextButton(
            onPressed: () => DayScreen.open(context, selected),
            child: Text(l.openDay),
          ),
        ),
        ObservanceStrip(
          day: selected,
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
        ),
        if (agenda.isEmpty)
          SurfaceCard(
            child: Row(children: [
              Icon(Icons.event_available_rounded,
                  color: theme.colorScheme.outline),
              const SizedBox(width: 12),
              Text(l.noTasks,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ]),
          )
        else
          for (final item in agenda) _AgendaRow(item: item, location: location),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    this.holiday = false,
    this.fast = false,
    required this.dayNumber,
    required this.secondaryDayNumber,
    required this.isToday,
    required this.isSelected,
    required this.items,
    required this.onTap,
    required this.semanticDate,
  });

  /// Public holiday: the number is shown in red, as on printed Ethiopian
  /// calendars.
  final bool holiday;

  /// Fasting day: a short bar under the number.
  final bool fast;
  final int dayNumber;
  final int? secondaryDayNumber;
  final bool isToday;
  final bool isSelected;
  final List<OccurrenceView> items;
  final VoidCallback onTap;
  final String semanticDate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l = AppLocalizations.of(context);
    final shown = items.take(3).toList();

    final Color? bg = isSelected ? scheme.onSurface : null;
    final Color fg = isSelected
        ? scheme.surface
        : holiday
            ? scheme.error
            : isToday
                ? scheme.primary
                : scheme.onSurface;

    return Semantics(
      button: true,
      selected: isSelected,
      label: '$semanticDate, ${items.isEmpty ? l.noTasks : '${items.length}'}',
      child: ExcludeSemantics(
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: secondaryDayNumber != null ? 38 : 34,
                height: secondaryDayNumber != null ? 40 : 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: secondaryDayNumber != null
                      ? BorderRadius.circular(12)
                      : null,
                  shape: secondaryDayNumber != null
                      ? BoxShape.rectangle
                      : BoxShape.circle,
                  border: isToday && !isSelected
                      ? Border.all(color: scheme.primary, width: 1.5)
                      : null,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$dayNumber',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        height: 1.0,
                        color: fg,
                        fontWeight: isToday || isSelected
                            ? FontWeight.w800
                            : FontWeight.w600,
                      ),
                    ),
                    if (secondaryDayNumber != null) ...[
                      const SizedBox(height: 1),
                      Text(
                        '$secondaryDayNumber',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 9.5,
                          height: 1.0,
                          fontWeight: FontWeight.w600,
                          color: isSelected
                              ? scheme.surface.withValues(alpha: 0.72)
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Container(
                width: 12,
                height: 2,
                margin: const EdgeInsets.only(top: 2),
                decoration: BoxDecoration(
                  color: fast ? scheme.secondary : Colors.transparent,
                  borderRadius: BorderRadius.circular(1),
                ),
              ),
              const SizedBox(height: 2),
              SizedBox(
                height: 6,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final item in shown)
                      Container(
                        width: 5,
                        height: 5,
                        margin: const EdgeInsets.symmetric(horizontal: 1.5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: categoryColor(context, item.category),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
