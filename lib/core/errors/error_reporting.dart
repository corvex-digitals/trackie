import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

/// Where crash reports go: a Sentry DSN, set at build time with
/// `--dart-define=SENTRY_DSN=https://…`. Sentry itself or a self-hosted,
/// Sentry-compatible service such as GlitchTip both work. Empty (the
/// default) means nothing is sent: errors are only logged on the device.
const sentryDsn = String.fromEnvironment('SENTRY_DSN');

bool get crashReportingEnabled => sentryDsn.isNotEmpty;

/// Starts crash reporting when this build has a DSN. Call once in `main`,
/// after [installErrorHandlers]: Sentry's handlers wrap those, so every
/// uncaught error is logged here and reported once by Sentry.
Future<void> startCrashReporting() async {
  if (!crashReportingEnabled) return;
  await SentryFlutter.init((options) {
    options
      ..dsn = sentryDsn
      ..environment = kReleaseMode ? 'production' : (kProfileMode ? 'profile' : 'debug')
      // Crash reports only: no performance tracing, screenshots, view
      // hierarchy, session replay or personal data (IP address, user).
      ..sendDefaultPii = false
      ..attachScreenshot = false
      ..attachViewHierarchy = false
      ..tracesSampleRate = null
      ..enablePrintBreadcrumbs = false
      ..maxBreadcrumbs = 30
      ..beforeSend = _scrub;
  });
}

/// Removes anything that could identify the person, in case an
/// integration added it.
SentryEvent? _scrub(SentryEvent event, Hint hint) {
  event.user = null;
  event.request = null;
  event.serverName = null;
  return event;
}

/// Reports an error the app caught and handled (for example a failed
/// start). Uncaught errors reach Sentry through its own handlers.
void reportError(Object error, StackTrace? stack, {bool fatal = false}) {
  _log(error, stack, fatal: fatal);
  if (crashReportingEnabled) {
    Sentry.captureException(error, stackTrace: stack);
  }
}

void _log(Object error, StackTrace? stack, {required bool fatal}) {
  developer.log(
    fatal ? 'Uncaught error' : 'Error',
    name: 'trackie',
    error: error,
    stackTrace: stack,
    level: fatal ? 1000 : 900,
  );
}

/// Logs framework errors (build/layout/paint) and uncaught async errors on
/// the device. Call once at the start of `main`, after
/// `WidgetsFlutterBinding.ensureInitialized()` and before
/// [startCrashReporting].
void installErrorHandlers() {
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    // Keeps the red error screen and console dump in debug builds.
    previous?.call(details);
    _log(details.exception, details.stack, fatal: !details.silent);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    _log(error, stack, fatal: true);
    return true;
  };
}
