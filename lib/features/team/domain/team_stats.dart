import 'package:timezone/timezone.dart' as tz;

import '../../../core/database/app_database.dart';
import '../../../core/utils/local_date.dart';

/// Periods the team record can be viewed for.
enum StatsPeriod {
  week(7),
  month(30),
  year(365);

  const StatsPeriod(this.days);
  final int days;
}

/// One person's record over a period: assignments due in it (cancelled ones
/// do not count). On-time is judged by when the work was handed in, not
/// when an admin got round to approving it.
class MemberStats {
  MemberStats(this.memberId, this.name);

  final String memberId;
  final String name;
  int total = 0;

  /// Approved: only approved work counts as done.
  int done = 0;

  /// Handed in by the due time (end of the due day when no time was set).
  int onTime = 0;

  /// Handed in and waiting for an admin.
  int inReview = 0;
  int declined = 0;

  /// Past due and still not done.
  int overdue = 0;

  /// Not due yet.
  int upcoming = 0;

  /// Assignments whose outcome is known: approved, declined or overdue.
  int get due => total - upcoming - inReview;

  /// Share of due assignments that were done, or null with none due.
  double? get completionRate => due == 0 ? null : done / due;

  /// Share of completed assignments done on time, or null with none done.
  double? get onTimeRate => done == 0 ? null : onTime / done;
}

/// When an assignment is due, in [location].
tz.TZDateTime dueAt(AssignmentRow a, tz.Location location) {
  final day = LocalDate.parse(a.dueDate);
  final minute = a.dueMinute;
  return minute == null
      ? tz.TZDateTime(location, day.year, day.month, day.day + 1)
      : tz.TZDateTime(location, day.year, day.month, day.day, 0,
          minute + a.durationMin);
}

/// Each member's record for assignments due in the [period] days up to and
/// including [today], plus anything due later (as upcoming). Members with
/// nothing assigned are included with zeros; the best record comes first.
List<MemberStats> computeTeamStats(
  List<AssignmentRow> assignments,
  List<TeamMemberRow> members, {
  required StatsPeriod period,
  required tz.TZDateTime now,
}) {
  final location = now.location;
  final today = LocalDate.fromDateTime(now);
  final from = today.addDays(1 - period.days);
  final stats = {for (final m in members) m.id: MemberStats(m.id, m.name)};

  for (final a in assignments) {
    if (a.status == 'cancelled') continue;
    final day = LocalDate.parse(a.dueDate);
    if (day.compareTo(from) < 0) continue;
    final s = stats.putIfAbsent(a.assigneeId, () => MemberStats(a.assigneeId, a.assigneeName));
    final deadline = dueAt(a, location);
    s.total++;
    switch (a.status) {
      case 'approved':
        s.done++;
        final handedIn = a.completedAt;
        if (handedIn == null || !handedIn.isAfter(deadline)) s.onTime++;
      case 'submitted':
        s.inReview++;
      case 'declined':
        s.declined++;
      default:
        if (deadline.isBefore(now)) {
          s.overdue++;
        } else {
          s.upcoming++;
        }
    }
  }

  return stats.values.toList()
    ..sort((a, b) {
      final byDone = b.done.compareTo(a.done);
      if (byDone != 0) return byDone;
      final byRate = (b.onTimeRate ?? -1).compareTo(a.onTimeRate ?? -1);
      return byRate != 0 ? byRate : a.name.compareTo(b.name);
    });
}
