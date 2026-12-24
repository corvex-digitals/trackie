import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

const _uuid = Uuid();

/// New random UUID v4 for a row id. Public because drift copies column
/// defaults into the generated part file.
String newId() => _uuid.v4();

/// Columns every synced table has: UUID id, timestamps and soft delete
/// (section 6). All DateTime columns hold UTC instants.
mixin SyncColumns on Table {
  TextColumn get id => text().clientDefault(newId)();
  DateTimeColumn get createdAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();
  DateTimeColumn get updatedAt =>
      dateTime().clientDefault(() => DateTime.now().toUtc())();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Single local profile row until accounts arrive (FR-01, FR-20).
class Users extends Table with SyncColumns {
  TextColumn get email => text().nullable()();
  TextColumn get displayName => text().nullable()();
  TextColumn get language => text().withDefault(const Constant('en'))();
  TextColumn get calendarType =>
      text().withDefault(const Constant('gregorian'))();
  TextColumn get timezone => text()();

  /// Minutes since local midnight; null = quiet hours off.
  IntColumn get quietStart => integer().nullable()();
  IntColumn get quietEnd => integer().nullable()();
  IntColumn get defaultReminderOffset =>
      integer().withDefault(const Constant(10))();
  TextColumn get theme => text().withDefault(const Constant('system'))();

  /// `standard` (device 12/24-hour) or `ethiopian` (hours counted from 6:00
  /// and 18:00, e.g. 9:00 → "ጠዋት 3:00"). Added in schema v2.
  TextColumn get clockStyle =>
      text().withDefault(const Constant('standard'))();

  /// Calendar layers shown with the user's tasks, comma-separated:
  /// `holidays`, `orthodox`, `islamic`, `prayer`. Added in schema v2.
  TextColumn get calendarLayers => text().withDefault(const Constant(''))();

  /// City id from `kPrayerCities` used for prayer times. Added in schema v2.
  TextColumn get prayerCity => text().nullable()();

  /// First-launch setup (language, calendar, permissions) finished.
  BoolColumn get onboardingCompleted =>
      boolean().withDefault(const Constant(false))();
}

class Categories extends Table with SyncColumns {
  TextColumn get userId => text().references(Users, #id)();
  TextColumn get name => text().withLength(min: 1, max: 60)();

  /// ARGB colour value.
  IntColumn get color => integer()();
  TextColumn get icon => text()();
}

class Tasks extends Table with SyncColumns {
  TextColumn get userId => text().references(Users, #id)();
  TextColumn get categoryId =>
      text().nullable().references(Categories, #id)();
  TextColumn get title => text().withLength(min: 1, max: 200)();
  TextColumn get notes => text().nullable()();

  /// Local calendar date `YYYY-MM-DD` in [timezone].
  TextColumn get startDate => text()();

  /// Minutes since local midnight; ignored when [isAllDay].
  IntColumn get startMinute => integer().withDefault(const Constant(0))();
  IntColumn get durationMin => integer().withDefault(const Constant(30))();
  TextColumn get priority => text().withDefault(const Constant('normal'))();
  RealColumn get locationLat => real().nullable()();
  RealColumn get locationLng => real().nullable()();
  BoolColumn get isAllDay => boolean().withDefault(const Constant(false))();

  /// Tell linked caregivers when an occurrence is missed. Added in schema v2.
  BoolColumn get caregiverAlert =>
      boolean().withDefault(const Constant(false))();

  /// Server id of the team assignment this task was created from; marking
  /// it done reports back to the manager. Added in schema v3.
  TextColumn get assignmentId => text().nullable()();

  /// IANA zone the wall-clock time is expressed in, e.g. `Africa/Addis_Ababa`.
  TextColumn get timezone => text()();
}

@DataClassName('RecurrenceRuleRow')
class RecurrenceRules extends Table with SyncColumns {
  TextColumn get taskId => text().unique().references(Tasks, #id)();
  TextColumn get frequency => text()(); // daily / weekly / monthly
  IntColumn get interval => integer().withDefault(const Constant(1))();
  TextColumn get byWeekdays => text().nullable()(); // "1,2,3,4,5"
  TextColumn get endDate => text().nullable()(); // YYYY-MM-DD, inclusive
  IntColumn get count => integer().nullable()();
}

@TableIndex(name: 'idx_occurrences_start', columns: {#scheduledStart})
class Occurrences extends Table with SyncColumns {
  TextColumn get taskId => text().references(Tasks, #id)();

  /// The series date this occurrence belongs to. Unique per task, so window
  /// extension is idempotent and a deleted occurrence (soft-deleted row) is
  /// never regenerated.
  TextColumn get occurrenceDate => text()();
  DateTimeColumn get scheduledStart => dateTime()();
  DateTimeColumn get scheduledEnd => dateTime()();
  TextColumn get status => text().withDefault(const Constant('pending'))();
  DateTimeColumn get completedAt => dateTime().nullable()();

  /// True when this occurrence was edited or deleted on its own (FR-05), so
  /// series edits must leave it alone.
  BoolColumn get isException => boolean().withDefault(const Constant(false))();

  @override
  List<Set<Column>> get uniqueKeys => [
        {taskId, occurrenceDate},
      ];
}

class Reminders extends Table with SyncColumns {
  TextColumn get taskId => text().references(Tasks, #id)();

  /// 0 = at start, 10 = ten minutes before.
  IntColumn get offsetMin => integer().withDefault(const Constant(0))();
  TextColumn get type => text().withDefault(const Constant('time'))();
  TextColumn get sound => text().nullable()();
  BoolColumn get vibrate => boolean().withDefault(const Constant(true))();
}

/// Maps occurrence × reminder to the OS notification id, so alerts can be
/// cancelled or rescheduled when a task changes. Device-local; never synced.
@TableIndex(name: 'idx_scheduled_fire_at', columns: {#fireAt})
class ScheduledNotifications extends Table {
  IntColumn get osNotificationId => integer()();
  TextColumn get occurrenceId => text().references(Occurrences, #id)();

  /// Null for a snoozed alert, which is not tied to a reminder row.
  TextColumn get reminderId => text().nullable().references(Reminders, #id)();
  DateTimeColumn get fireAt => dateTime()();
  TextColumn get state =>
      text().withDefault(const Constant('scheduled'))(); // scheduled/fired/cancelled

  @override
  Set<Column<Object>> get primaryKey => {osNotificationId};
}

class ActivityLogs extends Table with SyncColumns {
  TextColumn get occurrenceId => text().references(Occurrences, #id)();
  TextColumn get action => text()(); // done/skipped/snoozed/rescheduled/missed
  DateTimeColumn get at => dateTime()();
  TextColumn get note => text().nullable()();
}

class Routines extends Table with SyncColumns {
  TextColumn get userId => text().references(Users, #id)();
  TextColumn get name => text()();
  TextColumn get description => text().nullable()();
}

class RoutineItems extends Table with SyncColumns {
  TextColumn get routineId => text().references(Routines, #id)();
  TextColumn get title => text()();
  IntColumn get startMinute => integer()();
  IntColumn get durationMin => integer()();
  TextColumn get categoryId =>
      text().nullable().references(Categories, #id)();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}

/// Someone who is told when a caregiver-flagged task is missed. The link to
/// their Telegram chat lives on the caregiver relay; the device only keeps
/// the relay's contact id. Added in schema v2.
class CaregiverContacts extends Table with SyncColumns {
  TextColumn get name => text().withLength(min: 1, max: 80)();

  /// Contact id issued by the relay; null until a pairing is created.
  TextColumn get relayContactId => text().nullable()();

  /// Link the caregiver opens to connect (a Telegram deep link).
  TextColumn get pairingLink => text().nullable()();

  /// True once the caregiver opened the link and the relay confirmed it.
  BoolColumn get linked => boolean().withDefault(const Constant(false))();
}

/// Outbox of missed-task alerts waiting to reach the relay. One row per
/// missed occurrence; device-local, never synced or backed up.
class CaregiverAlerts extends Table {
  TextColumn get occurrenceId => text().references(Occurrences, #id)();

  /// pending / sent / dropped
  TextColumn get state => text().withDefault(const Constant('pending'))();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get sentAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {occurrenceId};
}

/// Device-local key/value settings (e.g. relay credentials). Never synced,
/// never included in backups.
class LocalPrefs extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

/// The team (a Trackie Pro organization) this phone belongs to (at most
/// one), mirrored from the Trackie server. Device-local: membership is tied
/// to this phone's server credentials, so it is not backed up. Added in
/// schema v3.
@DataClassName('TeamRow')
class Teams extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();

  /// `owner`, `admin` or `member` (before schema v5: `manager`).
  TextColumn get role => text()();

  /// This phone's member id in the team.
  TextColumn get memberId => text()();

  /// Join code, known to admins only.
  TextColumn get inviteCode => text().nullable()();

  /// Highest change number synced; the next sync asks for later ones.
  IntColumn get lastSeq => integer().withDefault(const Constant(0))();
  BoolColumn get telegramLinked =>
      boolean().withDefault(const Constant(false))();
  DateTimeColumn get joinedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('TeamMemberRow')
class TeamMembers extends Table {
  TextColumn get id => text()();
  TextColumn get teamId => text()();
  TextColumn get name => text()();
  TextColumn get role => text()();

  /// The member's sign-in email, so a manager knows who is who.
  TextColumn get email => text().nullable()();
  BoolColumn get telegramLinked =>
      boolean().withDefault(const Constant(false))();

  /// Schema v5: the member's department, if the organization uses them.
  TextColumn get department => text().nullable()();

  /// Schema v5: added by email and not signed in yet.
  BoolColumn get pending => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// A task an admin gave a team member, mirrored from the server. Admins
/// see the whole team's; members see their own. Added in schema v3; the
/// review flow (report, approval, checklist, photos) in v5.
@DataClassName('AssignmentRow')
class Assignments extends Table {
  TextColumn get id => text()();
  TextColumn get teamId => text()();
  TextColumn get assigneeId => text()();
  TextColumn get assigneeName => text()();
  TextColumn get creatorName => text()();
  TextColumn get title => text()();
  TextColumn get notes => text().nullable()();

  /// `YYYY-MM-DD`, and minutes since midnight (null = any time that day).
  TextColumn get dueDate => text()();
  IntColumn get dueMinute => integer().nullable()();
  IntColumn get durationMin => integer().withDefault(const Constant(30))();
  TextColumn get priority => text().withDefault(const Constant('normal'))();

  /// assigned / in_progress / submitted / approved / returned / declined /
  /// cancelled (see [AssignmentStatus]).
  TextColumn get status => text()();

  /// The member's note when declining.
  TextColumn get note => text().nullable()();

  /// When the member submitted the work (for on-time rates).
  DateTimeColumn get completedAt => dateTime().nullable()();
  DateTimeColumn get updatedAt => dateTime()();

  /// Schema v5: the member's report, sent with the work.
  TextColumn get report => text().nullable()();

  /// Schema v5: the reviewer's comment, or why it was sent back.
  TextColumn get reviewNote => text().nullable()();
  TextColumn get reviewerName => text().nullable()();
  DateTimeColumn get approvedAt => dateTime().nullable()();

  /// Schema v5: JSON `[{id, text, done}]`.
  TextColumn get checklist => text().withDefault(const Constant('[]'))();

  /// Schema v5: JSON `[{id, type, size, at}]`; the images stay on the server.
  TextColumn get photos => text().withDefault(const Constant('[]'))();

  /// Schema v5, member side: the task was marked done on this phone but
  /// the report has not been written yet.
  BoolColumn get needsReport => boolean().withDefault(const Constant(false))();

  /// Schema v5, member side: checklist ticks not yet sent, JSON
  /// `{itemId: done}`.
  TextColumn get pendingTicks => text().nullable()();

  /// Member side: the local task created for it.
  TextColumn get localTaskId => text().nullable()();

  /// Member side: a status change not yet accepted by the server (offline).
  TextColumn get pendingStatus => text().nullable()();
  TextColumn get pendingNote => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class SyncState extends Table {
  TextColumn get syncTableName => text()();
  DateTimeColumn get lastSyncedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {syncTableName};
}

/// Weekly or monthly achievable item (separate from single-day timed tasks).
/// Added in schema v6.
@DataClassName('PeriodGoal')
class PeriodGoals extends Table with SyncColumns {
  TextColumn get userId => text().references(Users, #id)();
  TextColumn get categoryId =>
      text().nullable().references(Categories, #id)();
  TextColumn get title => text().withLength(min: 1, max: 200)();
  TextColumn get notes => text().nullable()();

  /// `week` or `month`.
  TextColumn get period => text()();

  /// Canonical key:
  /// - weekly: ISO Monday date `YYYY-MM-DD`
  /// - monthly Gregorian: `YYYY-MM`
  /// - monthly Ethiopian: `ET-YYYY-MM`
  TextColumn get periodKey => text()();
  DateTimeColumn get completedAt => dateTime().nullable()();
}

/// Yearly reminder for birthdays, anniversaries and personal special days.
/// Supports both Gregorian and Ethiopian dates. Added in schema v6.
@DataClassName('SpecialDay')
class SpecialDays extends Table with SyncColumns {
  TextColumn get userId => text().references(Users, #id)();
  TextColumn get title => text().withLength(min: 1, max: 200)();

  /// `birthday`, `anniversary` or `other`.
  TextColumn get kind => text().withDefault(const Constant('other'))();

  /// `gregorian` or `ethiopian`.
  TextColumn get calendarType =>
      text().withDefault(const Constant('gregorian'))();
  IntColumn get month => integer()();
  IntColumn get day => integer()();

  /// Optional birth/start year (shows age or years count on the next date).
  IntColumn get startYear => integer().nullable()();

  /// 0 = on the day, 1/3/7 = days before.
  IntColumn get remindDaysBefore => integer().withDefault(const Constant(0))();

  /// Minutes since local midnight when the reminder fires (default 09:00).
  IntColumn get remindMinute => integer().withDefault(const Constant(9 * 60))();
  TextColumn get notes => text().nullable()();
}
