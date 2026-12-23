import '../models/models.dart';
import '../services/api_client.dart';

/// Services and the commands sent to them.
abstract interface class ServiceRepository {
  /// [query] is a part of the name.
  Future<List<Service>> services(
    String serverId, {
    String? query,
    ServiceStatus? status,
    ServiceKind? kind,
  });
  Future<Service> service(String id);

  /// Starts, stops or restarts the service.
  ///
  /// [idempotencyKey] is made per tap with `newIdempotencyKey`. Repeating a failed call
  /// with the same key cannot run the command twice.
  Future<Command> run(
    String serviceId,
    CommandAction action, {
    required String idempotencyKey,
  });

  /// Asks the agent for the last [lines] log lines; they arrive in `Command.result`.
  Future<Command> requestLogs(
    String serviceId, {
    int lines = 200,
    required String idempotencyKey,
  });

  Future<Command> command(String id);

  /// Newest first. Without `command.history` it holds only the user's own commands.
  Future<Paged<Command>> commands(
    String serverId, {
    String? serviceId,
    Set<CommandStatus> statuses = const {},
    DateTime? from,
    DateTime? to,
    String? cursor,
    int? limit,
  });
}

class ApiServiceRepository implements ServiceRepository {
  const ApiServiceRepository(this._client);

  final ApiClient _client;

  @override
  Future<List<Service>> services(
    String serverId, {
    String? query,
    ServiceStatus? status,
    ServiceKind? kind,
  }) => _client.request(
    'GET',
    '/servers/$serverId/services',
    (json) => json.list('items', Service.fromJson),
    query: {'q': query, 'status': status?.code, 'kind': kind?.code},
  );

  @override
  Future<Service> service(String id) =>
      _client.request('GET', '/services/$id', Service.fromJson);

  @override
  Future<Command> run(
    String serviceId,
    CommandAction action, {
    required String idempotencyKey,
  }) => _client.request(
    'POST',
    '/services/$serviceId/commands',
    Command.fromJson,
    body: {'action': action.code, 'idempotency_key': idempotencyKey},
  );

  @override
  Future<Command> requestLogs(
    String serviceId, {
    int lines = 200,
    required String idempotencyKey,
  }) => _client.request(
    'POST',
    '/services/$serviceId/logs',
    Command.fromJson,
    body: {'lines': lines, 'idempotency_key': idempotencyKey},
  );

  @override
  Future<Command> command(String id) =>
      _client.request('GET', '/commands/$id', Command.fromJson);

  @override
  Future<Paged<Command>> commands(
    String serverId, {
    String? serviceId,
    Set<CommandStatus> statuses = const {},
    DateTime? from,
    DateTime? to,
    String? cursor,
    int? limit,
  }) => _client.request(
    'GET',
    '/servers/$serverId/commands',
    (json) => Paged.fromJson(json, Command.fromJson),
    query: {
      'service_id': serviceId,
      'status': joinCodes(statuses),
      'from': from,
      'to': to,
      'cursor': cursor,
      'limit': limit,
    },
  );
}
