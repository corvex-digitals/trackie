import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../app/providers.dart';
import '../../../app/ui/widgets.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/team_stats.dart';

/// The team's record (manager) or the member's own record, for a chosen
/// period.
class TeamPerformance extends ConsumerStatefulWidget {
  const TeamPerformance({super.key, this.onlyMemberId, this.onRemove});

  /// Show just this member (a member's own view).
  final String? onlyMemberId;

  /// Manager: remove a member from the team.
  final void Function(String memberId, String name)? onRemove;

  @override
  ConsumerState<TeamPerformance> createState() => _TeamPerformanceState();
}

class _TeamPerformanceState extends ConsumerState<TeamPerformance> {
  StatsPeriod _period = StatsPeriod.month;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final team = ref.watch(teamProvider).value;
    final members = ref.watch(teamMembersProvider).value ?? const [];
    final assignments = ref.watch(teamAssignmentsProvider).value ?? const [];
    final now = tz.TZDateTime.now(ref.watch(locationProvider));
    final emails = {for (final m in members) m.id: m.email};

    final everyone = computeTeamStats(
      assignments,
      [
        for (final m in members)
          if (widget.onlyMemberId == null
              ? m.id != team?.memberId
              : m.id == widget.onlyMemberId)
            m,
      ],
      period: _period,
      now: now,
    );
    final shown = widget.onlyMemberId == null
        ? everyone
        : everyone.where((s) => s.memberId == widget.onlyMemberId).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(
            widget.onlyMemberId == null ? l.teamPerformance : l.teamMyRecord),
        PillToggle<StatsPeriod>(
          expand: true,
          options: {
            StatsPeriod.week: l.teamPeriodWeek,
            StatsPeriod.month: l.teamPeriodMonth,
            StatsPeriod.year: l.teamPeriodYear,
          },
          value: _period,
          onChanged: (p) => setState(() => _period = p),
        ),
        const SizedBox(height: 10),
        if (shown.isEmpty && widget.onlyMemberId == null)
          Text(l.teamNoMembers,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
        for (final s in shown)
          _StatsCard(
            stats: s,
            email: widget.onlyMemberId == null ? emails[s.memberId] : null,
            onRemove: widget.onRemove == null ||
                    !members.any((m) => m.id == s.memberId)
                ? null
                : () => widget.onRemove!(s.memberId, s.name),
          ),
      ],
    );
  }
}

class _StatsCard extends StatelessWidget {
  const _StatsCard({required this.stats, this.email, this.onRemove});

  final MemberStats stats;
  final String? email;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final s = stats;
    String pct(double? v) => v == null ? '—' : '${(v * 100).round()}%';

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SurfaceCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: scheme.tertiaryContainer,
                foregroundColor: scheme.onTertiaryContainer,
                child: Text(s.name.isEmpty
                    ? '?'
                    : s.name.characters.first.toUpperCase()),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.name,
                        style: theme.textTheme.titleMedium,
                        overflow: TextOverflow.ellipsis),
                    if (email != null)
                      Text(email!,
                          style: theme.textTheme.bodySmall,
                          overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              if (onRemove != null)
                IconButton(
                  tooltip: l.teamRemove,
                  icon: Icon(Icons.person_remove_outlined, color: scheme.error),
                  onPressed: onRemove,
                ),
            ]),
            const SizedBox(height: 10),
            if (s.total == 0)
              Text(l.teamNoRecord, style: theme.textTheme.bodySmall)
            else
              Wrap(spacing: 16, runSpacing: 8, children: [
                _Stat(label: l.teamStatDone, value: '${s.done}/${s.due}'),
                _Stat(label: l.teamStatCompletion, value: pct(s.completionRate)),
                _Stat(label: l.teamStatOnTime, value: pct(s.onTimeRate)),
                if (s.overdue > 0)
                  _Stat(
                      label: l.teamStatOverdue,
                      value: '${s.overdue}',
                      color: scheme.error),
                if (s.declined > 0)
                  _Stat(label: l.teamStatDeclined, value: '${s.declined}'),
                if (s.inReview > 0)
                  _Stat(label: l.teamStatInReview, value: '${s.inReview}'),
                if (s.upcoming > 0)
                  _Stat(label: l.teamStatUpcoming, value: '${s.upcoming}'),
              ]),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value,
            style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700, color: color)),
        Text(label, style: theme.textTheme.labelSmall),
      ],
    );
  }
}
