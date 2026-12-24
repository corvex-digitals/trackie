import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/providers.dart';
import '../../../app/ui/widgets.dart';
import '../../../core/utils/date_display.dart';
import '../../../core/utils/local_date.dart';
import '../../../l10n/app_localizations.dart';
import '../../observances/presentation/observance_strip.dart';
import '../../tasks/presentation/task_editor_screen.dart';
import '../../today/presentation/day_timeline.dart';

/// One day's timeline, opened from the week or month view (section 8).
class DayScreen extends ConsumerStatefulWidget {
  const DayScreen({super.key, required this.initialDate});

  final LocalDate initialDate;

  static Future<void> open(BuildContext context, LocalDate date) =>
      Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => DayScreen(initialDate: date)));

  @override
  ConsumerState<DayScreen> createState() => _DayScreenState();
}

class _DayScreenState extends ConsumerState<DayScreen> {
  late LocalDate _date = widget.initialDate;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    final location = ref.watch(locationProvider);
    final ethiopian = ref.watch(userProvider).value?.calendarType == 'ethiopian';
    final showBoth = ref.watch(dualCalendarProvider).value ?? true;
    final occurrences = ref.watch(dayOccurrencesProvider(_date));

    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: l.previous,
            icon: const Icon(Icons.chevron_left_rounded),
            onPressed: () => setState(() => _date = _date.addDays(-1)),
          ),
          IconButton(
            tooltip: l.next,
            icon: const Icon(Icons.chevron_right_rounded),
            onPressed: () => setState(() => _date = _date.addDays(1)),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'day-fab',
        tooltip: l.newTask,
        onPressed: () => TaskEditorScreen.open(context, initialDate: _date),
        child: const Icon(Icons.add_rounded, size: 28),
      ),
      body: Column(
        children: [
          ScreenHeader(
            padding: const EdgeInsets.fromLTRB(20, 0, 16, 12),
            eyebrow: showBoth
                ? formatDualShortDate(context, _date, ethiopian: ethiopian)
                : formatShortDate(context, _date, ethiopian: ethiopian),
            title: DateFormat.EEEE(locale)
                .format(DateTime(_date.year, _date.month, _date.day)),
          ),
          ObservanceStrip(
            day: _date,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          ),
          Expanded(
            child: switch (occurrences) {
              AsyncData(:final value) when value.isEmpty => EmptyState(
                  icon: Icons.event_available_rounded,
                  title: l.noTasks,
                  body: l.emptyDayBody,
                ),
              AsyncData(:final value) => DayTimeline(
                  key: ValueKey(_date),
                  items: value,
                  day: _date,
                  location: location,
                ),
              AsyncError(:final error) => Center(child: Text('$error')),
              _ => const Center(child: CircularProgressIndicator()),
            },
          ),
        ],
      ),
    );
  }
}
