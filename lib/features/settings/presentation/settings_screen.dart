import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/ui/time_picker.dart';
import '../../../app/ui/widgets.dart';
import '../../../core/utils/date_display.dart';
import '../../../l10n/app_localizations.dart';
import '../../backup/presentation/backup_actions.dart';
import '../../../app/ui/privacy_link.dart';
import '../../../core/server/trackie_server.dart';
import '../../caregiver/presentation/caregiver_screen.dart';
import '../../team/presentation/team_screen.dart';
import '../../categories/presentation/categories_screen.dart';
import '../../observances/domain/cities.dart';
import '../../routines/presentation/routines_screen.dart';
import '../../observances/domain/observances.dart';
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
              SettingRow(
                icon: Icons.family_restroom_rounded,
                iconColor: const Color(0xFFE0533D),
                title: l.caregiverTitle,
                subtitle: l.caregiverBody,
                onTap: () => CaregiverScreen.open(context),
              ),
              SettingRow(
                icon: Icons.groups_rounded,
                iconColor: const Color(0xFF3D7BE0),
                title: l.teamTitle,
                subtitle: l.teamBody,
                onTap: () => TeamScreen.open(context),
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
              SettingRow(
                icon: Icons.playlist_add_check_rounded,
                iconColor: const Color(0xFF2FB37A),
                title: l.routinesTitle,
                subtitle: l.routinesBody,
                onTap: () => RoutinesScreen.open(context),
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
                icon: Icons.schedule_rounded,
                color: const Color(0xFFE0883A),
                title: l.settingClock,
                value: user.clockStyle,
                options: {
                  'standard': l.clockStandard,
                  'ethiopian': l.clockEthiopian,
                },
                onChanged: settings.setClockStyle,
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

            // ------------------------------------------------ calendar layers
            SectionLabel(l.sectionCalendarLayers),
            _CalendarLayerRows(
              layers: ref.watch(calendarLayersProvider),
              city: ref.watch(prayerCityProvider),
              onLayers: settings.setCalendarLayers,
              onCity: settings.setPrayerCity,
            ),

            // --------------------------------------------------------- data
            SectionLabel(l.sectionData),
            GroupedSection(children: [
              SettingRow(
                icon: Icons.cloud_upload_rounded,
                iconColor: const Color(0xFF22AFC4),
                title: l.backupCreate,
                subtitle: l.backupCreateBody,
                onTap: () => createBackup(context, ref),
              ),
              SettingRow(
                icon: Icons.settings_backup_restore_rounded,
                iconColor: const Color(0xFF7D8590),
                title: l.backupRestore,
                subtitle: l.backupRestoreBody,
                onTap: () => restoreBackup(context, ref),
              ),
              if (trackiePrivacyUrl.isNotEmpty)
                SettingRow(
                  icon: Icons.privacy_tip_rounded,
                  iconColor: const Color(0xFF5B6CE0),
                  title: l.privacyPolicy,
                  subtitle: l.privacyPolicyBody,
                  onTap: openPrivacyPolicy,
                ),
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
      final minute = await pickMinuteOfDay(context, current);
      if (minute == null) return;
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

/// Switches for the holiday, fasting and prayer-time layers, and the city
/// prayer times are calculated for.
class _CalendarLayerRows extends StatelessWidget {
  const _CalendarLayerRows({
    required this.layers,
    required this.city,
    required this.onLayers,
    required this.onCity,
  });

  final Set<CalendarLayer> layers;
  final PrayerCity city;
  final Future<void> Function(Set<CalendarLayer>) onLayers;
  final Future<void> Function(String cityId) onCity;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final amharic = Localizations.localeOf(context).languageCode == 'am';

    Future<void> toggle(CalendarLayer layer, bool on) => onLayers(
        on ? {...layers, layer} : ({...layers}..remove(layer)));

    Widget row(CalendarLayer layer, IconData icon, Color color, String title,
            String subtitle) =>
        SettingRow(
          icon: icon,
          iconColor: color,
          title: title,
          subtitle: subtitle,
          trailing: Switch(
            value: layers.contains(layer),
            onChanged: (v) => toggle(layer, v),
          ),
          onTap: () => toggle(layer, !layers.contains(layer)),
        );

    return GroupedSection(children: [
      row(CalendarLayer.holidays, Icons.celebration_rounded,
          const Color(0xFFE0533D), l.layerHolidays, l.layerHolidaysBody),
      row(CalendarLayer.orthodox, Icons.church_rounded, const Color(0xFF8A5CF5),
          l.layerOrthodox, l.layerOrthodoxBody),
      row(CalendarLayer.islamic, Icons.nightlight_round,
          const Color(0xFF2FB37A), l.layerIslamic, l.layerIslamicBody),
      row(CalendarLayer.prayer, Icons.mosque_rounded, const Color(0xFF22AFC4),
          l.layerPrayer, l.layerPrayerBody(city.name(amharic: amharic))),
      if (layers.contains(CalendarLayer.prayer))
        SettingRow(
          icon: Icons.location_city_rounded,
          iconColor: const Color(0xFF7D8590),
          title: l.prayerCityTitle,
          value: city.name(amharic: amharic),
          onTap: () async {
            final picked = await showModalBottomSheet<String>(
              context: context,
              isScrollControlled: true,
              builder: (context) => SafeArea(
                child: DraggableScrollableSheet(
                  expand: false,
                  initialChildSize: 0.6,
                  builder: (context, controller) => ListView(
                    controller: controller,
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                        child: Text(l.prayerCityTitle,
                            style: Theme.of(context).textTheme.titleLarge),
                      ),
                      for (final c in kPrayerCities)
                        ListTile(
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                          title: Text(c.name(amharic: amharic)),
                          selected: c.id == city.id,
                          trailing: c.id == city.id
                              ? const Icon(Icons.check_rounded)
                              : null,
                          onTap: () => Navigator.pop(context, c.id),
                        ),
                    ],
                  ),
                ),
              ),
            );
            if (picked != null) await onCity(picked);
          },
        ),
    ]);
  }
}
