import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/models/models.dart';
import 'package:serverhelm/repositories/repositories.dart';
import 'package:serverhelm/services/api_client.dart';
import 'package:serverhelm/services/api_exception.dart';
import 'package:serverhelm/services/secure_store.dart';
import 'package:serverhelm/services/session.dart';

import '../support/fake_api.dart';

/// Real WebSockets to a small server in the test.
void main() {
  late HttpServer server;
  late TerminalRepository terminals;
  late Completer<WebSocket> accepted;
  final requests = <HttpRequest>[];

  setUp(() async {
    requests.clear();
    accepted = Completer();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      requests.add(request);
      if (request.uri.path.contains('gone')) {
        request.response.statusCode = 404;
        return request.response.close();
      }
      accepted.complete(await WebSocketTransformer.upgrade(request));
    });
    final session = SessionManager(MemorySecureStore());
    await session.open(
      AuthResponse(
        accessToken: 'test-access-1',
        refreshToken: 'test-refresh-1',
        user: testUser(),
      ),
    );
    terminals = ApiTerminalRepository(
      ApiClient(
        baseUrl: Uri.parse('http://127.0.0.1:${server.port}'),
        session: session,
      ),
    );
  });
  tearDown(() => server.close(force: true));

  test('the token is in a header and not in the address', () async {
    final connection = await terminals.connect('abc');

    expect('${requests.single.uri}', '/api/v1/terminal/abc/stream');
    expect(
      requests.single.headers.value('authorization'),
      'Bearer test-access-1',
    );
    connection.close();
  });

  test('messages go both ways', () async {
    final connection = await terminals.connect('abc');
    final backend = await accepted.future;
    final received = <Object?>[];
    final closed = Completer<void>();
    backend.listen(received.add, onDone: closed.complete);

    connection
      ..resize(columns: 1, rows: 900)
      ..send(utf8.encode('ğ'))
      // More than the backend takes at once.
      ..send(List.filled(70000, 97));
    backend
      ..add(jsonEncode({'type': 'ready'}))
      ..add([0xc4])
      ..add([0x9f])
      ..add(jsonEncode({'type': 'later'}))
      ..add(jsonEncode({'type': 'closed', 'reason': 'idle'}));
    final events = await connection.events.toList();
    connection.close();
    await closed.future;

    expect(events, [
      isA<TerminalReady>(),
      isA<TerminalOutput>().having((it) => it.bytes, 'bytes', [0xc4]),
      isA<TerminalOutput>().having((it) => it.bytes, 'bytes', [0x9f]),
      isA<TerminalClosed>().having(
        (it) => it.reason,
        'reason',
        TerminalEndReason.idle,
      ),
    ]);
    expect(jsonDecode(received.first! as String), {
      'type': 'resize',
      'cols': 2,
      'rows': 500,
    });
    expect(received[1], utf8.encode('ğ'));
    final rest = received.skip(2).cast<List<int>>();
    expect(rest.every((part) => part.length <= 64 * 1024), isTrue);
    expect(rest.expand((part) => part), hasLength(70000));
  });

  test('closing says that the user wanted it', () async {
    final connection = await terminals.connect('abc');
    final backend = await accepted.future;
    final done = backend.drain<void>();
    connection.events.listen((_) {});
    await pumpEventQueue();

    connection.close();
    await done;

    expect(backend.closeCode, WebSocketStatus.normalClosure);
  });

  for (final (name, end) in <(String, Future<void> Function(WebSocket))>[
    ('an end without a reason', (socket) => socket.close()),
    ('an unreadable message', (socket) async => socket.add('<html>')),
  ]) {
    test('$name is a lost connection', () async {
      final connection = await terminals.connect('abc');
      await end(await accepted.future);

      expect(
        (await connection.events.last as TerminalClosed).reason,
        TerminalEndReason.connectionLost,
      );
      connection.close();
    });
  }

  test('a session that is over is an error of the API', () async {
    await expectLater(
      terminals.connect('gone'),
      throwsA(
        isA<ApiException>().having(
          (error) => error.code,
          'code',
          const ApiException.network().code,
        ),
      ),
    );
  });
}
