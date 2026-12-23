import '../models/models.dart';
import '../services/api_client.dart';

abstract interface class MemberRepository {
  Future<List<Member>> members(String serverId);
  Future<Member> changeRole(String serverId, String userId, Role role);
  Future<void> remove(String serverId, String userId);

  /// One entry for every service of the server.
  Future<List<ServicePermission>> permissions(String serverId, String userId);

  /// Replaces all permissions: a service that is not in the list loses them.
  Future<List<ServicePermission>> updatePermissions(
    String serverId,
    String userId,
    List<ServicePermission> permissions,
  );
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
  Future<Member> changeRole(String serverId, String userId, Role role) =>
      _client.request(
        'PATCH',
        '/servers/$serverId/members/$userId',
        Member.fromJson,
        body: {'role': role.code},
      );

  @override
  Future<void> remove(String serverId, String userId) =>
      _client.send('DELETE', '/servers/$serverId/members/$userId');

  @override
  Future<List<ServicePermission>> permissions(String serverId, String userId) =>
      _client.request(
        'GET',
        '/servers/$serverId/members/$userId/service-permissions',
        (json) => json.list('items', ServicePermission.fromJson),
      );

  @override
  Future<List<ServicePermission>> updatePermissions(
    String serverId,
    String userId,
    List<ServicePermission> permissions,
  ) => _client.request(
    'PUT',
    '/servers/$serverId/members/$userId/service-permissions',
    (json) => json.list('items', ServicePermission.fromJson),
    body: {
      'items': [for (final permission in permissions) permission.toJson()],
    },
  );
}
