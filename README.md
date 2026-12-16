# Trackie

Offline-first daily activity tracker and reminder app for Android and iOS
(Flutter). Built from *Daily Activity Tracker & Reminder App — System
Requirements and Design* (Nov 2, 2026).

## Getting started

```bash
flutter pub get
dart run build_runner build      # Drift database code (lib/core/database/*.g.dart)
flutter gen-l10n                 # also runs automatically on build
flutter test                     # unit + widget tests
flutter run                      # on a real Android device for notification testing
```

Re-run `build_runner` after changing `lib/core/database/tables.dart`.

## Architecture

The UI talks only to repositories and providers. The local SQLite database is
the source of truth, and every alert is handed to the OS so it fires even when
the app is killed.

```
UI (screens, Riverpod providers)
  └─ TaskRepository ─── materialises occurrences, tracking, maintenance
       ├─ AppDatabase (Drift / SQLite)
       └─ ReminderScheduler ─── diffs wanted alerts vs scheduled_notifications
            └─ NotificationGateway → flutter_local_notifications → OS alarms
```

| Path | What it holds |
| --- | --- |
| `lib/core/database/` | Drift tables for every entity in section 6 of the spec |
| `lib/core/notifications/` | `ReminderScheduler` (idempotent alarm sync), the OS gateway, permission checks, and the Done/Snooze action handler |
| `lib/core/background/` | Android maintenance job (midnight, then every 6 hours, survives reboot) |
| `lib/core/platform/` | Battery-optimisation status and settings shortcuts (native side in `MainActivity.kt`) |
| `lib/core/utils/` | `LocalDate`, Ethiopian calendar conversion, Gregorian/Ethiopian month grids |
| `lib/features/tasks/domain/` | Recurrence rules, scheduling policy, `TaskDraft` (pure Dart) |
| `lib/features/tasks/data/` | `TaskRepository` |
| `lib/features/*/presentation/` | Screens |
| `lib/l10n/` | English and Amharic strings |

### Key design decisions

- **Rolling window.** Occurrences are stored only for today + 14 days. The
  calendar projects later dates from each series on the fly, without storing
  them. `Services.maintain()` runs after the first frame, on resume, and from
  the Android background job. It follows device time-zone changes, marks
  overdue occurrences missed, extends the window, and calls
  `ReminderScheduler.resync()`.
- **Idempotent alarm sync.** `resync()` computes the alerts that should exist
  and registers or cancels only the difference. It is safe to call any number
  of times.
- **Alarm cap.** Android drops alarms beyond about 500 per app, and iOS keeps
  only 64 pending notifications. The scheduler registers only the nearest 400
  on Android and 60 on iOS (`SchedulingPolicy`).
- **Time-zone changes.** Tasks are wall-clock plans, so after a time-zone
  change upcoming occurrences move to the same local time in the new zone.
  History and individually edited occurrences keep their original times.
- **Single-occurrence edits.** An occurrence edited or deleted on its own is
  flagged `is_exception`, so series edits and window extension leave it
  alone. Deleted occurrences are soft-deleted and never regenerated.
- **Times.** Recurrence works on local calendar dates in the task's IANA
  zone. Occurrences store UTC instants, and Drift stores datetimes as
  ISO-8601 text (`build.yaml`) so the UTC flag survives a round trip.
- **Missed status.** A pending occurrence becomes missed 30 minutes after its
  scheduled end.
- **Exact alarms.** The app requests `SCHEDULE_EXACT_ALARM` and falls back to
  inexact alarms if it is denied, so a reminder may be late but is never lost.

## Status against the spec

Version 1 ("Must") is feature-complete:
- FR-01: local profile, no account needed
- FR-03 and FR-04: tasks with recurrence (daily, weekdays, weekly, monthly, custom interval, end date, count)
- FR-05: edit or delete one occurrence or the whole series
- FR-07: multiple reminders per task, with a configurable default
- FR-08: reminders survive app kill and reboot. The plugin's boot receiver
  restores alarms, and the background job and app start resync them.
