import 'dart:io' show ContentType;
import 'dart:typed_data';

import '../../../core/server/trackie_server.dart';

/// The Trackie server's organization API (Trackie Pro, see
/// server/caregiver_relay/lib/src/orgs.dart). The app calls an organization
/// a team. Responses are the server's JSON; [TeamService] turns them into
/// rows.
abstract interface class TeamClient {
  Future<RelayDevice> registerDevice();

  /// Emails a 6-digit sign-in code to [email].
  Future<void> requestLoginCode(RelayDevice device,
      {required String email, required String language});

  /// `{account: {id, email}}`; this phone is then signed in.
  Future<Map<String, Object?>> verifyLoginCode(RelayDevice device,
      {required String email, required String code});

  /// `{account, orgs: [{org, me}]}`.
  Future<Map<String, Object?>> me(RelayDevice device);

  /// Signs this phone out.
  Future<void> logout(RelayDevice device);

  /// Deletes the account; organizations it owns are closed.
  Future<void> deleteAccount(RelayDevice device);

  /// `{org, me}`; the caller becomes the owner.
  Future<Map<String, Object?>> createOrg(RelayDevice device,
      {required String name, required String displayName, required String language});

  /// `{org, me}`.
  Future<Map<String, Object?>> joinOrg(RelayDevice device,
      {required String code, required String displayName, required String language});

  /// `{org, me, members, departments}`.
  Future<Map<String, Object?>> getOrg(RelayDevice device, String orgId);

  /// Owner only.
  Future<void> deleteOrg(RelayDevice device, String orgId);

  /// A new invite code (the old one stops working).
  Future<String> rotateInvite(RelayDevice device, String orgId);

  /// An admin removes someone, or a member leaves ([memberId] is their own).
  Future<void> removeMember(RelayDevice device, String orgId, String memberId);

  /// Link that connects this member's Telegram to the bot.
  Future<String> telegramLink(RelayDevice device, String orgId);

  /// Admin. With `assigneeIds`, `{assignments: [...]}`; with `assigneeId`,
  /// the assignment.
  Future<Map<String, Object?>> createAssignment(
      RelayDevice device, String orgId, Map<String, Object?> assignment);

  /// `{assignments, seq}` changed after [since].
  Future<Map<String, Object?>> assignments(
      RelayDevice device, String orgId, {required int since});

  /// The assignment after the change.
  Future<Map<String, Object?>> setStatus(RelayDevice device, String orgId,
      String assignmentId, {required String status, String? note});

  /// Assignee ticks or unticks a checklist step; the assignment after it.
  Future<Map<String, Object?>> tick(RelayDevice device, String orgId,
      String assignmentId, String itemId, {required bool done});

  /// Assignee adds a proof photo; `{photo, assignment}`.
  Future<Map<String, Object?>> addPhoto(RelayDevice device, String orgId,
      String assignmentId, Uint8List bytes, {required String mimeType});

  /// The image (assignee or admin).
  Future<Uint8List> photo(
      RelayDevice device, String orgId, String assignmentId, String photoId);

  /// Assignee removes a photo while the task is open.
  Future<void> deletePhoto(
      RelayDevice device, String orgId, String assignmentId, String photoId);
}

class HttpTeamClient implements TeamClient {
  HttpTeamClient(String baseUrl) : _http = ServerHttp(baseUrl);

  final ServerHttp _http;

  String _o(String orgId) => 'v1/orgs/${Uri.encodeComponent(orgId)}';
  String _a(String orgId, String assignmentId) =>
      '${_o(orgId)}/assignments/${Uri.encodeComponent(assignmentId)}';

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
  Future<Map<String, Object?>> createOrg(RelayDevice device,
          {required String name,
          required String displayName,
          required String language}) =>
      _http.call('POST', 'v1/orgs', device: device, body: {
        'name': name,
        'displayName': displayName,
        'language': language,
      });

  @override
  Future<Map<String, Object?>> joinOrg(RelayDevice device,
          {required String code,
          required String displayName,
          required String language}) =>
      _http.call('POST', 'v1/orgs/join', device: device, body: {
        'code': code,
        'displayName': displayName,
        'language': language,
      });

  @override
  Future<Map<String, Object?>> getOrg(RelayDevice device, String orgId) =>
      _http.call('GET', _o(orgId), device: device);

  @override
  Future<void> deleteOrg(RelayDevice device, String orgId) =>
      _http.call('DELETE', _o(orgId), device: device);

  @override
  Future<String> rotateInvite(RelayDevice device, String orgId) async =>
      (await _http.call('POST', '${_o(orgId)}/invite',
          device: device, body: const {}))['inviteCode'] as String;

  @override
  Future<void> removeMember(RelayDevice device, String orgId, String memberId) =>
      _http.call('DELETE',
          '${_o(orgId)}/members/${Uri.encodeComponent(memberId)}',
          device: device);

  @override
  Future<String> telegramLink(RelayDevice device, String orgId) async =>
      (await _http.call('POST', '${_o(orgId)}/telegram',
          device: device, body: const {}))['link'] as String;

  @override
  Future<Map<String, Object?>> createAssignment(
          RelayDevice device, String orgId, Map<String, Object?> assignment) =>
      _http.call('POST', '${_o(orgId)}/assignments',
          device: device, body: assignment);

  @override
  Future<Map<String, Object?>> assignments(RelayDevice device, String orgId,
          {required int since}) =>
      _http.call('GET', '${_o(orgId)}/assignments',
          device: device, query: {'since': '$since'});

  @override
  Future<Map<String, Object?>> setStatus(
          RelayDevice device, String orgId, String assignmentId,
          {required String status, String? note}) =>
      _http.call('POST', '${_a(orgId, assignmentId)}/status',
          device: device, body: {'status': status, 'note': ?note});

  @override
  Future<Map<String, Object?>> tick(RelayDevice device, String orgId,
          String assignmentId, String itemId, {required bool done}) =>
      _http.call('POST',
          '${_a(orgId, assignmentId)}/checklist/${Uri.encodeComponent(itemId)}',
          device: device, body: {'done': done});

  @override
  Future<Map<String, Object?>> addPhoto(RelayDevice device, String orgId,
          String assignmentId, Uint8List bytes, {required String mimeType}) =>
      _http.upload('${_a(orgId, assignmentId)}/photos', bytes,
          device: device, contentType: ContentType.parse(mimeType));

  @override
  Future<Uint8List> photo(RelayDevice device, String orgId,
          String assignmentId, String photoId) =>
      _http.download(
          '${_a(orgId, assignmentId)}/photos/${Uri.encodeComponent(photoId)}',
          device: device);

  @override
  Future<void> deletePhoto(RelayDevice device, String orgId,
          String assignmentId, String photoId) =>
      _http.call('DELETE',
          '${_a(orgId, assignmentId)}/photos/${Uri.encodeComponent(photoId)}',
          device: device);
}
