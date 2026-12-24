import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';

/// Why a backup could not be restored.
enum BackupError {
  /// Not a Trackie backup file.
  notABackup,

  /// The password is wrong, or the file was changed or damaged.
  wrongPassword,

  /// Made by a newer version of the app.
  tooNew,
}

class BackupException implements Exception {
  const BackupException(this.error);
  final BackupError error;

  @override
  String toString() => 'BackupException(${error.name})';
}

/// What a backup held, for the confirmation message.
class BackupSummary {
  const BackupSummary({required this.tasks, required this.exportedAt});
  final int tasks;
  final DateTime exportedAt;
}

/// Password-protected backup of everything the user created, as a single
/// file they can keep on Google Drive, Telegram or a memory card. No
/// account is needed.
///
/// The file is JSON: a header naming the key derivation (PBKDF2-HMAC-SHA256)
/// and cipher (AES-256-GCM) with their salt and nonce, and the encrypted,
/// gzipped table rows. Device-local tables (alarm ids, the caregiver
/// outbox, relay credentials) are left out, and caregiver links are reset on
/// restore because they belong to the old phone.
class BackupService {
  BackupService(this._db, {this.afterRestore, this.iterations = 210000});

  final AppDatabase _db;

  /// Re-registers alarms and rolls the window after a restore.
  final Future<void> Function()? afterRestore;

  /// PBKDF2 rounds for new backups. Stored in the file, so it can be raised
  /// later without breaking old backups.
  final int iterations;

  static const format = 'trackie-backup';
  static const formatVersion = 1;

  /// Tables in the backup, parents before children (the restore order).
  static const tables = [
    'users',
    'categories',
    'tasks',
    'recurrence_rules',
    'occurrences',
    'reminders',
    'activity_logs',
    'routines',
    'routine_items',
    'caregiver_contacts',
    'period_goals',
    'special_days',
  ];

  /// Builds an encrypted backup of all data, protected by [password].
  Future<Uint8List> export(String password) async {
    final payload = <String, Object?>{
      'app': 'trackie',
      'schema': _db.schemaVersion,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'tables': {
        for (final table in tables)
          table: [
            for (final row in await _db.customSelect('SELECT * FROM "$table"').get())
              row.data,
          ],
      },
    };
    return _encryptInIsolate(payload, password, iterations);
  }

  /// Reads a backup without changing anything (checks the password).
  Future<BackupSummary> inspect(Uint8List file, String password) async {
    final payload = await _decryptInIsolate(file, password);
    return _summary(payload);
  }

  /// Replaces all data on the phone with the backup's.
  Future<BackupSummary> restore(Uint8List file, String password) async {
    final payload = await _decryptInIsolate(file, password);
    if ((payload['schema'] as int? ?? 0) > _db.schemaVersion) {
      throw const BackupException(BackupError.tooNew);
    }
    final data = (payload['tables'] as Map).cast<String, Object?>();
    final columns = {
      for (final t in _db.allTables) t.actualTableName: t.$columns.map((c) => c.name).toSet(),
    };

    await _db.transaction(() async {
      // Children before parents, for the foreign keys.
      for (final table in [
        'caregiver_alerts',
        'scheduled_notifications',
        ...tables.reversed,
      ]) {
        await _db.customStatement('DELETE FROM "$table"');
      }
      for (final table in tables) {
        final known = columns[table]!;
        for (final raw in (data[table] as List? ?? const [])) {
          final row = Map<String, Object?>.from(raw as Map)
            ..removeWhere((k, _) => !known.contains(k));
          if (table == 'users') row['onboarding_completed'] = 1;
          if (table == 'caregiver_contacts') {
            row['linked'] = 0;
            row['relay_contact_id'] = null;
            row['pairing_link'] = null;
          }
          if (row.isEmpty) continue;
          final names = row.keys.map((k) => '"$k"').join(', ');
          final marks = List.filled(row.length, '?').join(', ');
          await _db.customStatement(
              'INSERT INTO "$table" ($names) VALUES ($marks)', row.values.toList());
        }
      }
    });
    // Drift streams do not see raw statements; tell them every table changed.
    _db.notifyUpdates({for (final t in _db.allTables) TableUpdate.onTable(t)});
    await afterRestore?.call();
    return _summary(payload);
  }

