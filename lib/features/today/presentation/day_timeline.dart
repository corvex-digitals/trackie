import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../app/ui/widgets.dart';
import '../../../core/utils/date_display.dart';
import '../../../core/utils/local_date.dart';
import '../../../l10n/app_localizations.dart';
import '../../tasks/data/task_repository.dart';
import '../../tasks/domain/scheduling.dart';
import '../../tasks/domain/task_draft.dart' show Priority;
import '../../tasks/presentation/occurrence_actions.dart';
import '../../tasks/presentation/occurrence_sheet.dart';

/// One day as a vertical rail (FR-12): all-day tasks first, then timed tasks
/// in order with the free time between them and, on today, a "now" marker.
/// Tap the circle to complete a task, swipe right for done and left to skip
/// (FR-14), or tap the card for every action.
class DayTimeline extends StatefulWidget {
  const DayTimeline({
    super.key,
    required this.items,
    required this.day,
    required this.location,
    this.leading = const [],
  });

  final List<OccurrenceView> items;
  final LocalDate day;
  final tz.Location location;

  /// Widgets scrolled above the timeline (e.g. the next-up card).
  final List<Widget> leading;

  /// Gaps shorter than this are not labelled as free time.
  static const minFreeGap = Duration(minutes: 30);

  @override
  State<DayTimeline> createState() => _DayTimelineState();
}

class _DayTimelineState extends State<DayTimeline> {
  Timer? _ticker;
  final _nowKey = GlobalKey();

  bool get _isToday =>
      LocalDate.fromDateTime(tz.TZDateTime.now(widget.location)) == widget.day;

  @override
  void initState() {
    super.initState();
    // Moves the "now" marker and in-progress state.
    _ticker = Timer.periodic(const Duration(minutes: 1), (_) {
      if (_isToday && mounted) setState(() {});
    });
    // Bring "now" into view on a busy day.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _nowKey.currentContext;
      if (ctx != null && ctx.mounted) {
        Scrollable.ensureVisible(ctx, alignment: 0.3);
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final now = _isToday ? DateTime.now().toUtc() : null;
    final allDay = widget.items.where((i) => i.task.isAllDay).toList();
    final timed = widget.items.where((i) => !i.task.isAllDay).toList();

    final rows = <Widget>[];
    var nowPlaced = now == null;
    DateTime? busyUntil;

    void placeNow() {
      rows.add(_NowRow(key: _nowKey, location: widget.location));
      nowPlaced = true;
    }

    for (var i = 0; i < timed.length; i++) {
      final item = timed[i];
      final start = item.occurrence.scheduledStart;
      final end = item.occurrence.scheduledEnd;

      if (!nowPlaced && start.isAfter(now!)) {
        // Free time before "now", then the marker, then free time after.
        if (busyUntil != null &&
            now.difference(busyUntil) >= DayTimeline.minFreeGap) {
          rows.add(_GapRow(duration: now.difference(busyUntil)));
        }
        placeNow();
        if (start.difference(now) >= DayTimeline.minFreeGap) {
          rows.add(_GapRow(duration: start.difference(now)));
        }
      } else if (busyUntil != null &&
          start.difference(busyUntil) >= DayTimeline.minFreeGap) {
        rows.add(_GapRow(duration: start.difference(busyUntil)));
      }

      final inProgress = now != null && !start.isAfter(now) && end.isAfter(now);
      rows.add(
        _TimelineRow(
          item: item,
          location: widget.location,
          inProgress: inProgress && item.status == OccurrenceStatus.pending,
        ),
      );
      busyUntil = busyUntil == null || end.isAfter(busyUntil) ? end : busyUntil;
    }
    if (!nowPlaced && timed.isNotEmpty) placeNow();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
      children: [
        ...widget.leading,
        if (allDay.isNotEmpty) ...[
          SectionLabel(l.allDay),
          for (final item in allDay)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OccurrenceCard(
                item: item,
                location: widget.location,
                compact: true,
              ),
            ),
          const SizedBox(height: 8),
        ],
        ...rows,
      ],
    );
  }
}

