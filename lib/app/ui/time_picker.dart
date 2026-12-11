import 'package:flutter/material.dart';

import '../../core/utils/date_display.dart';
import '../../core/utils/ethiopian_time.dart';
import '../../l10n/app_localizations.dart';
import 'widgets.dart';

/// Asks for a time of day on the user's clock and returns minutes since
/// midnight, or null if cancelled. With the Ethiopian clock the user picks
/// the part of the day, the hour (1–12) and the minute; otherwise the
/// standard Material picker is used.
Future<int?> pickMinuteOfDay(BuildContext context, int initialMinute) async {
  if (!ClockStyleScope.isEthiopian(context)) {
    final picked = await showTimePicker(
      context: context,
      initialTime:
          TimeOfDay(hour: initialMinute ~/ 60, minute: initialMinute % 60),
    );
    return picked == null ? null : picked.hour * 60 + picked.minute;
  }
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    builder: (_) => EthiopianTimePicker(initialMinute: initialMinute),
  );
}

/// Bottom sheet for picking a time on the Ethiopian clock.
class EthiopianTimePicker extends StatefulWidget {
  const EthiopianTimePicker({super.key, required this.initialMinute});

  final int initialMinute;

  @override
  State<EthiopianTimePicker> createState() => _EthiopianTimePickerState();
}

class _EthiopianTimePickerState extends State<EthiopianTimePicker> {
  static const _hours = [12, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11];
  static const _minutes = [0, 5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 55];

  late EthiopianTime _time =
      EthiopianTime.fromMinuteOfDay(widget.initialMinute);

  /// Hours valid for a period: 12 and 1–5 in the morning and evening, 6–11
  /// in the afternoon and at night.
  static bool _fits(int hour, EthiopianPeriod period) {
    final m = EthiopianTime(hour, 0, period).toMinuteOfDay();
    return EthiopianPeriod.ofHour(m ~/ 60) == period;
  }

  void _set({int? hour, int? minute, EthiopianPeriod? period}) {
    setState(() {
      final p = period ?? _time.period;
      var h = hour ?? _time.hour;
      // Switching period keeps the hour when it still fits, otherwise starts
      // at the period's first hour (12 in the morning/evening, 6 otherwise).
      if (!_fits(h, p)) {
        h = p == EthiopianPeriod.morning || p == EthiopianPeriod.evening ? 12 : 6;
      }
      _time = EthiopianTime(h, minute ?? _time.minute, p);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final amharic = Localizations.localeOf(context).languageCode == 'am';
    final minute = _time.toMinuteOfDay();
    final standard = MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    // Keep the current minute selectable even when it is not a multiple of 5.
    final minutes = {..._minutes, _time.minute}.toList()..sort();

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.fieldTime, style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              '${_time.format(amharic: amharic)}  ·  $standard',
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 16),
            PillToggle<EthiopianPeriod>(
              expand: true,
              options: {
                for (final p in [
                  EthiopianPeriod.morning,
                  EthiopianPeriod.afternoon,
                  EthiopianPeriod.evening,
                  EthiopianPeriod.night,
                ])
                  p: p.label(amharic: amharic),
              },
              value: _time.period,
              onChanged: (p) => _set(period: p),
            ),
            const SizedBox(height: 16),
            Text(l.ethiopianHour, style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final h in _hours)
                if (_fits(h, _time.period))
                  ChoicePill(
                    label: '$h',
                    selected: h == _time.hour,
                    onTap: () => _set(hour: h),
                  ),
            ]),
            const SizedBox(height: 16),
            Text(l.ethiopianMinute, style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final m in minutes)
                ChoicePill(
                  label: ':${m.toString().padLeft(2, '0')}',
                  selected: m == _time.minute,
                  onTap: () => _set(minute: m),
                ),
            ]),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(l.cancel),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, minute),
                  child: Text(l.save),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}
