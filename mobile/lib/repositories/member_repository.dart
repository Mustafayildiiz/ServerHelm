import '../models/models.dart';
import '../services/api_client.dart';

abstract interface class MemberRepository {
  Future<List<Member>> members(String serverId);
  Future<void> remove(String serverId, String userId);
  Future<MemberPermissions> permissions(String serverId, String userId);

  /// Replaces the preset and all permissions: a code that is not in [grants] is switched
  /// off. [terminal] stays as it is when it is `null`.
  Future<MemberPermissions> updatePermissions(
    String serverId,
    String userId, {
    required Role role,
    required List<PermissionGrant> grants,
    bool? terminal,
  });
}

class ApiMemberRepository implements MemberRepository {
  const ApiMemberRepository(this._client);

  final ApiClient _client;

  @override
  Future<List<Member>> members(String serverId) => _client.request(
    'GET',
    '/servers/$serverId/members',
    (json) => json.list('items', Member.fromJson),
  );

  @override
  Future<void> remove(String serverId, String userId) =>
      _client.send('DELETE', '/servers/$serverId/members/$userId');

  @override
  Future<MemberPermissions> permissions(String serverId, String userId) =>
      _client.request(
        'GET',
        '/servers/$serverId/members/$userId/permissions',
        MemberPermissions.fromJson,
      );

  @override
  Future<MemberPermissions> updatePermissions(
    String serverId,
    String userId, {
    required Role role,
    required List<PermissionGrant> grants,
    bool? terminal,
  }) => _client.request(
    'PUT',
    '/servers/$serverId/members/$userId/permissions',
    MemberPermissions.fromJson,
    body: {
      'role': role.code,
      'grants': [for (final grant in grants) grant.toJson()],
      'terminal': ?terminal,
    },
  );
}
