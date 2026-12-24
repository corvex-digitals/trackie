import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../app/providers.dart';
import '../../../app/ui/widgets.dart';
import '../../../core/utils/calendar_month.dart';
import '../../../core/utils/date_display.dart';
import '../../../core/utils/local_date.dart';
import '../../../l10n/app_localizations.dart';
import '../../categories/domain/category_style.dart';
import '../domain/insights.dart';
import '../domain/monthly_achievements.dart';
import 'monthly_recap_screen.dart';

/// Completion rate, streaks, time per category and most-missed tasks
/// (FR-17), computed from the tracked history on this device.
class InsightsScreen extends ConsumerStatefulWidget {
  const InsightsScreen({super.key});

  @override
  ConsumerState<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends ConsumerState<InsightsScreen> {
  int _periodDays = 7;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final insights = ref.watch(insightsProvider(_periodDays));
    final location = ref.watch(locationProvider);
    final ethiopian =
        ref.watch(userProvider).value?.calendarType == 'ethiopian';
    final today = LocalDate.fromDateTime(tz.TZDateTime.now(location));
    final currentMonth = CalendarMonth.containing(today, ethiopian: ethiopian);
    final recap = ref.watch(monthlyAchievementProvider(currentMonth)).value;
    final endOfMonth = isEndOfMonthWindow(today, ethiopian: ethiopian);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          children: [
            ScreenHeader(
              title: l.tabInsights,
              padding: const EdgeInsets.fromLTRB(4, 12, 0, 12),
            ),
            _MonthlyRecapCard(
              month: currentMonth,
              achievement: recap,
              highlight: endOfMonth,
            ),
            const SizedBox(height: 14),
            PillToggle<int>(
              expand: true,
              options: {7: l.insightsWeek, 30: l.insightsMonth},
              value: _periodDays,
              onChanged: (v) => setState(() => _periodDays = v),
            ),
            const SizedBox(height: 16),
            ...switch (insights) {
              AsyncData(:final value) when value.isEmpty && value.currentStreak == 0 => [
                  SizedBox(
                    height: 380,
                    child: EmptyState(
                      icon: Icons.insights_rounded,
                      body: l.insightsEmpty,
                    ),
                  ),
                ],
              AsyncData(:final value) => _sections(context, value),
              AsyncError(:final error) => [Text('$error')],
              _ => const [
                  Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ],
            },
          ],
        ),
      ),
    );
  }

  List<Widget> _sections(BuildContext context, Insights i) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final rate = i.completionRate;

    return [
      SurfaceCard(
        padding: const EdgeInsets.all(18),
        child: Row(children: [
          ProgressRing(
            value: rate ?? 0,
            size: 104,
            stroke: 10,
            color: scheme.secondary,
            child: Text(rate == null ? '–' : '${(rate * 100).round()}%',
                style: theme.textTheme.headlineMedium),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.insightsCompletion, style: theme.textTheme.titleMedium),
                const SizedBox(height: 6),
                Text(l.insightsCounts(i.done, i.skipped, i.missed),
                    style: theme.textTheme.bodyMedium),
                const SizedBox(height: 6),
                Text(l.insightsCompletionHint, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(
          child: _StatTile(
            icon: Icons.local_fire_department_rounded,
            color: i.currentStreak > 0 ? const Color(0xFFF07A2E) : scheme.outline,
            value: l.insightsDays(i.currentStreak),
            label: l.insightsStreak,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _StatTile(
            icon: Icons.emoji_events_rounded,
            color: const Color(0xFFE0A526),
            value: l.insightsDays(i.bestStreak),
            label: l.insightsBestLabel,
          ),
        ),
      ]),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
        child: Text(l.insightsStreakHint, style: theme.textTheme.bodySmall),
      ),
      SectionLabel(l.insightsLast7Days),
      SurfaceCard(child: _WeekBars(days: i.lastWeek)),
      if (i.timeByCategory.isNotEmpty) ...[
        SectionLabel(l.insightsTimeByCategory),
        SurfaceCard(
          child: Column(children: [
            for (final c in i.timeByCategory)
              _CategoryBar(
                category: c,
                fraction: c.minutes / i.timeByCategory.first.minutes,
              ),
          ]),
        ),
      ],
      if (i.mostMissed.isNotEmpty) ...[
        SectionLabel(l.insightsMostMissed),
        SurfaceCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            for (final t in i.mostMissed)
              ListTile(
                leading: CategoryTile(
                    color: scheme.error, icon: Icons.event_busy_rounded, size: 36),
                title: Text(t.title, style: theme.textTheme.titleSmall),
                trailing: Text(l.insightsMissedTimes(t.count),
                    style: theme.textTheme.labelMedium
                        ?.copyWith(color: scheme.error)),
              ),
          ]),
        ),
      ],
    ];
  }
}

