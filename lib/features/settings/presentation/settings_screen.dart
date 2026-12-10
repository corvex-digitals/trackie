import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/ui/widgets.dart';
import '../../../core/utils/date_display.dart';
import '../../../l10n/app_localizations.dart';
import '../../categories/presentation/categories_screen.dart';
import '../../tasks/domain/scheduling.dart';
import 'reminder_health_panel.dart';

/// Settings (FR-19, FR-20, NFR-01, NFR-08), as grouped sections.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final user = ref.watch(userProvider).value;
    final settings = ref.read(settingsRepositoryProvider);
    final health = ref.watch(reminderHealthProvider).value;

    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    String reminderLabel(int m) => m == 0 ? l.reminderAtStart : l.reminderBefore(m);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
          children: [
            ScreenHeader(
              title: l.tabSettings,
              padding: const EdgeInsets.fromLTRB(4, 12, 0, 4),
            ),

            // ---------------------------------------------------- reminders
            SectionLabel(l.sectionReminders),
            if (health != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SurfaceCard(
                  color: health.allGood
                      ? scheme.secondaryContainer
                      : scheme.errorContainer,
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    Icon(
                      health.allGood
                          ? Icons.verified_rounded
                          : Icons.warning_amber_rounded,
                      color: health.allGood
                          ? scheme.onSecondaryContainer
                          : scheme.onErrorContainer,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        health.allGood ? l.remindersReady : l.remindersAttention,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: health.allGood
                              ? scheme.onSecondaryContainer
                              : scheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
            const ReminderHealthPanel(),
            const SizedBox(height: 10),
            GroupedSection(children: [
              SettingRow(
                icon: Icons.notifications_active_rounded,
                iconColor: scheme.tertiary,
                title: l.settingDefaultReminder,
                value: reminderLabel(user.defaultReminderOffset),
                onTap: () async {
                  final picked = await _pickReminder(
                      context, user.defaultReminderOffset, reminderLabel);
                  if (picked != null) await settings.setDefaultReminderOffset(picked);
                },
              ),
              _QuietHoursRows(
                start: user.quietStart,
                end: user.quietEnd,
                onChanged: (start, end) =>
                    settings.setQuietHours(start: start, end: end),
              ),
            ]),

            // ------------------------------------------------------ general
            SectionLabel(l.sectionGeneral),
            GroupedSection(children: [
              SettingRow(
                icon: Icons.label_rounded,
                iconColor: const Color(0xFF8A5CF5),
                title: l.categoriesTitle,
                onTap: () => CategoriesScreen.open(context),
              ),
              _ToggleRow<String>(
                icon: Icons.translate_rounded,
                color: const Color(0xFF22AFC4),
                title: l.settingLanguage,
                value: user.language,
                options: const {'en': 'English', 'am': 'አማርኛ'},
                onChanged: settings.setLanguage,
              ),
              _ToggleRow<String>(
                icon: Icons.calendar_today_rounded,
                color: const Color(0xFF2FB37A),
                title: l.settingCalendar,
                value: user.calendarType,
                options: {
                  'gregorian': l.calendarGregorian,
                  'ethiopian': l.calendarEthiopian,
                },
                onChanged: settings.setCalendarType,
              ),
              _ToggleRow<String>(
                icon: Icons.dark_mode_rounded,
                color: const Color(0xFF7D8590),
                title: l.settingTheme,
                value: user.theme,
                options: {
                  'system': l.themeSystem,
                  'light': l.themeLight,
                  'dark': l.themeDark,
                },
                onChanged: settings.setTheme,
              ),
            ]),

            // --------------------------------------------------------- data
            SectionLabel(l.sectionData),
            GroupedSection(children: [
              SettingRow(
                icon: Icons.delete_forever_rounded,
                destructive: true,
                title: l.deleteAllData,
                subtitle: l.deleteAllDataBody,
                onTap: () => _confirmDeleteAll(context, ref),
              ),
            ]),
          ],
        ),
      ),
    );
  }

  Future<int?> _pickReminder(BuildContext context, int current,
      String Function(int) label) {
    final l = AppLocalizations.of(context);
    return showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                child: Text(l.settingDefaultReminder,
                    style: Theme.of(context).textTheme.titleLarge),
              ),
              for (final m in SchedulingPolicy.reminderChoices)
                ListTile(
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                  title: Text(label(m)),
                  trailing: m == current
                      ? Icon(Icons.check_rounded,
                          color: Theme.of(context).colorScheme.primary)
                      : null,
                  selected: m == current,
                  onTap: () => Navigator.pop(context, m),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDeleteAll(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.deleteAllData),
        content: Text(l.deleteAllDataBody),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l.cancel)),
          FilledButton(
            style: FilledButton.styleFrom(
                minimumSize: const Size(64, 44),
                backgroundColor: Theme.of(context).colorScheme.error),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.deleteEverything),
          ),
        ],
      ),
    );
    // The app returns to onboarding once the fresh profile appears.
    if (ok == true) await ref.read(servicesProvider).deleteAllData();
  }
}

/// A row whose choices sit inline under its title as a pill toggle.
class _ToggleRow<T> extends StatelessWidget {
  const _ToggleRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final IconData icon;
  final Color color;
  final String title;
  final T value;
  final Map<T, String> options;
  final Future<void> Function(T) onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            CategoryTile(color: color, icon: icon, size: 36),
            const SizedBox(width: 14),
            Text(title,
                style: theme.textTheme.bodyLarge
                    ?.copyWith(fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 12),
          PillToggle<T>(
            expand: true,
            options: options,
            value: value,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

/// Quiet hours on/off and their start and end times. Ordinary reminders are
/// not registered inside the window; high-priority tasks still alert.
class _QuietHoursRows extends StatelessWidget {
  const _QuietHoursRows({
    required this.start,
    required this.end,
    required this.onChanged,
  });

  final int? start;
  final int? end;
  final Future<void> Function(int? start, int? end) onChanged;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final start = this.start;
    final end = this.end;
    final on = start != null && end != null;

    void toggle(bool v) => v
        ? onChanged(SchedulingPolicy.defaultQuietStart, SchedulingPolicy.defaultQuietEnd)
        : onChanged(null, null);

    Future<void> pick({required bool isStart}) async {
      final current = isStart ? start! : end!;
      final picked = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
      );
      if (picked == null) return;
      final minute = picked.hour * 60 + picked.minute;
      await onChanged(isStart ? minute : start, isStart ? end : minute);
    }

    Widget timeBox(String label, int minute, bool isStart) => Expanded(
          child: Material(
            color: scheme.surfaceContainer,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => pick(isStart: isStart),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: theme.textTheme.labelSmall),
                    Text(formatMinuteOfDay(context, minute),
                        style: theme.textTheme.titleMedium),
                  ],
                ),
              ),
            ),
          ),
        );

    return Column(children: [
      SettingRow(
        icon: Icons.bedtime_rounded,
        iconColor: const Color(0xFF8A5CF5),
        title: l.settingQuietHours,
        subtitle: on
            ? l.quietHoursOn(
                formatMinuteOfDay(context, start), formatMinuteOfDay(context, end))
            : l.quietHoursOff,
        trailing: Switch(value: on, onChanged: toggle),
        onTap: () => toggle(!on),
      ),
      if (on)
        Padding(
          padding: const EdgeInsets.fromLTRB(64, 0, 14, 14),
          child: Row(children: [
            timeBox(l.quietHoursFrom, start, true),
            const SizedBox(width: 10),
            timeBox(l.quietHoursUntil, end, false),
          ]),
        ),
    ]);
  }
}
