import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import '../models/json.dart';
import '../models/models.dart';
import '../services/api_client.dart';

abstract interface class TerminalRepository {
  /// Asks for a terminal with the password of the signed-in user. Returns the id for
  /// [connect], which has to follow within 30 seconds.
  Future<String> open(String serverId, {required String password});

  Future<TerminalConnection> connect(String sessionId);
}

/// What arrives from a terminal.
sealed class TerminalEvent {
  const TerminalEvent();
}

/// The shell runs, and takes input from now on.
final class TerminalReady extends TerminalEvent {
  const TerminalReady();
}

final class TerminalOutput extends TerminalEvent {
  const TerminalOutput(this.bytes);

  /// A piece of the output. It may end in the middle of a letter.
  final Uint8List bytes;
}

/// The last event.
final class TerminalClosed extends TerminalEvent {
  const TerminalClosed(this.reason);

  final TerminalEndReason reason;
}

/// An open terminal. What goes through it may hold passwords: never log it.
abstract interface class TerminalConnection {
  /// To be listened to once. Always ends with [TerminalClosed], except after [close].
  Stream<TerminalEvent> get events;

  void send(List<int> bytes);
  void resize({required int columns, required int rows});

  /// Ends the shell.
  void close();
}

class ApiTerminalRepository implements TerminalRepository {
  const ApiTerminalRepository(this._client);

  final ApiClient _client;

  @override
  Future<String> open(String serverId, {required String password}) =>
      _client.request(
        'POST',
        '/servers/$serverId/terminal',
        (json) => json.string('session_id'),
        body: {'password': password},
      );

  @override
  Future<TerminalConnection> connect(String sessionId) async =>
      SocketTerminalConnection(
        await _client.connect('/terminal/$sessionId/stream'),
      );
}

/// The messages of docs/20, Bağlantı.
class SocketTerminalConnection implements TerminalConnection {
  SocketTerminalConnection(this._socket) {
    // Notices a connection that is gone without a word.
    _socket.pingInterval = const Duration(seconds: 30);
  }

  final WebSocket _socket;

  /// The backend takes up to 64 KB at once.
  static const _maxMessage = 32 * 1024;

  @override
  late final Stream<TerminalEvent> events = _read();

  Stream<TerminalEvent> _read() async* {
    try {
      await for (final message in _socket) {
        if (message is List<int>) {
          yield TerminalOutput(Uint8List.fromList(message));
          continue;
        }
        final json = Json(jsonDecode(message as String));
        switch (json.string('type')) {
          case 'ready':
            yield const TerminalReady();
          case 'closed':
            yield TerminalClosed(
              TerminalEndReason.parse(json.string('reason')),
            );
            return;
        }
      }
    } on FormatException {
      // Not from the backend.
    } on IOException {
      // The same as an end without a reason.
    }
    yield const TerminalClosed(TerminalEndReason.connectionLost);
  }

  @override
  void send(List<int> bytes) {
    for (var start = 0; start < bytes.length; start += _maxMessage) {
      _socket.add(
        bytes.sublist(start, math.min(start + _maxMessage, bytes.length)),
      );
    }
  }

  @override
  void resize({required int columns, required int rows}) => _socket.add(
    jsonEncode({
      'type': 'resize',
      'cols': columns.clamp(2, 500),
      'rows': rows.clamp(2, 500),
    }),
  );

  /// The backend takes the normal code for the wish of the user.
  @override
  void close() => _socket.close(WebSocketStatus.normalClosure).ignore();
}