class _MonthlyRecapCard extends StatelessWidget {
  const _MonthlyRecapCard({
    required this.month,
    required this.achievement,
    required this.highlight,
  });

  final CalendarMonth month;
  final MonthlyAchievement? achievement;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final a = achievement;
    final monthName = formatMonthTitle(context, month);
    final subtitle = a == null || a.isEmpty
        ? l.recapCardEmpty
        : l.recapCardSummary(a.done, a.bestStreak);

    final bg = highlight ? scheme.primaryContainer : scheme.surfaceContainerLow;
    final titleColor = highlight ? scheme.onPrimaryContainer : scheme.onSurface;
    final bodyColor = highlight
        ? scheme.onPrimaryContainer.withValues(alpha: 0.8)
        : scheme.onSurfaceVariant;

    return SurfaceCard(
      color: bg,
      padding: const EdgeInsets.all(14),
      onTap: () => MonthlyRecapScreen.open(context, initialAnchor: month.first),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.asset(
              'assets/branding/trackie-icon-1024.png',
              width: 44,
              height: 44,
              filterQuality: FilterQuality.high,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  highlight
                      ? l.recapEndOfMonthTitle(monthName)
                      : l.recapCardTitle(monthName),
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: titleColor,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(color: bodyColor),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Pill(
            label: l.recapShareShort,
            color: highlight ? scheme.onPrimary : scheme.primary,
            background: highlight ? scheme.primary : scheme.primaryContainer,
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
  });
  final IconData icon;
  final Color color;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CategoryTile(color: color, icon: icon, size: 38),
          const SizedBox(height: 12),
          Text(value, style: theme.textTheme.headlineSmall),
          Text(label, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}

/// Seven rounded columns: the full height of each is that day's tracked
/// tasks, the filled part those done. Today is highlighted.
class _WeekBars extends StatelessWidget {
  const _WeekBars({required this.days});
  final List<DayStat> days;

  static const _height = 110.0;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context).languageCode;
    final maxTotal = days.fold(1, (m, d) => d.total > m ? d.total : m);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final (index, d) in days.indexed)
          Expanded(
            child: Builder(builder: (context) {
              final isToday = index == days.length - 1;
              final dayName = DateFormat.E(locale)
                  .format(DateTime(d.date.year, d.date.month, d.date.day));
              return Semantics(
                label: l.insightsDaySummary(dayName, d.done, d.total),
                child: ExcludeSemantics(
                  child: Column(children: [
                    Text(d.total == 0 ? '' : '${d.done}',
                        style: theme.textTheme.labelSmall
                            ?.copyWith(color: scheme.onSurfaceVariant)),
                    const SizedBox(height: 4),
                    SizedBox(
                      height: _height,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Container(
                          width: 22,
                          height: d.total == 0 ? 6 : _height * d.total / maxTotal,
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          alignment: Alignment.bottomCenter,
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: _height * d.done / maxTotal),
                            duration: const Duration(milliseconds: 500),
                            curve: Curves.easeOutCubic,
                            builder: (context, h, _) => Container(
                              height: h,
                              decoration: BoxDecoration(
                                color: isToday ? scheme.primary : scheme.secondary,
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(dayName,
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: isToday ? scheme.primary : scheme.onSurfaceVariant,
                        )),
                  ]),
                ),
              );
            }),
          ),
      ],
    );
  }
}

class _CategoryBar extends StatelessWidget {
  const _CategoryBar({required this.category, required this.fraction});
  final CategoryTime category;
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final color = category.color == null
        ? theme.colorScheme.outline
        : CategoryStyle.color(category.color!);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(category.name ?? l.insightsNoCategory,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall),
            ),
            Text(formatDuration(l, Duration(minutes: category.minutes)),
                style: theme.textTheme.labelMedium
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ]),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: fraction,
              color: color,
              minHeight: 10,
            ),
          ),
        ],
      ),
    );
  }
}
