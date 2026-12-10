import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/ui/widgets.dart';
import '../../../core/notifications/local_notification_gateway.dart';
import '../../../l10n/app_localizations.dart';

/// The checks that decide whether reminders arrive on time (NFR-01), each
/// with a button to fix it. Used in onboarding and Settings. Status is
/// re-checked when the app resumes from the system settings screens.
class ReminderHealthPanel extends ConsumerWidget {
  const ReminderHealthPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final health = ref.watch(reminderHealthProvider);
    LocalNotificationGateway gateway() => ref.read(servicesProvider).notifications;

    void recheck() => ref.invalidate(reminderHealthProvider);

    return switch (health) {
      AsyncData(:final value) => GroupedSection(
          children: [
            _Check(
              icon: Icons.notifications_outlined,
              title: l.permNotificationsTitle,
              body: l.permNotificationsBody,
              ok: value.notificationsAllowed,
              action: l.permAllow,
              onFix: () async {
                final granted = await gateway().requestNotificationPermission();
                // Denied twice, Android stops showing the prompt: send the
                // user to the app's notification settings instead.
                if (!granted) await gateway().openAppSettings();
                recheck();
              },
            ),
            if (Platform.isAndroid) ...[
              _Check(
                icon: Icons.alarm,
                title: l.permExactTitle,
                body: l.permExactBody,
                ok: value.exactAlarmsAllowed,
                action: l.permAllow,
                onFix: () async {
                  await gateway().requestExactAlarmPermission();
                  recheck();
                },
              ),
              _Check(
                icon: Icons.battery_saver_outlined,
                title: l.permBatteryTitle,
                body: l.permBatteryBody,
                ok: value.batteryUnrestricted,
                action: l.permOpenSettings,
                onFix: () => gateway().openBatterySettings(),
              ),
              if (value.needsAutostartTip)
                _Check(
                  icon: Icons.restart_alt,
                  title: l.autostartTitle,
                  body: l.autostartBody(_makerName(value)),
                  ok: null,
                  action: l.permOpenSettings,
                  onFix: () => gateway().openAppSettings(),
                ),
            ],
          ],
        ),
      AsyncError(:final error) => Text('$error'),
      _ => const Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        ),
    };
  }

  static String _makerName(ReminderHealth h) => h.manufacturer.isEmpty
      ? ''
      : h.manufacturer[0].toUpperCase() + h.manufacturer.substring(1);
}

class _Check extends StatelessWidget {
  const _Check({
    required this.icon,
    required this.title,
    required this.body,
    required this.ok,
    required this.action,
    required this.onFix,
  });

  final IconData icon;
  final String title;
  final String body;

  /// null = advice that cannot be verified (always offers the button).
  final bool? ok;
  final String action;
  final VoidCallback onFix;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = switch (ok) {
      true => scheme.secondary,
      false => scheme.error,
      null => const Color(0xFFE0A526),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CategoryTile(
              color: color,
              icon: ok == true ? Icons.check_rounded : icon,
              size: 36),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: theme.textTheme.bodyLarge
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(ok == true ? l.permGranted : body,
                    style: theme.textTheme.bodySmall),
                if (ok != true) ...[
                  const SizedBox(height: 10),
                  FilledButton.tonal(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 40),
                      backgroundColor: color.withValues(alpha: 0.14),
                      foregroundColor: color,
                    ),
                    onPressed: onFix,
                    child: Text(action),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
