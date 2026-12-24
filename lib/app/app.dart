import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';

import '../core/background/maintenance_job.dart';
import '../core/database/app_database.dart';
import '../core/platform/home_widget_sync.dart';
import '../core/utils/date_display.dart';
import '../features/goals/domain/special_day_math.dart';
import '../features/goals/presentation/plans_screen.dart';
import '../features/insights/domain/monthly_achievements.dart';
import '../features/insights/presentation/monthly_recap_screen.dart';
import '../features/onboarding/presentation/onboarding_screen.dart';
import '../features/tasks/presentation/occurrence_sheet.dart';
import '../features/team/domain/assignment.dart';
import '../features/team/presentation/assignment_sheet.dart';
import '../l10n/app_localizations.dart';
import 'bootstrap.dart';
import 'home_shell.dart';
import 'providers.dart';
import 'theme/app_theme.dart';

class TrackieApp extends ConsumerStatefulWidget {
  const TrackieApp({super.key});

  @override
  ConsumerState<TrackieApp> createState() => _TrackieAppState();
}

class _TrackieAppState extends ConsumerState<TrackieApp>
    with WidgetsBindingObserver {
  final _navigatorKey = GlobalKey<NavigatorState>();
  StreamSubscription<String>? _taps;
  StreamSubscription<Uri?>? _widgetTaps;
  late final Services _services;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final services = _services = ref.read(servicesProvider);
    _taps = services.notificationTaps.listen(_openOccurrence);
    // A team task marked done while the app is on screen: ask for its
    // report here instead of in a notification.
    services.team.askForReport = (assignmentId) async {
      final context = _navigatorKey.currentState?.overlay?.context;
      if (context == null ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return false;
      }
      // Not awaited: the task's status change must not wait for the dialog.
      unawaited(AssignmentSheet.show(context, assignmentId, askReport: true));
      return true;
    };
    // A task tapped on the home-screen widget.
    _widgetTaps = HomeWidget.widgetClicked.listen(_openFromWidget);

    // Heavy work waits for the first frame so cold start stays fast (NFR-03).
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await services.maintain();
      await scheduleMaintenanceJob(ref.read(locationProvider));
      final launched = services.launchPayload;
      services.launchPayload = null;
      if (launched != null) await _openOccurrence(launched);
      try {
        await _openFromWidget(await HomeWidget.initiallyLaunchedFromHomeWidget());
      } on Exception {
        // No widget support on this platform.
      }
    });
  }

  @override
  void dispose() {
    _taps?.cancel();
    _services.team.askForReport = null;
    _widgetTaps?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back after hours or days, or from a system settings screen: follow any
    // time-zone change, mark missed, roll the window forward, re-register
    // alarms, and re-check permissions.
    if (state == AppLifecycleState.resumed) {
      ref.read(servicesProvider).maintain();
      ref.invalidate(reminderHealthProvider);
    }
  }

  Future<void> _openFromWidget(Uri? uri) async {
    final id = HomeWidgetSync.occurrenceIdFrom(uri);
    if (id != null) await _openOccurrence(id);
  }

  /// Opens the actions for a tapped notification's task, or the team task
  /// it is about.
  Future<void> _openOccurrence(String occurrenceId) async {
    if (ref.read(userProvider).value?.onboardingCompleted != true) return;
    if (occurrenceId.startsWith(monthlyRecapPayloadPrefix)) {
      final context = _navigatorKey.currentState?.overlay?.context;
      if (context == null || !context.mounted) return;
      await MonthlyRecapScreen.open(context);
      return;
    }
    if (occurrenceId.startsWith(specialDayPayloadPrefix)) {
      final context = _navigatorKey.currentState?.overlay?.context;
      if (context == null || !context.mounted) return;
      await PlansScreen.open(context, initialTab: PlansTab.specialDays);
      return;
    }
    if (occurrenceId.startsWith(assignmentPayloadPrefix)) {
      final context = _navigatorKey.currentState?.overlay?.context;
      if (context == null || !context.mounted) return;
      await AssignmentSheet.show(
          context, occurrenceId.substring(assignmentPayloadPrefix.length));
      return;
    }
    final item = await ref.read(taskRepositoryProvider).occurrenceById(occurrenceId);
    final context = _navigatorKey.currentState?.overlay?.context;
    if (item == null || context == null || !context.mounted) return;
    await OccurrenceSheet.show(context, item);
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(userProvider).value;

    return MaterialApp(
      navigatorKey: _navigatorKey,
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      debugShowCheckedModeBanner: false,
      locale: user == null ? null : Locale(user.language),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      themeMode: switch (user?.theme) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      },
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      // Status and navigation bars take the app's colours in both themes.
      builder: (context, child) {
        final scheme = Theme.of(context).colorScheme;
        final dark = scheme.brightness == Brightness.dark;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
            statusBarBrightness: dark ? Brightness.dark : Brightness.light,
            systemNavigationBarColor: scheme.surfaceContainerLow,
            systemNavigationBarIconBrightness:
                dark ? Brightness.light : Brightness.dark,
            systemNavigationBarDividerColor: Colors.transparent,
          ),
          child: ClockStyleScope(
            ethiopian: user?.clockStyle == 'ethiopian',
            child: child!,
          ),
        );
      },
      home: switch (user) {
        null => const Scaffold(body: Center(child: CircularProgressIndicator())),
        User(onboardingCompleted: false) => const OnboardingScreen(),
        _ => const HomeShell(),
      },
    );
  }
}
