import '../models/models.dart';
import '../services/api_client.dart';

abstract interface class InviteRepository {
  /// Invites that can still be used.
  Future<List<Invite>> invites(String serverId);

  /// [expiresInDays] is 1, 7 or 30, [maxUses] 1 to 50.
  Future<CreatedInvite> create(
    String serverId, {
    required Role role,
    required int expiresInDays,
    required int maxUses,
  });
  Future<void> revoke(String serverId, String inviteId);

  Future<InvitePreview> preview(String code);

  /// Returns the server the user has joined.
  Future<Server> accept(String code);
}

class ApiInviteRepository implements InviteRepository {
  const ApiInviteRepository(this._client);

  final ApiClient _client;

  @override
  Future<List<Invite>> invites(String serverId) => _client.request(
    'GET',
    '/servers/$serverId/invites',
    (json) => json.list('items', Invite.fromJson),
  );

  @override
  Future<CreatedInvite> create(
    String serverId, {
    required Role role,
    required int expiresInDays,
    required int maxUses,
  }) => _client.request(
    'POST',
    '/servers/$serverId/invites',
    CreatedInvite.fromJson,
    body: {
      'role': role.code,
      'expires_in_days': expiresInDays,
      'max_uses': maxUses,
    },
  );

  @override
  Future<void> revoke(String serverId, String inviteId) =>
      _client.send('DELETE', '/servers/$serverId/invites/$inviteId');

  @override
  Future<InvitePreview> preview(String code) => _client.request(
    'POST',
    '/invites/preview',
    InvitePreview.fromJson,
    body: {'code': code},
  );

  @override
  Future<Server> accept(String code) => _client.request(
    'POST',
    '/invites/accept',
    Server.fromJson,
    body: {'code': code},
  );
}
