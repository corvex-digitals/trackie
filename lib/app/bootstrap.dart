import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../core/database/app_database.dart';
import '../core/notifications/local_notification_gateway.dart';
import '../core/notifications/notification_actions_handler.dart';
import '../core/notifications/reminder_scheduler.dart';
import '../core/platform/home_widget_sync.dart';
import '../features/backup/data/backup_service.dart';
import '../core/background/maintenance_job.dart';
import '../features/caregiver/data/caregiver_relay.dart';
import '../features/caregiver/data/caregiver_service.dart';
import '../features/categories/data/category_repository.dart';
import '../features/goals/data/goals_repository.dart';
import '../features/routines/data/routine_repository.dart';
import '../features/settings/data/settings_repository.dart';
import '../features/tasks/data/task_repository.dart';
import '../features/tasks/domain/scheduling.dart';
import '../features/team/data/team_client.dart';
import '../features/team/data/team_service.dart';

/// The app's long-lived services, built once per isolate (the UI isolate,
/// the notification-action isolate and the background maintenance job each
/// build their own; the database connection is shared between them).
class Services {
  Services._({
    required this.db,
    required this.notifications,
    required this.scheduler,
    required this.tasks,
    required this.categories,
    required this.settings,
    required this.routines,
    required this.goals,
    required this.backup,
    required this.caregiver,
    required this.team,
    required this.timezone,
  });

  final AppDatabase db;
  final LocalNotificationGateway notifications;
  final ReminderScheduler scheduler;
  final TaskRepository tasks;
  final CategoryRepository categories;
  final SettingsRepository settings;
  final RoutineRepository routines;
  final GoalsRepository goals;
  final BackupService backup;
  final CaregiverService caregiver;
  final TeamService team;

  /// The device's IANA time zone at startup, e.g. `Africa/Addis_Ababa`.
  final String timezone;

  final _taps = StreamController<String>.broadcast();

  /// Occurrence ids of notifications the user tapped while the app was
  /// running. The UI opens that task.
  Stream<String> get notificationTaps => _taps.stream;

  /// Occurrence id of the notification that launched the app, if any.
  String? launchPayload;

  static Future<Services> create({bool background = false}) async {
    tzdata.initializeTimeZones();
    final zone = await deviceZone();
    tz.setLocalLocation(tz.getLocation(zone));

    final db = AppDatabase.open();
    final user = await (db.select(db.users)..limit(1)).getSingleOrNull();

    late final Services services;
    final gateway = await LocalNotificationGateway.initialize(
      labels: NotificationLabels.forLanguage(user?.language),
      // Button pressed, or notification tapped, while the app is running.
      onResponse: (response) async {
        final handled = await handleNotificationAction(services, response);
        final id = response.payload;
        if (!handled && id != null && id.isNotEmpty) services._taps.add(id);
      },
      onBackgroundResponse: onBackgroundNotificationResponse,
    );
    final scheduler = ReminderScheduler(
      db,
      gateway,
      maxAlarms: Platform.isIOS
          ? SchedulingPolicy.maxScheduledAlarmsIos
          : SchedulingPolicy.maxScheduledAlarmsAndroid,
    );
    final tasks = TaskRepository(db, scheduler);
    final homeWidget = HomeWidgetSync(db, tasks);
    tasks.onChanged = homeWidget.refresh;
    final goals = GoalsRepository(db, gateway);
    final settings = SettingsRepository(
      db,
      onLanguageChanged: (language) async {
        // Re-render pending notifications and their buttons in the new language.
        gateway.labels = NotificationLabels.forLanguage(language);
        await scheduler.rebuildAll(DateTime.now().toUtc());
        await goals.syncSpecialDayReminders(tz.local);
        await goals.syncMonthlyRecapReminder(tz.local);
        await homeWidget.refresh();
      },
      onRemindersChanged: () => scheduler.resync(DateTime.now().toUtc()),
      onNotificationTextChanged: () async {
        await scheduler.rebuildAll(DateTime.now().toUtc());
        await goals.syncSpecialDayReminders(tz.local);
        await goals.syncMonthlyRecapReminder(tz.local);
        await homeWidget.refresh();
      },
    );
    final team = TeamService(
      db,
      trackieServerUrl.isEmpty ? null : HttpTeamClient(trackieServerUrl),
      tasks,
      gateway,
    );
    // Completing a task a manager assigned reports back to them.
    tasks.onStatusChanged = team.onOccurrenceStatus;
    services = Services._(
      db: db,
      notifications: gateway,
      scheduler: scheduler,
      tasks: tasks,
      categories: CategoryRepository(db),
      settings: settings,
      routines: RoutineRepository(db, tasks),
      goals: goals,
      // Restoring replaces every alarm-bearing row: cancel what the OS
      // holds, then rebuild from the restored data.
      backup: BackupService(db, afterRestore: () async {
        await scheduler.cancelAll();
        await services.maintain();
      }),
      caregiver: CaregiverService(
        db,
        trackieServerUrl.isEmpty ? null : HttpCaregiverRelay(trackieServerUrl),
      ),
      team: team,
      timezone: zone,
    );

    if (!background) {
      await tasks.ensureLocalUser(zone);
      services.launchPayload = await gateway.launchPayload();
    }
    return services;
  }

  /// Section 7 maintenance with the current device time zone. Runs after the
  /// first frame on start, on resume and from the background job.
  Future<void> maintain() async {
    final zone = await deviceZone();
    tz.setLocalLocation(tz.getLocation(zone));
    await tasks.runMaintenance(deviceZone: zone);
    await goals.syncSpecialDayReminders(tz.getLocation(zone));
    await goals.syncMonthlyRecapReminder(tz.getLocation(zone));
    // Caregiver alerts for anything just marked missed, and a wake-up for
    // the next flagged task. Network errors leave alerts queued.
    if (caregiver.available) {
      await caregiver.refreshLinks();
      await caregiver.process();
      await scheduleCaregiverCheck(await caregiver.nextCheckAt());
    }
    // Team assignments in, completions out. Offline is fine: changes wait.
    if (team.available) {
      try {
        await team.sync();
      } catch (_) {}
    }
  }

  /// Erases all data and starts over with a fresh profile (NFR-08).
  Future<void> deleteAllData() async {
    await tasks.deleteAllData();
    await tasks.ensureLocalUser(await deviceZone());
  }

  Future<void> dispose() async {
    await _taps.close();
    await db.close();
  }

  static Future<String> deviceZone() async {
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.getLocation(info.identifier); // validate
      return info.identifier;
    } catch (_) {
      return 'Africa/Addis_Ababa';
    }
  }
}
