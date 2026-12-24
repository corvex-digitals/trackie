import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../observances/domain/observances.dart';

/// Profile settings stored on the local user row (FR-20).
class SettingsRepository {
  SettingsRepository(
    this._db, {
    this.onLanguageChanged,
    this.onRemindersChanged,
    this.onNotificationTextChanged,
  });

  final AppDatabase _db;

  /// Lets the notification layer re-render pending alerts in the new
  /// language.
  final Future<void> Function(String language)? onLanguageChanged;

  /// Lets the notification layer re-register alerts after a setting that
  /// decides which alerts exist (quiet hours) changes.
  final Future<void> Function()? onRemindersChanged;

  /// Lets the notification layer re-render pending alerts after a setting
  /// that appears in their text (the clock style) changes.
  final Future<void> Function()? onNotificationTextChanged;

  Stream<User?> watchUser() =>
      (_db.select(_db.users)..limit(1)).watchSingleOrNull();

  Future<void> setLanguage(String code) async {
    await _write(UsersCompanion(language: Value(code)));
    await onLanguageChanged?.call(code);
  }

  Future<void> setCalendarType(String type) =>
      _write(UsersCompanion(calendarType: Value(type)));

  static const _dualCalendarKey = 'show_dual_calendar';

  /// Whether Calendar and Day views show both Ethiopian and Gregorian dates
  /// together (defaults to true).
  Stream<bool> watchDualCalendar() => (_db.select(_db.localPrefs)
        ..where((p) => p.key.equals(_dualCalendarKey)))
      .watchSingleOrNull()
      .map((row) => row == null ? true : row.value == '1');

  Future<void> setDualCalendar(bool showBoth) =>
      _db.into(_db.localPrefs).insertOnConflictUpdate(
            LocalPrefsCompanion.insert(
              key: _dualCalendarKey,
              value: showBoth ? '1' : '0',
            ),
          );

  /// `standard` or `ethiopian` (hours counted from 6:00 and 18:00).
  Future<void> setClockStyle(String style) async {
    await _write(UsersCompanion(clockStyle: Value(style)));
    await onNotificationTextChanged?.call();
  }

  /// Calendar layers shown with tasks (holidays, fasts, prayer times).
  Future<void> setCalendarLayers(Set<CalendarLayer> layers) =>
      _write(UsersCompanion(calendarLayers: Value(CalendarLayer.format(layers))));

  /// City id from `kPrayerCities`.
  Future<void> setPrayerCity(String cityId) =>
      _write(UsersCompanion(prayerCity: Value(cityId)));

  /// `system`, `light` or `dark`.
  Future<void> setTheme(String theme) =>
      _write(UsersCompanion(theme: Value(theme)));

  /// Minutes before start used for new tasks' reminder.
  Future<void> setDefaultReminderOffset(int minutes) =>
      _write(UsersCompanion(defaultReminderOffset: Value(minutes)));

  /// Quiet hours as minutes since local midnight; pass nulls to turn them
  /// off. Alerts already registered are updated straight away.
  Future<void> setQuietHours({required int? start, required int? end}) async {
    assert((start == null) == (end == null));
    await _write(
      UsersCompanion(quietStart: Value(start), quietEnd: Value(end)),
    );
    await onRemindersChanged?.call();
  }

  Future<void> completeOnboarding() =>
      _write(const UsersCompanion(onboardingCompleted: Value(true)));

  Future<void> _write(UsersCompanion values) => _db.update(_db.users).write(
      values.copyWith(updatedAt: Value(DateTime.now().toUtc())));
}