/// Width of the time column and the rail on the left of each row.
const _timeColumn = 62.0;
const _railColumn = 40.0;

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    required this.item,
    required this.location,
    required this.inProgress,
  });

  final OccurrenceView item;
  final tz.Location location;
  final bool inProgress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final start = tz.TZDateTime.from(item.occurrence.scheduledStart, location);
    final end = tz.TZDateTime.from(item.occurrence.scheduledEnd, location);
    final color = categoryColor(context, item.category);
    final faded =
        item.status == OccurrenceStatus.done ||
        item.status == OccurrenceStatus.skipped;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: _timeColumn,
            child: ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        formatTime(context, start),
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: faded
                              ? scheme.onSurfaceVariant
                              : scheme.onSurface,
                        ),
                      ),
                    ),
                    Text(
                      formatTime(context, end),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.outline,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SizedBox(
            width: _railColumn,
            child: Stack(
              alignment: Alignment.topCenter,
              children: [
                Positioned(
                  top: 0,
                  bottom: 0,
                  child: Container(
                    width: 2,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: faded ? 0.18 : 0.35),
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: _RailNode(item: item, color: color),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: OccurrenceCard(
                item: item,
                location: location,
                inProgress: inProgress,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The completion circle on the rail.
class _RailNode extends ConsumerWidget {
  const _RailNode({required this.item, required this.color});
  final OccurrenceView item;
  final Color color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final status = item.status;
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        shape: BoxShape.circle,
      ),
      child: CompletionCircle(
        status: status,
        color: color,
        semanticLabel: status == OccurrenceStatus.done
            ? l.actionReset
            : l.actionDone,
        onTap: item.isProjected
            ? null
            : () => markOccurrence(
                context,
                ref,
                item,
                status == OccurrenceStatus.done
                    ? OccurrenceStatus.pending
                    : OccurrenceStatus.done,
              ),
      ),
    );
  }
}

/// Free time between two tasks.
class _GapRow extends StatelessWidget {
  const _GapRow({required this.duration});
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SizedBox(
      height: 40,
      child: Row(
        children: [
          const SizedBox(width: _timeColumn),
          SizedBox(
            width: _railColumn,
            child: Center(
              child: CustomPaint(
                size: const Size(2, 40),
                painter: _DashPainter(scheme.outlineVariant),
              ),
            ),
          ),
          Icon(Icons.local_cafe_outlined, size: 15, color: scheme.outline),
          const SizedBox(width: 6),
          Text(
            l.freeTime(formatDuration(l, duration)),
            style: theme.textTheme.labelMedium?.copyWith(color: scheme.outline),
          ),
        ],
      ),
    );
  }
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (var y = 3.0; y < size.height; y += 8) {
      canvas.drawLine(
        Offset(size.width / 2, y),
        Offset(size.width / 2, math.min(y + 3, size.height)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}

/// The current time across the rail.
class _NowRow extends StatelessWidget {
  const _NowRow({super.key, required this.location});
  final tz.Location location;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final now = tz.TZDateTime.now(location);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        label: '${l.nowLabel} ${formatTime(context, now)}',
        child: ExcludeSemantics(
          child: Row(
            children: [
              SizedBox(
                width: _timeColumn,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    formatTime(context, now),
                    style: theme.textTheme.labelLarge?.copyWith(color: accent),
                  ),
                ),
              ),
              SizedBox(
                width: _railColumn,
                child: Center(
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: accent,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: accent.withValues(alpha: 0.35),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Container(
                  height: 2,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [accent, accent.withValues(alpha: 0)],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One task as a card: category tile, title, time and status. Swipe right
/// for done and left to skip; the same actions are offered to screen
/// readers (NFR-10).
class OccurrenceCard extends ConsumerWidget {
  const OccurrenceCard({
    super.key,
    required this.item,
    required this.location,
    this.inProgress = false,
    this.compact = false,
  });

  final OccurrenceView item;
  final tz.Location location;
  final bool inProgress;

  /// All-day items: no duration-based height.
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = item.status;
    final start = tz.TZDateTime.from(item.occurrence.scheduledStart, location);
    final end = tz.TZDateTime.from(item.occurrence.scheduledEnd, location);
    final duration = item.occurrence.scheduledEnd.difference(
      item.occurrence.scheduledStart,
    );
    final time = formatTime(context, start);
    final color = categoryColor(context, item.category);
    final isHigh = item.task.priority == Priority.high.name;
    final faded =
        status == OccurrenceStatus.done || status == OccurrenceStatus.skipped;

    final String? badge = switch (status) {
      OccurrenceStatus.done => l.statusDone,
      OccurrenceStatus.skipped => l.statusSkipped,
      OccurrenceStatus.missed => l.statusMissed,
      OccurrenceStatus.pending => inProgress ? l.inProgress : null,
    };
    final meta = [
      if (compact) l.allDay else l.timeRange(time, formatTime(context, end)),
      if (!compact) formatDuration(l, duration),
      ?badge,
    ].join(' · ');

    // Longer tasks get taller cards, so the day's shape is visible.
    final minHeight = compact
        ? 0.0
        : 64 + (duration.inMinutes.clamp(30, 180) - 30) * 0.5;

    Future<bool> mark(OccurrenceStatus s) async {
      await markOccurrence(context, ref, item, s);
      return false; // keep the card; it re-renders with its new status
    }

    final card = Material(
      color: inProgress
          ? scheme.primaryContainer.withValues(alpha: 0.6)
          : scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: inProgress
            ? BorderSide(
                color: scheme.primary.withValues(alpha: 0.5),
                width: 1.5,
              )
            : scheme.brightness == Brightness.dark
            ? BorderSide.none
            : BorderSide(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => OccurrenceSheet.show(context, item),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: minHeight),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Opacity(
                  opacity: faded ? 0.5 : 1,
                  child: CategoryTile(
                    category: item.category,
                    color: color,
                    size: 38,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              item.task.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: faded
                                    ? scheme.onSurfaceVariant
                                    : scheme.onSurface,
                                decoration: status == OccurrenceStatus.done
                                    ? TextDecoration.lineThrough
                                    : null,
                                decorationColor: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          if (isHigh)
                            Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: Icon(
                                Icons.flag_rounded,
                                size: 18,
                                color: scheme.error,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: status == OccurrenceStatus.missed
                              ? scheme.error
                              : inProgress
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final semantic = Semantics(
      container: true,
      button: true,
      label: [
        l.semanticsOccurrence(item.task.title, time, statusLabel(l, status)),
        if (isHigh) l.priorityHighLabel,
      ].join(', '),
      customSemanticsActions: item.isProjected
          ? null
          : {
              CustomSemanticsAction(label: l.actionDone): () =>
                  mark(OccurrenceStatus.done),
              CustomSemanticsAction(label: l.actionSkip): () =>
                  mark(OccurrenceStatus.skipped),
            },
      child: ExcludeSemantics(child: card),
    );

    if (item.isProjected) return semantic;

    return Dismissible(
      key: ValueKey('occ-${item.occurrence.id}'),
      confirmDismiss: (direction) => direction == DismissDirection.startToEnd
          ? mark(OccurrenceStatus.done)
          : mark(OccurrenceStatus.skipped),
      background: _SwipeBackground(
        icon: Icons.check_rounded,
        label: l.actionDone,
        color: scheme.secondary,
        alignment: Alignment.centerLeft,
      ),
      secondaryBackground: _SwipeBackground(
        icon: Icons.redo_rounded,
        label: l.actionSkip,
        color: scheme.outline,
        alignment: Alignment.centerRight,
      ),
      child: semantic,
    );
  }
}

class _SwipeBackground extends StatelessWidget {
  const _SwipeBackground({
    required this.icon,
    required this.label,
    required this.color,
    required this.alignment,
  });
  final IconData icon;
  final String label;
  final Color color;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(18),
    ),
    alignment: alignment,
    padding: const EdgeInsets.symmetric(horizontal: 18),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: Colors.white, size: 20),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(
              context,
            ).textTheme.labelLarge?.copyWith(color: Colors.white),
          ),
        ),
      ],
    ),
  );
}
