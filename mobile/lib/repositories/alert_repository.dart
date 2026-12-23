import '../models/models.dart';
import '../services/api_client.dart';

/// Alerts and the rules that open them.
abstract interface class AlertRepository {
  /// Alerts of all servers of the user, newest first.
  Future<Paged<Alert>> alerts({
    Set<AlertStatus> statuses = const {},
    String? serverId,
    String? cursor,
    int? limit,
  });
  Future<Alert> alert(String id);
  Future<Alert> acknowledge(String id);
  Future<Alert> resolve(String id);

  Future<List<AlertRule>> rules(String serverId);
  Future<AlertRule> createRule(String serverId, NewAlertRule rule);
  Future<AlertRule> updateRule(String id, AlertRuleChanges changes);

  /// Also resolves the active alerts of the rule.
  Future<void> deleteRule(String id);
}

class ApiAlertRepository implements AlertRepository {
  const ApiAlertRepository(this._client);

  final ApiClient _client;

  @override
  Future<Paged<Alert>> alerts({
    Set<AlertStatus> statuses = const {},
    String? serverId,
    String? cursor,
    int? limit,
  }) => _client.request(
    'GET',
    '/alerts',
    (json) => Paged.fromJson(json, Alert.fromJson),
    query: {
      'status': joinCodes(statuses),
      'server_id': serverId,
      'cursor': cursor,
      'limit': limit,
    },
  );

  @override
  Future<Alert> alert(String id) =>
      _client.request('GET', '/alerts/$id', Alert.fromJson);

  @override
  Future<Alert> acknowledge(String id) =>
      _client.request('POST', '/alerts/$id/ack', Alert.fromJson);

  @override
  Future<Alert> resolve(String id) =>
      _client.request('POST', '/alerts/$id/resolve', Alert.fromJson);

  @override
  Future<List<AlertRule>> rules(String serverId) => _client.request(
    'GET',
    '/servers/$serverId/alert-rules',
    (json) => json.list('items', AlertRule.fromJson),
  );

  @override
  Future<AlertRule> createRule(String serverId, NewAlertRule rule) =>
      _client.request(
        'POST',
        '/servers/$serverId/alert-rules',
        AlertRule.fromJson,
        body: rule.toJson(),
      );

  @override
  Future<AlertRule> updateRule(String id, AlertRuleChanges changes) =>
      _client.request(
        'PATCH',
        '/alert-rules/$id',
        AlertRule.fromJson,
        body: changes.toJson(),
      );

  @override
  Future<void> deleteRule(String id) =>
      _client.send('DELETE', '/alert-rules/$id');
}
