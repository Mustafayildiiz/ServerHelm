import '../models/models.dart';
import '../services/api_client.dart';

abstract interface class ServerRepository {
  /// Servers the user is a member of. [query] is a part of the name.
  Future<List<Server>> servers({String? query, ServerHealth? health});
  Future<Server> server(String id);
  Future<Server> create({required String name, String? description});

  /// `null` leaves a value as it is, an empty [description] removes it.
  Future<Server> update(String id, {String? name, String? description});
  Future<void> delete(String id);

  /// Connects the agent that shows [code]. The server stays `pending` until the agent
  /// reports for the first time.
  Future<Server> pair(String id, String code);
  Future<Server> revokeAgent(String id);
  Future<Metrics> metrics(String id, MetricsRange range);

  /// [days] is 7, 30 or 90.
  Future<Report> report(String id, {required int days});
}

class ApiServerRepository implements ServerRepository {
  const ApiServerRepository(this._client);

  final ApiClient _client;

  @override
  Future<List<Server>> servers({String? query, ServerHealth? health}) =>
      _client.request(
        'GET',
        '/servers',
        (json) => json.list('items', Server.fromJson),
        query: {'q': query, 'health': health?.code},
      );

  @override
  Future<Server> server(String id) =>
      _client.request('GET', '/servers/$id', Server.fromJson);

  @override
  Future<Server> create({required String name, String? description}) =>
      _client.request(
        'POST',
        '/servers',
        Server.fromJson,
        body: {'name': name, 'description': ?description},
      );

  @override
  Future<Server> update(String id, {String? name, String? description}) =>
      _client.request(
        'PATCH',
        '/servers/$id',
        Server.fromJson,
        body: {'name': ?name, 'description': ?description},
      );

  @override
  Future<void> delete(String id) => _client.send('DELETE', '/servers/$id');

  @override
  Future<Server> pair(String id, String code) => _client.request(
    'POST',
    '/servers/$id/pair',
    Server.fromJson,
    body: {'code': code},
  );

  @override
  Future<Server> revokeAgent(String id) =>
      _client.request('POST', '/servers/$id/agent/revoke', Server.fromJson);

  @override
  Future<Metrics> metrics(String id, MetricsRange range) => _client.request(
    'GET',
    '/servers/$id/metrics',
    Metrics.fromJson,
    query: {'range': range.code},
  );

  @override
  Future<Report> report(String id, {required int days}) => _client.request(
    'GET',
    '/servers/$id/reports',
    Report.fromJson,
    query: {'days': days},
  );
}
