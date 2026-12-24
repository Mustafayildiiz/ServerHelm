import 'package:dio/dio.dart';

import 'api_docs.dart';
import 'fake_http.dart';

/// A `Server` as in docs/11, with other values where given.
Map<String, Object?> serverJson(
  String id, {
  String name = 'Ev Sunucusu',
  String health = 'ok',
  Map<String, Object?> values = const {},
}) => {
  ...documentedExample('Server'),
  'id': id,
  'name': name,
  'health': health,
  'status': switch (health) {
    'ok' || 'warning' => 'online',
    _ => health,
  },
  'agent_paired': health != 'pending',
  ...values,
};

/// An open alert, as in docs/11.
Map<String, Object?> alertJson(
  String id, {
  String title = 'CPU %92',
  String server = 'Ev Sunucusu',
  Map<String, Object?> values = const {},
}) => {
  ...documentedExample('Alert'),
  'id': id,
  'title': title,
  'server_name': server,
  'status': 'open',
  ...values,
};

/// Answers the requests of screens 3 to 6 from a few lists, through the real network
/// layer. [on] replaces the answer to one call.
class ServerHttp extends FakeHttp {
  ServerHttp({this.servers = const [], this.alerts = const []})
    : super((_) => throw StateError('replaced below')) {
    answer = _answer;
  }

  List<Map<String, Object?>> servers;
  List<Map<String, Object?>> alerts;
  int unread = 0;

  /// Per call, for example `GET /servers`.
  final Map<String, Answer> on = {};

  int count(String call) => calls.where((made) => made == call).length;

  /// Search texts of the list requests, in order. No text is `null`.
  List<String?> get searches => [
    for (final request in requests)
      if (request.call == 'GET /servers') request.uri.queryParameters['q'],
  ];

  ResponseBody listAnswer(RequestOptions request) {
    final text = request.uri.queryParameters['q'] ?? '';
    return jsonAnswer(200, {
      'items': [
        for (final server in servers)
          if ('${server['name']}'.toLowerCase().contains(text.toLowerCase()))
            server,
      ],
    });
  }

  Future<ResponseBody> _answer(RequestOptions request) async {
    final call = '${request.method} ${request.path}';
    if (on[call] case final answer?) return answer(request);
    return switch (call) {
      'GET /servers' => listAnswer(request),
      'GET /alerts' => jsonAnswer(200, {
        'items': alerts.take(3).toList(),
        'next_cursor': alerts.length > 3 ? 'more' : null,
      }),
      'GET /notifications' => jsonAnswer(200, {
        'items': <Object?>[],
        'next_cursor': null,
        'unread_count': unread,
      }),
      _ when call.endsWith('/commands') => jsonAnswer(200, {
        'items': <Object?>[],
        'next_cursor': null,
      }),
      _ => _server(request),
    };
  }

  ResponseBody _server(RequestOptions request) {
    for (final server in servers) {
      if (request.path == '/servers/${server['id']}') {
        return jsonAnswer(200, server);
      }
    }
    return errorAnswer(404, 'not_found');
  }
}
