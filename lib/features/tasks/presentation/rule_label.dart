import 'package:intl/intl.dart';

import '../../../l10n/app_localizations.dart';
import '../domain/recurrence.dart';

/// Short description of how a task repeats, e.g. "Every day", "Every 2
/// days", "Every Mon, Wed, Fri".
String describeRule(AppLocalizations l, String locale, RecurrenceRule? rule) {
  if (rule == null) return l.repeatNone;
  final n = rule.interval;
  switch (rule.frequency) {
    case Frequency.daily:
      return n == 1 ? l.repeatDaily : l.repeatEveryNDays(n);
    case Frequency.monthly:
      return n == 1 ? l.repeatMonthly : l.repeatEveryNMonths(n);
    case Frequency.weekly:
      final days = rule.byWeekdays.toList()..sort();
      if (n == 1 && days.length == 5 && !days.contains(6) && !days.contains(7)) {
        return l.repeatWeekdays;
      }
      if (days.isEmpty) return n == 1 ? l.repeatWeekly : l.repeatEveryNWeeks(n);
      final monday = DateTime(2024, 1, 1); // a Monday
      final names = days
          .map((d) => DateFormat.E(locale).format(monday.add(Duration(days: d - 1))))
          .join(', ');
      return n == 1 ? l.repeatOnDays(names) : '${l.repeatEveryNWeeks(n)} · $names';
  }
}
