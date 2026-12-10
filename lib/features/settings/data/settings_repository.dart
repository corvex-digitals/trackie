import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';

/// Profile settings stored on the local user row (FR-20).
class SettingsRepository {
  SettingsRepository(
    this._db, {
    this.onLanguageChanged,
    this.onRemindersChanged,
  });

  final AppDatabase _db;

  /// Lets the notification layer re-render pending alerts in the new
  /// language.
  final Future<void> Function(String language)? onLanguageChanged;

  /// Lets the notification layer re-register alerts after a setting that
  /// decides which alerts exist (quiet hours) changes.
  final Future<void> Function()? onRemindersChanged;

  Stream<User?> watchUser() =>
      (_db.select(_db.users)..limit(1)).watchSingleOrNull();

  Future<void> setLanguage(String code) async {
    await _write(UsersCompanion(language: Value(code)));
    await onLanguageChanged?.call(code);
  }

  Future<void> setCalendarType(String type) =>
      _write(UsersCompanion(calendarType: Value(type)));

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
