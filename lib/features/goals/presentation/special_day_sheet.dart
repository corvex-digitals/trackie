import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../app/providers.dart';
import '../../../app/ui/time_picker.dart';
import '../../../app/ui/widgets.dart';
import '../../../core/database/app_database.dart';
import '../../../core/utils/date_display.dart';
import '../../../core/utils/ethiopian_calendar.dart';
import '../../../core/utils/local_date.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/special_day_math.dart';

/// Bottom sheet to create or edit a yearly reminder (birthday, anniversary, etc.).
class SpecialDaySheet extends ConsumerStatefulWidget {
  const SpecialDaySheet({super.key, this.existing});

  final SpecialDay? existing;

  static Future<void> show(BuildContext context, {SpecialDay? existing}) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => SpecialDaySheet(existing: existing),
      );

  @override
  ConsumerState<SpecialDaySheet> createState() => _SpecialDaySheetState();
}

class _SpecialDaySheetState extends ConsumerState<SpecialDaySheet> {
  final _title = TextEditingController();
  final _year = TextEditingController();
  final _notes = TextEditingController();

  late SpecialDayKind _kind;
  late bool _ethiopian;
  late int _month;
  late int _day;
  late int _remindDaysBefore;
  late int _remindMinute;
  bool _saving = false;

  static const _remindOptions = [0, 1, 3, 7];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _title.text = e.title;
      _year.text = e.startYear?.toString() ?? '';
      _notes.text = e.notes ?? '';
      _kind = SpecialDayKind.parse(e.kind);
      _ethiopian = e.calendarType == 'ethiopian';
      _month = e.month;
      _day = e.day;
      _remindDaysBefore = e.remindDaysBefore;
      _remindMinute = e.remindMinute;
    } else {
      final location = ref.read(locationProvider);
      final user = ref.read(userProvider).value;
      final today = LocalDate.fromDateTime(tz.TZDateTime.now(location));
      _ethiopian = user?.calendarType == 'ethiopian';
      if (_ethiopian) {
        final et = EthiopianDate.fromGregorian(today);
        _month = et.month;
        _day = et.day;
      } else {
        _month = today.month;
        _day = today.day;
      }
      _kind = SpecialDayKind.birthday;
      _remindDaysBefore = 1;
      _remindMinute = 9 * 60;
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _year.dispose();
    _notes.dispose();
    super.dispose();
  }

  int _maxDaysFor(bool ethiopian, int month) {
    if (ethiopian) return month == 13 ? 6 : 30;
    return switch (month) {
      2 => 29,
      4 || 6 || 9 || 11 => 30,
      _ => 31,
    };
  }

  String _monthLabel(BuildContext context, int month) {
    final am = Localizations.localeOf(context).languageCode == 'am';
    if (_ethiopian) {
      return am
          ? EthiopianDate.monthNamesAm[month - 1]
          : EthiopianDate.monthNamesEn[month - 1];
    }
    return DateFormat.MMMM(am ? 'am' : 'en').format(DateTime(2024, month, 1));
  }

  void _switchCalendar(bool toEthiopian) {
    if (_ethiopian == toEthiopian) return;
    setState(() {
      _ethiopian = toEthiopian;
      final maxMonth = toEthiopian ? 13 : 12;
      if (_month > maxMonth) _month = maxMonth;
      final maxDay = _maxDaysFor(toEthiopian, _month);
      if (_day > maxDay) _day = maxDay;
    });
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty || _saving) return;
    final parsedYear = int.tryParse(_year.text.trim());
    final validYear = parsedYear != null && parsedYear >= 1900 && parsedYear <= 2200
        ? parsedYear
        : null;

    setState(() => _saving = true);
    final repo = ref.read(goalsRepositoryProvider);
    final location = ref.read(locationProvider);
    final existing = widget.existing;
    try {
      if (existing == null) {
        await repo.addSpecialDay(
          title: title,
          kind: _kind,
          ethiopian: _ethiopian,
          month: _month,
          day: _day,
          startYear: validYear,
          remindDaysBefore: _remindDaysBefore,
          remindMinute: _remindMinute,
          notes: _notes.text,
          location: location,
        );
      } else {
        await repo.updateSpecialDay(
          id: existing.id,
          title: title,
          kind: _kind,
          ethiopian: _ethiopian,
          month: _month,
          day: _day,
          startYear: validYear,
          remindDaysBefore: _remindDaysBefore,
          remindMinute: _remindMinute,
          notes: _notes.text,
          location: location,
        );
      }
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final existing = widget.existing;
    if (existing == null || _saving) return;
    setState(() => _saving = true);
    try {
      await ref.read(goalsRepositoryProvider).deleteSpecialDay(existing.id);
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final monthCount = _ethiopian ? 13 : 12;
    final maxDay = _maxDaysFor(_ethiopian, _month);
    final safeDay = _day.clamp(1, maxDay);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.existing == null
                          ? l.specialDayNew
                          : l.specialDayEdit,
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  if (widget.existing != null)
                    IconButton(
                      tooltip: l.delete,
                      icon: Icon(Icons.delete_outline_rounded,
                          color: scheme.error),
                      onPressed: _saving ? null : _delete,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _title,
                autofocus: widget.existing == null,
                textCapitalization: TextCapitalization.sentences,
                maxLength: 200,
                decoration: InputDecoration(
                  labelText: l.specialDayTitleLabel,
                  counterText: '',
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoicePill(
                    label: l.specialDayKindBirthday,
                    selected: _kind == SpecialDayKind.birthday,
                    onTap: () => setState(() => _kind = SpecialDayKind.birthday),
                  ),
                  ChoicePill(
                    label: l.specialDayKindAnniversary,
                    selected: _kind == SpecialDayKind.anniversary,
                    onTap: () =>
                        setState(() => _kind = SpecialDayKind.anniversary),
                  ),
                  ChoicePill(
                    label: l.specialDayKindOther,
                    selected: _kind == SpecialDayKind.other,
                    onTap: () => setState(() => _kind = SpecialDayKind.other),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              PillToggle<bool>(
                expand: true,
                value: _ethiopian,
                options: {
                  false: l.calendarGregorian,
                  true: l.calendarEthiopian,
                },
                onChanged: _switchCalendar,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: DropdownButtonFormField<int>(
                      initialValue: _month.clamp(1, monthCount),
                      decoration: InputDecoration(labelText: l.specialDayMonth),
                      items: [
                        for (var m = 1; m <= monthCount; m++)
                          DropdownMenuItem(
                            value: m,
                            child: Text(_monthLabel(context, m)),
                          ),
                      ],
                      onChanged: (m) {
                        if (m == null) return;
                        setState(() {
                          _month = m;
                          final cap = _maxDaysFor(_ethiopian, m);
                          if (_day > cap) _day = cap;
                        });
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<int>(
                      initialValue: safeDay,
                      decoration: InputDecoration(labelText: l.specialDayDay),
                      items: [
                        for (var d = 1; d <= maxDay; d++)
                          DropdownMenuItem(value: d, child: Text('$d')),
                      ],
                      onChanged: (d) {
                        if (d != null) setState(() => _day = d);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _year,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
                decoration: InputDecoration(labelText: l.specialDayYearOptional),
              ),
              const SizedBox(height: 16),
              Text(l.specialDayRemindLabel, style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final days in _remindOptions)
                    ChoicePill(
                      label: days == 0
                          ? l.specialDayRemindOnDay
                          : l.specialDayRemindBefore(days),
                      selected: _remindDaysBefore == days,
                      onTap: () => setState(() => _remindDaysBefore = days),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              SurfaceCard(
                radius: 14,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                onTap: () async {
                  final picked = await pickMinuteOfDay(context, _remindMinute);
                  if (picked != null) setState(() => _remindMinute = picked);
                },
                child: Row(
                  children: [
                    Icon(Icons.schedule_rounded,
                        size: 20, color: scheme.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(l.specialDayRemindTime,
                          style: theme.textTheme.bodyMedium),
                    ),
                    Text(
                      formatMinuteOfDay(context, _remindMinute),
                      style: theme.textTheme.titleMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _notes,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(labelText: l.fieldNotes),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _title.text.trim().isEmpty || _saving ? null : _save,
                child: Text(l.save),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
