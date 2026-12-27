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

Added in schema v6 and latest polish:
- **Weekly & monthly achievable goals** (`lib/features/goals/`): separate
  from single-day timed tasks, with progress rings, period navigation
  (`< / >`) for Gregorian or Ethiopian months (including Pagume → Meskerem),
  quick-add, check-off, and edit/delete.
- **Yearly special-day reminders:** birthdays, anniversaries, and personal
  yearly dates in either Gregorian or Ethiopian calendars (with leap-day
  fallbacks for Feb 29 and Pagume 6), optional birth/start year for age or
  milestone counts, advance reminders (on the day, 1/3/7 days before), and
  scheduled OS notifications.
- **Monthly achievements Instagram Story recap**
  (`lib/features/insights/presentation/monthly_recap_screen.dart`): Trackie-
  branded 9:16 card (warm paper `#F6F4F0`, tangerine `#EA6A3A`, real logo)
  captured at 1080×1920 PNG for download or sharing to Instagram Stories,
  plus end-of-month banner and OS reminder.
- **Dual calendars toggle:** Settings → Appearance & region → *Show both
  calendars* displays Ethiopian and Gregorian dates together across the
  Calendar header, month grid, week view, agenda header, and day screen.
- **Portrait lock:** locked to portrait across Dart, Android, and iOS.

Team mode (schema v3; Trackie Pro review flow in schema v5):
- Settings → Team, then a Team tab. Everyone first signs in with their
  email: the server emails a 6-digit code (no passwords). The team (an
  *organization* on the server) and each person's record belong to the
  account, so signing in on a new phone restores the team and open tasks
  without duplicates. Sign out and Delete account are on the Team screen.
- Roles: the person who creates the team is its **owner**; they choose
  **admins** in the web console; everyone else is a **member**. Admins
  share an 8-character invite code; staff join with it. Admins can also
  add people by email in the web console before they install the app.
- An admin assigns a task to one or more people (title, date, optional
  time, priority, notes, checklist steps); each person gets their own
  copy. On their phone it becomes an ordinary Trackie task with a
  reminder.
- A task's life: assigned → in progress → submitted (with a short report)
  → approved, or sent back with what to fix. Only approved tasks count as
  complete. Marking the task done anywhere (timeline, task sheet,
  notification button) asks for the report: on screen at once, otherwise
  through a notification. Members tick checklist steps (offline too) and
  add up to 4 proof photos (camera or gallery, needs a connection). They
  can decline, take back a submission not yet reviewed, or accept a
  declined task after all. Admins approve, send back, cancel (the member's
  task is removed) or reopen; an edit an admin makes in the console moves
  the member's task.
- The team lives on the self-hosted server
  (`server/caregiver_relay/lib/src/orgs.dart`); phones keep a mirror
  (`teams`, `team_members`, `assignments` tables) and work offline.
  Status changes and checklist ticks wait in an outbox and go out on the
  next sync; a change the server refuses (the task changed meanwhile) is
  replaced by the server's state.
- Sync runs on app start and resume, from the Android background job,
  and every minute while the Team screen is open. Linking Telegram from
  the Team screen gives instant messages. There is no push (FCM/APNs)
  yet, so without Telegram an admin learns of a report at their next
  sync.
- Performance: admins see each person's record for 7 days, 30 days or 12
  months: approved, completion rate, on-time rate (handed in by the due
  time, or by the end of the day without one), in review, overdue,
  declined and upcoming. Members see their own record
  (`lib/features/team/domain/team_stats.dart`). The server keeps finished
  assignments for 400 days.
- Company-wide management (people, roles, departments, the task pool,
  the audit log, the profile) is in the web console the server serves at
  `/console`; the admin's Team screen links to it.
- Code: `lib/features/team/`. `test/features/team/team_service_test.dart`
  runs several phones against the real server
  (`server/caregiver_relay`, a dev dependency), so the app and the API
  cannot drift apart unnoticed.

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
- **Crash reporting** is off unless the build passes
  `--dart-define=SENTRY_DSN=https://…` (Sentry, or a self-hosted
  Sentry-compatible service such as GlitchTip;
  `lib/core/errors/error_reporting.dart`). It sends crash reports only: no
  tracing, screenshots or personal data. The privacy policy and
  `docs/store-privacy.md` already describe it.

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

Build with the server and (optionally) crash reporting:

```bash
flutter build appbundle --release \
  --dart-define=TRACKIE_SERVER_URL=https://your-server \
  --dart-define=SENTRY_DSN=https://…   # optional
```

and upload `build/app/outputs/bundle/release/app-release.aab`. Without
`key.properties` the release build is signed with the debug key (Gradle
prints a warning), and Play Console rejects it.

### Database schema snapshots

`drift_schemas/` holds the schema of every version that shipped in a build
(v1, v4, v5, v6; v2 and v3 were never built on their own), and
`test/core/database/migration_test.dart` upgrades from each of them. When
you change `tables.dart`, raise `schemaVersion`, write the migration, then:

```bash
dart run drift_dev schema dump lib/core/database/app_database.dart drift_schemas/
dart run drift_dev schema generate --data-classes --companions drift_schemas/ test/generated_migrations/
flutter test test/core/database/migration_test.dart
```

`drift` is pinned to the same release as `drift_dev` (2.34.0); with a newer
`drift` the dump fails (`allSchemaEntities` missing). Newer `drift_dev`
releases need a newer `analyzer` than the Flutter SDK allows, so move both
together when Flutter allows it.

### Version numbers

Raise the build number (`+N` in `pubspec.yaml`'s `version`) on every
upload to either store.