- FR-09: Done, Snooze 10 min and Snooze 30 min on the notification (Android
  allows 3 buttons). Tapping the notification opens the task, where 5, 10
  and 30 min are offered.
- FR-12: Today timeline, week view, month view, and a day view for any date
- FR-14: done, skipped and missed tracking (swipe, action sheet, notification)
- FR-19: categories with name, colour and icon, plus 4 starter categories
- FR-20: language (English/Amharic), calendar (Gregorian/Ethiopian, including
  Ethiopian month grids), theme, default reminder
- Section 8 onboarding: language, calendar, notification and exact-alarm
  permissions, battery-optimisation and OEM auto-start guidance
- NFR-08: delete all data from Settings
- NFR-10: swipe actions are also available as screen-reader actions

Version 2 features built so far:
- FR-17 insights: completion rate (done ÷ (done + missed); skips don't
  count against you), current and best streak, the last 7 days, time spent
  per category and the most-missed tasks, over 7 or 30 days
  (`lib/features/insights/`)
- Quiet hours: reminders that would fire inside the window are not
  registered. High-priority tasks still alert, and snoozes are kept.
- Priority: high-priority tasks carry a flag on the timeline and in the task
  sheet, and bypass quiet hours.

Added in schema v2:
- Ethiopian clock: Settings → Clock shows times as "ጠዋት 3:00" (hours from
  6:00 and 18:00) everywhere, including pickers and notification text
  (`lib/core/utils/ethiopian_time.dart`, `ClockStyleScope`).
- Quick add: the ⚡ button on Today takes one line in English or Amharic
  ("gym tomorrow 7pm", "ነገ ጠዋት 3 ሰዓት ጂም", "ጸሎት በየቀኑ ጠዋት 12 ሰዓት"),
  parsed offline (`quick_add_parser.dart`).
