import 'package:drift/drift.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../core/database/app_database.dart';
import '../../../core/server/trackie_server.dart';
import '../../../core/utils/ethiopian_time.dart';
import '../../tasks/domain/scheduling.dart';
import 'caregiver_relay.dart';

/// Caregiver mode: when a task the user flagged is missed, the people they
/// invited get a Telegram message.
///
/// Detection runs with maintenance (app start and resume, the background
/// job, and a one-off alarm set by [nextCheckAt] for just after the next
/// flagged task's grace period). Alerts go through an outbox, so a phone
/// that is offline sends them once it is back online.
class CaregiverService {
  CaregiverService(this._db, this._relay, {DateTime Function()? clock})
      : _clock = clock ?? (() => DateTime.now().toUtc());

  final AppDatabase _db;

  /// Null when this build has no relay configured.
  final CaregiverRelay? _relay;
  final DateTime Function() _clock;

  bool get available => _relay != null;

  /// Only misses this recent are reported, so turning the feature on does
  /// not send old history.
  static const reportWindow = Duration(hours: 24);

  /// Alerts still unsent after this long are dropped.
  static const giveUpAfter = Duration(hours: 48);

  /// How soon to retry when alerts are waiting to be sent.
  static const retryDelay = Duration(minutes: 15);

  Stream<List<CaregiverContact>> watchContacts() =>
      (_db.select(_db.caregiverContacts)
            ..where((c) => c.deletedAt.isNull())
            ..orderBy([(c) => OrderingTerm.asc(c.createdAt)]))
          .watch();

  /// Invites a caregiver: registers this phone with the relay if needed,
  /// creates the pairing and stores the contact. Returns the link to send
  /// them.
  Future<CaregiverContact> addContact(String name) async {
    final relay = _requireRelay();
    final device = await _device(relay);
    final pairing = await relay.createPairing(device, contactName: name.trim());
    return _db.into(_db.caregiverContacts).insertReturning(
          CaregiverContactsCompanion.insert(
            name: name.trim(),
            relayContactId: Value(pairing.contactId),
            pairingLink: Value(pairing.link),
          ),
        );
  }

  /// Asks the relay which invitations have been accepted.
  Future<void> refreshLinks() async {
    final relay = _relay;
    if (relay == null) return;
    final pending = await (_db.select(_db.caregiverContacts)
          ..where((c) =>
              c.deletedAt.isNull() &
              c.linked.equals(false) &
              c.relayContactId.isNotNull()))
        .get();
    if (pending.isEmpty) return;
    final RelayDevice device;
    try {
      device = await _device(relay);
    } on RelayException {
      // Offline: leave links pending and let the rest of maintenance proceed.
      return;
    }
    for (final c in pending) {
      try {
        if (await relay.isLinked(device, c.relayContactId!)) {
          await (_db.update(_db.caregiverContacts)
                ..where((x) => x.id.equals(c.id)))
              .write(CaregiverContactsCompanion(
                  linked: const Value(true), updatedAt: Value(_clock())));
        }
      } on RelayException {
        // Offline: try again next time.
      }
    }
  }

  Future<void> removeContact(CaregiverContact contact) async {
    final relay = _relay;
    if (relay != null && contact.relayContactId != null) {
      try {
        await relay.removeContact(await _device(relay), contact.relayContactId!);
      } on RelayException {
        // The relay forgets unused contacts eventually; remove locally anyway.
      }
    }
    final now = _clock();
    await (_db.update(_db.caregiverContacts)..where((c) => c.id.equals(contact.id)))
        .write(CaregiverContactsCompanion(
            deletedAt: Value(now), updatedAt: Value(now)));
  }

  /// The name caregivers see in messages ("Almaz missed …").
  Future<void> setDisplayName(String name) async {
    final trimmed = name.trim();
    await _db.update(_db.users).write(UsersCompanion(
        displayName: Value(trimmed.isEmpty ? null : trimmed),
        updatedAt: Value(_clock())));
  }

  /// Turns alerts on or off for a whole task series.
  Future<void> setTaskAlert(String taskId, bool on) =>
      (_db.update(_db.tasks)..where((t) => t.id.equals(taskId))).write(
          TasksCompanion(caregiverAlert: Value(on), updatedAt: Value(_clock())));

  // ------------------------------------------------------------- detection

  /// Queues an alert for every recent miss of a flagged task, then sends
  /// what is queued. Run after maintenance has marked misses.
  Future<void> process() async {
    if (_relay == null) return;
    await _collect();
    await _flush();
  }

  Future<bool> _hasLinkedContact() async {
    final row = await (_db.select(_db.caregiverContacts)
          ..where((c) => c.deletedAt.isNull() & c.linked.equals(true))
          ..limit(1))
        .getSingleOrNull();
    return row != null;
  }

