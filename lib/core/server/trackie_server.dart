import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../database/app_database.dart';

const _rawTrackieServerUrl = String.fromEnvironment(
  'TRACKIE_SERVER_URL',
  defaultValue: String.fromEnvironment('CAREGIVER_RELAY_URL'),
);

String _normalizeBaseUrl(String url) =>
    url.trim().replaceFirst(RegExp(r'/+$'), '');

/// The Trackie server's base URL (without trailing slashes), set at build time:
/// `--dart-define=TRACKIE_SERVER_URL=https://server.example.com`. The older
/// `CAREGIVER_RELAY_URL` name still works. Empty means the online features
/// (teams, caregiver alerts) are unavailable in this build.
final String trackieServerUrl = _normalizeBaseUrl(_rawTrackieServerUrl);

const _rawTrackiePrivacyUrl = String.fromEnvironment('TRACKIE_PRIVACY_URL');

/// The privacy policy page: `--dart-define=TRACKIE_PRIVACY_URL=…`, or the
/// server's own `/privacy` page. Empty when the build has neither.
final String trackiePrivacyUrl = _rawTrackiePrivacyUrl.trim().isNotEmpty
    ? _rawTrackiePrivacyUrl.trim()
    : trackieServerUrl.isEmpty
        ? ''
        : '$trackieServerUrl/privacy';

/// Credentials the server issued to this phone.
class RelayDevice {
  const RelayDevice(this.id, this.secret);
  final String id;
  final String secret;
}

class RelayException implements Exception {
  const RelayException(this.message, {this.status, this.code});
  final String message;

  /// HTTP status, or null for network errors.
  final int? status;

  /// The server's machine-readable reason, e.g. `wrong_code`.
  final String? code;

  /// The phone is not signed in to an account (team mode needs one).
  bool get needsLogin => status == 401 && code == 'login_required';

  /// The server no longer knows the thing asked about (e.g. removed from a
  /// team), as opposed to being unreachable.
  bool get isGone => status == 404 || status == 403 || status == 410;

  @override
  String toString() => 'RelayException: $message';
}

/// JSON over HTTPS to the Trackie server, with the device's bearer token.
class ServerHttp {
  ServerHttp(String baseUrl, {HttpClient? client})
      : _base = Uri.parse(baseUrl.endsWith('/') ? baseUrl : '$baseUrl/'),
        _client = client ??
            (HttpClient()..connectionTimeout = const Duration(seconds: 15));

  final Uri _base;
  final HttpClient _client;

  Future<Map<String, Object?>> call(
    String method,
    String path, {
    RelayDevice? device,
    Map<String, Object?>? body,
    Map<String, String>? query,
  }) async {
    final bytes = await _send(method, path,
        device: device,
        query: query,
        contentType: ContentType.json,
        body: body == null ? null : utf8.encode(jsonEncode(body)));
    if (bytes.isEmpty) return const {};
    try {
      return (jsonDecode(utf8.decode(bytes)) as Map).cast<String, Object?>();
    } on FormatException catch (e) {
      throw RelayException('$e');
    }
  }

  /// Sends raw bytes (an image) and returns the JSON answer.
  Future<Map<String, Object?>> upload(String path, List<int> body,
      {required RelayDevice device, required ContentType contentType}) async {
    final bytes = await _send('POST', path,
        device: device, contentType: contentType, body: body);
    return bytes.isEmpty
        ? const {}
        : (jsonDecode(utf8.decode(bytes)) as Map).cast<String, Object?>();
  }

  /// Fetches raw bytes (an image).
  Future<Uint8List> download(String path, {required RelayDevice device}) =>
      _send('GET', path, device: device);

  Future<Uint8List> _send(
    String method,
    String path, {
    RelayDevice? device,
    Map<String, String>? query,
    ContentType? contentType,
    List<int>? body,
  }) async {
    try {
      var uri = _base.resolve(path);
      if (query != null) uri = uri.replace(queryParameters: query);
      final request =
          await _client.openUrl(method, uri).timeout(const Duration(seconds: 20));
      if (contentType != null) request.headers.contentType = contentType;
      if (device != null) {
        request.headers.set(HttpHeaders.authorizationHeader,
            'Bearer ${device.id}.${device.secret}');
      }
      if (body != null) {
        request.contentLength = body.length;
        request.add(body);
      }
      // Photos can take a while on a slow connection.
      final response = await request
          .close()
          .timeout(Duration(seconds: (body?.length ?? 0) > 100000 ? 90 : 20));
      final builder = BytesBuilder(copy: false);
      await response.forEach(builder.add);
      final bytes = builder.takeBytes();
      if (response.statusCode >= 300) {
        final text = utf8.decode(bytes, allowMalformed: true);
        String? code;
        try {
          code = (jsonDecode(text) as Map)['code'] as String?;
        } catch (_) {}
        throw RelayException('HTTP ${response.statusCode}: $text',
            status: response.statusCode, code: code);
      }
      return bytes;
    } on RelayException {
      rethrow;
    } on Exception catch (e) {
      throw RelayException('$e');
    }
  }

  Future<RelayDevice> registerDevice() async {
    final r = await call('POST', 'v1/devices', body: const {});
    return RelayDevice(r['deviceId'] as String, r['secret'] as String);
  }
}

/// This phone's server credentials, registered on first use and kept in
/// device-local prefs (never synced or backed up). Shared by every online
/// feature so the phone has one identity on the server.
class DeviceCredentials {
  DeviceCredentials(this._db);

  final AppDatabase _db;

  static const _idKey = 'relay_device_id';
  static const _secretKey = 'relay_device_secret';

  Future<RelayDevice> obtain(Future<RelayDevice> Function() register) async {
    final prefs = {
      for (final p in await (_db.select(_db.localPrefs)
            ..where((p) => p.key.isIn([_idKey, _secretKey])))
          .get())
        p.key: p.value,
    };
    final id = prefs[_idKey];
    final secret = prefs[_secretKey];
    if (id != null && secret != null) return RelayDevice(id, secret);

    final device = await register();
    await _db.batch((b) => b.insertAllOnConflictUpdate(_db.localPrefs, [
          LocalPrefsCompanion.insert(key: _idKey, value: device.id),
          LocalPrefsCompanion.insert(key: _secretKey, value: device.secret),
        ]));
    return device;
  }
}
