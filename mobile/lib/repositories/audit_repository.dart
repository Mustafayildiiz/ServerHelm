import '../models/models.dart';
import '../services/api_client.dart';

abstract interface class AuditRepository {
  /// Newest first. [query] is a part of a user's or a target's name.
  Future<Paged<AuditLog>> logs(
    String serverId, {
    String? query,
    AuditResult? result,
    String? action,
    String? userId,
    DateTime? from,
    DateTime? to,
    String? cursor,
    int? limit,
  });
}

class ApiAuditRepository implements AuditRepository {
  const ApiAuditRepository(this._client);

  final ApiClient _client;

  @override
  Future<Paged<AuditLog>> logs(
    String serverId, {
    String? query,
    AuditResult? result,
    String? action,
    String? userId,
    DateTime? from,
    DateTime? to,
    String? cursor,
    int? limit,
  }) => _client.request(
    'GET',
    '/servers/$serverId/audit-logs',
    (json) => Paged.fromJson(json, AuditLog.fromJson),
    query: {
      'q': query,
      'result': result?.code,
      'action': action,
      'user_id': userId,
      'from': from,
      'to': to,
      'cursor': cursor,
      'limit': limit,
    },
  );
}