  Future<void> _collect() async {
    if (!await _hasLinkedContact()) return;
    final now = _clock();
    final o = _db.occurrences;
    final rows = await (_db.select(o).join([
      innerJoin(_db.tasks, _db.tasks.id.equalsExp(o.taskId)),
      leftOuterJoin(_db.caregiverAlerts,
          _db.caregiverAlerts.occurrenceId.equalsExp(o.id)),
    ])
          ..where(o.status.equals(OccurrenceStatus.missed.name) &
              o.deletedAt.isNull() &
              _db.tasks.caregiverAlert.equals(true) &
              o.scheduledEnd.isBiggerOrEqualValue(now.subtract(reportWindow)) &
              _db.caregiverAlerts.occurrenceId.isNull()))
        .get();
    for (final r in rows) {
      await _db.into(_db.caregiverAlerts).insert(
            CaregiverAlertsCompanion.insert(
                occurrenceId: r.readTable(o).id, createdAt: now),
            mode: InsertMode.insertOrIgnore,
          );
    }
  }

  Future<void> _flush() async {
    final relay = _relay!;
    final now = _clock();
    final a = _db.caregiverAlerts;
    await (_db.update(a)
          ..where((x) =>
              x.state.equals('pending') &
              x.createdAt.isSmallerThanValue(now.subtract(giveUpAfter))))
        .write(const CaregiverAlertsCompanion(state: Value('dropped')));

    final pending = await (_db.select(a).join([
      innerJoin(_db.occurrences, _db.occurrences.id.equalsExp(a.occurrenceId)),
      innerJoin(_db.tasks, _db.tasks.id.equalsExp(_db.occurrences.taskId)),
    ])
          ..where(a.state.equals('pending')))
        .get();
    if (pending.isEmpty) return;

    final user = await (_db.select(_db.users)..limit(1)).getSingle();
    final RelayDevice device;
    try {
      device = await _device(relay);
    } on RelayException {
      return;
    }
    for (final row in pending) {
      final alert = row.readTable(a);
      final occ = row.readTable(_db.occurrences);
      final task = row.readTable(_db.tasks);
      final local = tz.TZDateTime.from(occ.scheduledStart, tz.getLocation(task.timezone));
      try {
        await relay.sendMissed(
          device,
          alertId: '${device.id}:${occ.id}',
          userName: user.displayName ?? '',
          taskTitle: task.title,
          time: _time(local, user),
          language: user.language,
        );
        await (_db.update(a)..where((x) => x.occurrenceId.equals(alert.occurrenceId)))
            .write(CaregiverAlertsCompanion(
                state: const Value('sent'), sentAt: Value(_clock())));
      } on RelayException {
        await (_db.update(a)..where((x) => x.occurrenceId.equals(alert.occurrenceId)))
            .write(CaregiverAlertsCompanion(attempts: Value(alert.attempts + 1)));
      }
    }
  }

  /// When maintenance should next run for caregiver alerts: just after the
  /// next flagged task becomes missed, or soon if alerts are waiting.
  /// Null when nothing needs checking.
  Future<DateTime?> nextCheckAt() async {
    if (_relay == null || !await _hasLinkedContact()) return null;
    final now = _clock();
    DateTime? next;

    final waiting = await (_db.select(_db.caregiverAlerts)
          ..where((x) => x.state.equals('pending'))
          ..limit(1))
        .getSingleOrNull();
    if (waiting != null) next = now.add(retryDelay);

    final o = _db.occurrences;
    final upcoming = await (_db.select(o).join([
      innerJoin(_db.tasks, _db.tasks.id.equalsExp(o.taskId)),
    ])
          ..where(o.status.equals(OccurrenceStatus.pending.name) &
              o.deletedAt.isNull() &
              _db.tasks.deletedAt.isNull() &
              _db.tasks.caregiverAlert.equals(true) &
              o.scheduledEnd.isBiggerThanValue(
                  now.subtract(SchedulingPolicy.missedGrace)))
          ..orderBy([OrderingTerm.asc(o.scheduledEnd)])
          ..limit(1))
        .getSingleOrNull();
    if (upcoming != null) {
      // One minute after it turns "missed".
      final due = upcoming
          .readTable(o)
          .scheduledEnd
          .add(SchedulingPolicy.missedGrace + const Duration(minutes: 1));
      if (next == null || due.isBefore(next)) next = due;
    }
    return next;
  }

  // ----------------------------------------------------------------- relay

  CaregiverRelay _requireRelay() {
    final relay = _relay;
    if (relay == null) throw const RelayException('No relay configured');
    return relay;
  }

  Future<RelayDevice> _device(CaregiverRelay relay) =>
      DeviceCredentials(_db).obtain(relay.registerDevice);

  static String _time(DateTime local, User user) {
    if (user.clockStyle == 'ethiopian') {
      return EthiopianTime.fromMinuteOfDay(local.hour * 60 + local.minute)
          .format(amharic: user.language == 'am');
    }
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }
}