- Calendar layers (Settings): public holidays, Orthodox fasts and feasts
  (Fasika from the Julian computus, Lent, Wednesday/Friday, Filseta…),
  the Islamic calendar (arithmetic Hijri, marked approximate) and prayer
  times (MWL angles, Shafi'i Asr, chosen city: no location permission)
  (`lib/features/observances/`).
- Routines: templates and user routines applied once or repeating
  (`lib/features/routines/`).
- Home-screen widget: today's progress and next three tasks. Android is
  done (`TodayWidgetProvider.kt`); iOS needs a Widget Extension target added
  in Xcode, see `ios/TrackieWidget/README.md`.
- Encrypted backup: Settings → Data. PBKDF2-HMAC-SHA256 (210k rounds) and
  AES-256-GCM, shared as a `.trackie` file; restore replaces all data
  (`lib/features/backup/`).
- Caregiver mode: flag a task and linked caregivers get a Telegram message
  when it is missed. Needs the relay in `server/caregiver_relay` deployed
  behind HTTPS and the app built with
  `--dart-define=TRACKIE_SERVER_URL=https://…` (the older
  `CAREGIVER_RELAY_URL` still works); without it the screen says the
  feature is unavailable. On Android a one-off alarm checks just after a
  flagged task's grace period; on iOS alerts go out when the app opens.

Added in schema v3:
- Team mode (Settings → Team, then a Team tab). Everyone first signs in
  with their email: the server emails a 6-digit code (no passwords). The
  team and each person's record belong to the account, so signing in on a
  new phone restores the team and open tasks without duplicates. Sign out
  and Delete account are on the Team screen. Then a manager creates a team
  and shares an 8-character invite code; staff join with it. The manager
  assigns a task to a member (title, date, optional time, priority, notes).
  On the member's phone it becomes an ordinary Trackie task with a
  reminder. Marking it done anywhere (timeline, task sheet, notification
  button) reports back, optionally with a note; the manager gets a
  notification and sees it under Finished. Members can also decline;
  managers can cancel (the member's task is removed) or reopen.
  - The team lives on the same self-hosted server
    (`server/caregiver_relay/lib/src/teams.dart`); phones keep a mirror
    (`teams`, `team_members`, `assignments` tables) and work offline.
    Status changes wait in an outbox and go out on the next sync.
  - Sync runs on app start and resume, from the Android background job,
    and every minute while the Team screen is open. Linking Telegram from
    the Team screen gives instant messages for new, finished and
    cancelled tasks. There is no push (FCM/APNs) yet, so without Telegram
    a manager learns of a completion at their next sync.
  - Performance: the manager sees each person's record for 7 days, 30
    days or 12 months: done, completion rate, on-time rate (done by the
    due time, or by the end of the day without one), overdue, declined
    and upcoming. Members see their own record
    (`lib/features/team/domain/team_stats.dart`). The server keeps
    finished assignments for 400 days.
  - Code: `lib/features/team/`; tests in
    `test/features/team/team_service_test.dart` run two phones against a
    fake server.

Schema v4 adds members' emails to `team_members`.

Privacy: the policy is `server/caregiver_relay/web/privacy.html`, provided
by Corvex Software Development Company (corvextech5@gmail.com) and served
by the server at `/privacy`. The app links to it from Settings, team sign-in and the
caregiver screen (override with `--dart-define=TRACKIE_PRIVACY_URL=…`).
Store form answers are in `docs/store-privacy.md`.

Not built yet: sign-in for personal (non-team) data and sync of it,
push notifications for team updates,
rescheduling to a suggested free slot,
calendar import/export, location reminders, prayer-time notifications.

## Known gaps and risks

- **iOS background work.** iOS has no equivalent of the Android maintenance
  job, so the window rolls and missed status updates only when the app is
  opened. Up to 60 alerts are registered ahead.
- **Amharic strings** (`lib/l10n/app_am.arb`, `ReminderScheduler._Strings`,
  `NotificationLabels`) are a first draft and need review by a native
  speaker.
- **Device testing** on Samsung, Tecno, Infinix and Xiaomi with battery saver
  on is still the only way to verify NFR-01.
- **Release setup still to do:** the schema snapshot (see below), and a
  crash reporter behind `reportError` in
  `lib/core/errors/error_reporting.dart`.

## Branding

The application ID is `com.corvex.trackie` on Android and iOS (the widget's
App Group is `group.com.corvex.trackie`). The launcher icon and launch
screen come from the logo in `assets/branding/` (drawn by
`tool/make_logo.py`). After changing the logo, regenerate them:

```bash
python3 tool/make_logo.py
dart run flutter_launcher_icons        # config: flutter_launcher_icons.yaml
dart run flutter_native_splash:create  # config: flutter_native_splash.yaml
```

`flutter_launcher_icons` rewrites
`ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS` in
`ios/Runner.xcodeproj/project.pbxproj` to `AppIcon`; set it back to `YES`.

## Releasing

### Android signing

Create the upload keystore once and back it up somewhere safe. Losing it
means you can no longer publish updates.

```bash
keytool -genkey -v -keystore ~/trackie-upload.jks -keyalg RSA \
  -keysize 2048 -validity 10000 -alias upload
```

Then create `android/key.properties`, which is git-ignored:

```properties
storePassword=...
keyPassword=...
keyAlias=upload
storeFile=/home/you/trackie-upload.jks
```

Build with `flutter build appbundle --release` and upload
`build/app/outputs/bundle/release/app-release.aab`. Without
`key.properties` the release build is signed with the debug key (Gradle
prints a warning), and Play Console rejects it.

### Database schema snapshots

Before each release that changes `tables.dart`, and once before the first
release, save the schema so later migrations can be written and tested:

```bash
dart run drift_dev schema dump lib/core/database/app_database.dart drift_schemas/drift_schema_v1.json
```

`drift_dev` must be the same release as `drift`, because a mismatch breaks
this command. Run `flutter pub upgrade drift_dev` first if it fails. With
the current lock file (`drift` 2.34.4, `drift_dev` 2.34.0) it fails, and
upgrading does not help: newer `drift_dev` releases need a newer `analyzer`
than the Flutter SDK allows. Either pin `drift` to the same 2.34.x as
`drift_dev`, or wait for a Flutter release that allows both to move to 2.36.

### Version numbers

Raise the build number (`+N` in `pubspec.yaml`'s `version`) on every
upload to either store.
