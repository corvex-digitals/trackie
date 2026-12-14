import '../../../core/server/trackie_server.dart';

/// The Trackie server's team API (see server/caregiver_relay/lib/src/teams.dart).
/// Responses are the server's JSON; [TeamService] turns them into rows.
abstract interface class TeamClient {
  Future<RelayDevice> registerDevice();

  /// Emails a 6-digit sign-in code to [email].
  Future<void> requestLoginCode(RelayDevice device,
      {required String email, required String language});

  /// `{account: {id, email}}`; this phone is then signed in.
  Future<Map<String, Object?>> verifyLoginCode(RelayDevice device,
      {required String email, required String code});

  /// `{account, teams: [{team, me}]}`.
  Future<Map<String, Object?>> me(RelayDevice device);

  /// Signs this phone out.
  Future<void> logout(RelayDevice device);

  /// Deletes the account; teams it manages are closed.
  Future<void> deleteAccount(RelayDevice device);

  /// `{team, me}`; the caller becomes the manager.
  Future<Map<String, Object?>> createTeam(RelayDevice device,
      {required String name, required String displayName, required String language});

  /// `{team, me}`.
  Future<Map<String, Object?>> joinTeam(RelayDevice device,
      {required String code, required String displayName, required String language});

  /// `{team, me, members}`.
  Future<Map<String, Object?>> getTeam(RelayDevice device, String teamId);

  Future<void> deleteTeam(RelayDevice device, String teamId);

  /// A new invite code (the old one stops working).
  Future<String> rotateInvite(RelayDevice device, String teamId);

  Future<void> removeMember(RelayDevice device, String teamId, String memberId);

  /// Link that connects this member's Telegram to the bot.
  Future<String> telegramLink(RelayDevice device, String teamId);

  Future<Map<String, Object?>> createAssignment(
      RelayDevice device, String teamId, Map<String, Object?> assignment);

  /// `{assignments, seq}` changed after [since].
  Future<Map<String, Object?>> assignments(
      RelayDevice device, String teamId, {required int since});

  Future<Map<String, Object?>> setStatus(RelayDevice device, String teamId,
      String assignmentId, {required String status, String? note});
}

class HttpTeamClient implements TeamClient {
  HttpTeamClient(String baseUrl) : _http = ServerHttp(baseUrl);

  final ServerHttp _http;

  String _t(String teamId) => 'v1/teams/${Uri.encodeComponent(teamId)}';

  @override
  Future<RelayDevice> registerDevice() => _http.registerDevice();

  @override
  Future<void> requestLoginCode(RelayDevice device,
          {required String email, required String language}) =>
      _http.call('POST', 'v1/auth/email',
          device: device, body: {'email': email, 'language': language});

  @override
  Future<Map<String, Object?>> verifyLoginCode(RelayDevice device,
          {required String email, required String code}) =>
      _http.call('POST', 'v1/auth/verify',
          device: device, body: {'email': email, 'code': code});

  @override
  Future<Map<String, Object?>> me(RelayDevice device) =>
      _http.call('GET', 'v1/me', device: device);

  @override
  Future<void> logout(RelayDevice device) =>
      _http.call('POST', 'v1/auth/logout', device: device, body: const {});

  @override
  Future<void> deleteAccount(RelayDevice device) =>
      _http.call('DELETE', 'v1/me', device: device);

  @override
  Future<Map<String, Object?>> createTeam(RelayDevice device,
          {required String name,
          required String displayName,
          required String language}) =>
      _http.call('POST', 'v1/teams', device: device, body: {
        'name': name,
        'displayName': displayName,
        'language': language,
      });

  @override
  Future<Map<String, Object?>> joinTeam(RelayDevice device,
          {required String code,
          required String displayName,
          required String language}) =>
      _http.call('POST', 'v1/teams/join', device: device, body: {
        'code': code,
        'displayName': displayName,
        'language': language,
      });

  @override
  Future<Map<String, Object?>> getTeam(RelayDevice device, String teamId) =>
      _http.call('GET', _t(teamId), device: device);

  @override
  Future<void> deleteTeam(RelayDevice device, String teamId) =>
      _http.call('DELETE', _t(teamId), device: device);

  @override
  Future<String> rotateInvite(RelayDevice device, String teamId) async =>
      (await _http.call('POST', '${_t(teamId)}/invite',
          device: device, body: const {}))['inviteCode'] as String;

  @override
  Future<void> removeMember(RelayDevice device, String teamId, String memberId) =>
      _http.call('DELETE',
          '${_t(teamId)}/members/${Uri.encodeComponent(memberId)}',
          device: device);

  @override
  Future<String> telegramLink(RelayDevice device, String teamId) async =>
      (await _http.call('POST', '${_t(teamId)}/telegram',
          device: device, body: const {}))['link'] as String;

  @override
  Future<Map<String, Object?>> createAssignment(
          RelayDevice device, String teamId, Map<String, Object?> assignment) =>
      _http.call('POST', '${_t(teamId)}/assignments',
          device: device, body: assignment);

  @override
  Future<Map<String, Object?>> assignments(RelayDevice device, String teamId,
          {required int since}) =>
      _http.call('GET', '${_t(teamId)}/assignments',
          device: device, query: {'since': '$since'});

  @override
  Future<Map<String, Object?>> setStatus(
          RelayDevice device, String teamId, String assignmentId,
          {required String status, String? note}) =>
      _http.call('POST',
          '${_t(teamId)}/assignments/${Uri.encodeComponent(assignmentId)}/status',
          device: device,
          body: {'status': status, 'note': ?note});
}
