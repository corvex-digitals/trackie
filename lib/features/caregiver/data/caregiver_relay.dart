import '../../../core/server/trackie_server.dart';

export '../../../core/server/trackie_server.dart'
    show RelayDevice, RelayException, trackieServerUrl;

/// A caregiver invitation: the relay's contact id and the link the
/// caregiver opens (a Telegram deep link to the Trackie bot).
class RelayPairing {
  const RelayPairing(this.contactId, this.link);
  final String contactId;
  final String link;
}

/// The caregiver relay (server/caregiver_relay): pairs caregivers' Telegram
/// chats with this phone and forwards missed-task alerts to them. The
/// phone never holds the bot token.
abstract interface class CaregiverRelay {
  Future<RelayDevice> registerDevice();

  Future<RelayPairing> createPairing(RelayDevice device,
      {required String contactName});

  /// Whether the caregiver opened the link and started the bot.
  Future<bool> isLinked(RelayDevice device, String contactId);

  Future<void> removeContact(RelayDevice device, String contactId);

  /// Sends one alert to every linked caregiver. [alertId] makes retries
  /// safe: the relay delivers each id once.
  Future<void> sendMissed(
    RelayDevice device, {
    required String alertId,
    required String userName,
    required String taskTitle,
    required String time,
    required String language,
  });
}

/// [CaregiverRelay] over HTTPS with JSON bodies.
class HttpCaregiverRelay implements CaregiverRelay {
  HttpCaregiverRelay(String baseUrl) : _http = ServerHttp(baseUrl);

  final ServerHttp _http;

  Future<Map<String, Object?>> _call(String method, String path,
          {RelayDevice? device, Map<String, Object?>? body}) =>
      _http.call(method, path, device: device, body: body);

  @override
  Future<RelayDevice> registerDevice() => _http.registerDevice();

  @override
  Future<RelayPairing> createPairing(RelayDevice device,
      {required String contactName}) async {
    final r = await _call('POST', 'v1/contacts',
        device: device, body: {'name': contactName});
    return RelayPairing(r['contactId'] as String, r['link'] as String);
  }

  @override
  Future<bool> isLinked(RelayDevice device, String contactId) async {
    final r = await _call('GET', 'v1/contacts/${Uri.encodeComponent(contactId)}',
        device: device);
    return r['linked'] == true;
  }

  @override
  Future<void> removeContact(RelayDevice device, String contactId) =>
      _call('DELETE', 'v1/contacts/${Uri.encodeComponent(contactId)}',
          device: device);

  @override
  Future<void> sendMissed(
    RelayDevice device, {
    required String alertId,
    required String userName,
    required String taskTitle,
    required String time,
    required String language,
  }) =>
      _call('POST', 'v1/alerts', device: device, body: {
        'alertId': alertId,
        'userName': userName,
        'taskTitle': taskTitle,
        'time': time,
        'language': language,
      });
}
