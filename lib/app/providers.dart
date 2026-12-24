import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

import '../core/database/app_database.dart';
import '../core/notifications/local_notification_gateway.dart';
import '../core/utils/calendar_month.dart';
import '../core/utils/local_date.dart';
import '../features/backup/data/backup_service.dart';
import '../features/caregiver/data/caregiver_service.dart';
import '../features/team/data/team_service.dart';
import '../features/categories/data/category_repository.dart';
import '../features/goals/data/goals_repository.dart';
import '../features/goals/domain/period_key.dart';
import '../features/insights/domain/insights.dart';
import '../features/insights/domain/monthly_achievements.dart';
import '../features/observances/domain/cities.dart';
import '../features/observances/domain/observances.dart';
import '../features/routines/data/routine_repository.dart';
import '../features/settings/data/settings_repository.dart';
import '../features/tasks/data/task_repository.dart';
import 'bootstrap.dart';

/// Overridden in `main()` with the instance built during startup.
final servicesProvider = Provider<Services>(
  (ref) => throw UnimplementedError('servicesProvider must be overridden'),
);

final taskRepositoryProvider =
    Provider<TaskRepository>((ref) => ref.watch(servicesProvider).tasks);

final settingsRepositoryProvider =
    Provider<SettingsRepository>((ref) => ref.watch(servicesProvider).settings);

final categoryRepositoryProvider =
    Provider<CategoryRepository>((ref) => ref.watch(servicesProvider).categories);

final routineRepositoryProvider =
    Provider<RoutineRepository>((ref) => ref.watch(servicesProvider).routines);

final routinesProvider = StreamProvider<List<RoutineWithSteps>>(
    (ref) => ref.watch(routineRepositoryProvider).watchAll());

final goalsRepositoryProvider =
    Provider<GoalsRepository>((ref) => ref.watch(servicesProvider).goals);

final periodGoalsProvider = StreamProvider.family<List<PeriodGoal>,
    ({GoalPeriod period, String key})>((ref, args) =>
    ref.watch(goalsRepositoryProvider).watchGoals(args.period, args.key));

final specialDaysProvider = StreamProvider<List<SpecialDay>>(
    (ref) => ref.watch(goalsRepositoryProvider).watchSpecialDays());

/// Monthly achievement wrap for one Gregorian or Ethiopian [CalendarMonth],
/// combining tracked task records and that month's goals.
final monthlyAchievementProvider =
    StreamProvider.family<MonthlyAchievement, CalendarMonth>((ref, month) {
  final location = ref.watch(locationProvider);
  final recordsStream = ref
      .watch(taskRepositoryProvider)
      .watchInsightRecords(month.first, month.last, location);
  final monthKey =
      PeriodKeys.monthKey(month.first, ethiopian: month.ethiopian);
  final goalsStream = ref
      .watch(goalsRepositoryProvider)
      .watchGoals(GoalPeriod.month, monthKey);
  return recordsStream.asyncMap((records) async {
    final goals = await goalsStream.first;
    return computeMonthlyAchievement(
      month: month,
      records: records,
      goals: goals,
    );
  });
});

/// Slug of the month whose end-of-month recap prompt the user dismissed.
final monthlyRecapDismissedProvider = StreamProvider<String?>(
    (ref) => ref.watch(goalsRepositoryProvider).watchDismissedRecapMonth());

final userProvider = StreamProvider<User?>(
    (ref) => ref.watch(settingsRepositoryProvider).watchUser());

/// The user's IANA time zone. Follows the device: maintenance updates the
/// profile when the device zone changes.
final timezoneProvider = Provider<String>((ref) =>
    ref.watch(userProvider).value?.timezone ??
    ref.watch(servicesProvider).timezone);

final locationProvider =
    Provider<tz.Location>((ref) => tz.getLocation(ref.watch(timezoneProvider)));

final categoriesProvider = StreamProvider<List<Category>>(
    (ref) => ref.watch(categoryRepositoryProvider).watchAll());

/// Occurrences on the local days `from..to` (inclusive), live-updating.
final rangeOccurrencesProvider = StreamProvider.family<List<OccurrenceView>,
    ({LocalDate from, LocalDate to})>((ref, range) {
  return ref
      .watch(taskRepositoryProvider)
      .watchRange(range.from, range.to, ref.watch(locationProvider));
});

/// The occurrences on one calendar day, live-updating.
final dayOccurrencesProvider =
    Provider.family<AsyncValue<List<OccurrenceView>>, LocalDate>((ref, date) =>
        ref.watch(rangeOccurrencesProvider((from: date, to: date))));

/// Notification permission, exact alarms and battery status (NFR-01).
/// Invalidate it to re-check, e.g. after returning from system settings.
final reminderHealthProvider = FutureProvider<ReminderHealth>(
    (ref) => ref.watch(servicesProvider).notifications.checkHealth());

/// How far back streaks look (FR-17).
const insightsHistoryDays = 365;

/// Statistics for the last [periodDays] days, live-updating (FR-17).
final insightsProvider =
    StreamProvider.family<Insights, int>((ref, periodDays) {
  final location = ref.watch(locationProvider);
  final today = LocalDate.fromDateTime(tz.TZDateTime.now(location));
  return ref
      .watch(taskRepositoryProvider)
      .watchInsightRecords(
          today.addDays(1 - insightsHistoryDays), today, location)
      .map((records) =>
          computeInsights(records, today: today, periodDays: periodDays));
});

/// Whether Calendar shows both Ethiopian and Gregorian dates at once.
final dualCalendarProvider = StreamProvider<bool>(
    (ref) => ref.watch(settingsRepositoryProvider).watchDualCalendar());

/// Calendar layers (holidays, fasts, prayer times) the user turned on.
final calendarLayersProvider = Provider<Set<CalendarLayer>>((ref) =>
    CalendarLayer.parse(ref.watch(userProvider).value?.calendarLayers));

/// Where prayer times are calculated for; Addis Ababa until chosen.
final prayerCityProvider = Provider<PrayerCity>((ref) =>
    prayerCityById(ref.watch(userProvider).value?.prayerCity) ??
    kPrayerCities.first);

final backupServiceProvider =
    Provider<BackupService>((ref) => ref.watch(servicesProvider).backup);

final caregiverServiceProvider =
    Provider<CaregiverService>((ref) => ref.watch(servicesProvider).caregiver);

/// Caregivers the user invited; empty when caregiver mode is unavailable.
final caregiverContactsProvider = StreamProvider<List<CaregiverContact>>((ref) {
  final service = ref.watch(caregiverServiceProvider);
  return service.available ? service.watchContacts() : Stream.value(const []);
});

final teamServiceProvider =
    Provider<TeamService>((ref) => ref.watch(servicesProvider).team);

/// The team this phone belongs to, if any.
final teamProvider = StreamProvider<TeamRow?>((ref) {
  final service = ref.watch(teamServiceProvider);
  return service.available ? service.watchTeam() : Stream.value(null);
});

final teamMembersProvider = StreamProvider<List<TeamMemberRow>>(
    (ref) => ref.watch(teamServiceProvider).watchMembers());

/// A manager sees every assignment of the team; a member only their own.
final teamAssignmentsProvider = StreamProvider<List<AssignmentRow>>(
    (ref) => ref.watch(teamServiceProvider).watchAssignments());

/// The email account this phone is signed in to for team mode.
final teamAccountProvider = StreamProvider<TeamAccount?>((ref) {
  final service = ref.watch(teamServiceProvider);
  return service.available ? service.watchAccount() : Stream.value(null);
});