  static BackupSummary _summary(Map<String, Object?> payload) {
    final tables = (payload['tables'] as Map?) ?? const {};
    final tasks = (tables['tasks'] as List? ?? const [])
        .where((t) => (t as Map)['deleted_at'] == null)
        .length;
    return BackupSummary(
      tasks: tasks,
      exportedAt: DateTime.tryParse('${payload['exportedAt']}') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }

  // ------------------------------------------------------------- encryption

  // Static, so the isolate closures capture only their arguments (an
  // instance method's closure would try to send the database connection).
  static Future<Uint8List> _encryptInIsolate(
          Map<String, Object?> payload, String password, int iterations) =>
      Isolate.run(() => _encrypt(payload, password, iterations));

  static Future<Map<String, Object?>> _decryptInIsolate(
          Uint8List file, String password) =>
      Isolate.run(() => _decrypt(file, password));

  static List<int> _aad(int iterations, String salt) =>
      utf8.encode('$format/$formatVersion/$iterations/$salt');

  static Future<Uint8List> _encrypt(
      Map<String, Object?> payload, String password, int iterations) async {
    final random = Random.secure();
    final salt = List<int>.generate(16, (_) => random.nextInt(256));
    final saltB64 = base64Encode(salt);
    final key = await _kdf(iterations)
        .deriveKeyFromPassword(password: password, nonce: salt);
    final clear = gzip.encode(utf8.encode(jsonEncode(payload)));
    final box = await AesGcm.with256bits().encrypt(
      clear,
      secretKey: key,
      aad: _aad(iterations, saltB64),
    );
    final file = {
      'format': format,
      'version': formatVersion,
      'kdf': {
        'name': 'pbkdf2-hmac-sha256',
        'iterations': iterations,
        'salt': saltB64,
      },
      'cipher': {
        'name': 'aes-256-gcm',
        'nonce': base64Encode(box.nonce),
        'mac': base64Encode(box.mac.bytes),
      },
      'data': base64Encode(box.cipherText),
    };
    return Uint8List.fromList(utf8.encode(jsonEncode(file)));
  }

  static Future<Map<String, Object?>> _decrypt(
      Uint8List bytes, String password) async {
    final Map<String, Object?> file;
    final int iterations;
    final String saltB64;
    final SecretBox box;
    try {
      file = (jsonDecode(utf8.decode(bytes)) as Map).cast<String, Object?>();
      if (file['format'] != format) throw const FormatException();
      if ((file['version'] as int) > formatVersion) {
        throw const BackupException(BackupError.tooNew);
      }
      final kdf = file['kdf'] as Map;
      final cipher = file['cipher'] as Map;
      iterations = kdf['iterations'] as int;
      // A hostile file could ask for billions of rounds and hang the app.
      if (iterations < 10000 || iterations > 5000000) {
        throw const FormatException();
      }
      saltB64 = kdf['salt'] as String;
      box = SecretBox(
        base64Decode(file['data'] as String),
        nonce: base64Decode(cipher['nonce'] as String),
        mac: Mac(base64Decode(cipher['mac'] as String)),
      );
    } on BackupException {
      rethrow;
    } catch (_) {
      throw const BackupException(BackupError.notABackup);
    }

    final key = await _kdf(iterations)
        .deriveKeyFromPassword(password: password, nonce: base64Decode(saltB64));
    final List<int> clear;
    try {
      clear = await AesGcm.with256bits()
          .decrypt(box, secretKey: key, aad: _aad(iterations, saltB64));
    } on SecretBoxAuthenticationError {
      throw const BackupException(BackupError.wrongPassword);
    }
    final payload =
        (jsonDecode(utf8.decode(gzip.decode(clear))) as Map).cast<String, Object?>();
    if (payload['app'] != 'trackie') {
      throw const BackupException(BackupError.notABackup);
    }
    return payload;
  }

  static Pbkdf2 _kdf(int iterations) =>
      Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: iterations, bits: 256);
}
