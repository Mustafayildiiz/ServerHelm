import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../../models/models.dart';
import '../../services/api_exception.dart';
import '../terminal_repository.dart';
import 'fake_backend.dart';

class FakeTerminalRepository implements TerminalRepository {
  const FakeTerminalRepository(this._backend);

  final FakeBackend _backend;

  @override
  Future<String> open(String serverId, {required String password}) =>
      _backend.call(() {
        final server = _backend.find(_backend.servers, serverId);
        _backend.require(serverId, Capability.terminalOpen.code);
        if (password.length < 10) {
          throw _backend.error(
            ApiErrorCode.invalidCredentials,
            message: 'Parola hatalı.',
          );
        }
        return switch (_backend.serverView(server)['terminal']) {
          'ready' => _backend.newId(),
          'offline' => throw _backend.error(ApiErrorCode.terminalOffline),
          _ => throw _backend.error(ApiErrorCode.terminalDisabled),
        };
      });

  @override
  Future<TerminalConnection> connect(String sessionId) => _backend.call(() {
    final connection = FakeTerminalConnection();
    _backend.terminals.add(connection);
    return connection;
  });
}

/// A terminal that writes back what it gets. `exit` ends it.
class FakeTerminalConnection implements TerminalConnection {
  FakeTerminalConnection() {
    _events.add(const TerminalReady());
    write('Örnek terminal: yazdıkların yalnızca geri yazılır.\r\n$_prompt');
  }

  static const _prompt = '\x1b[32mornek\x1b[0m:\x1b[34m~\x1b[0m\$ ';

  final _events = StreamController<TerminalEvent>();
  var _line = '';

  // For tests.

  final List<int> _sent = [];
  ({int columns, int rows})? size;
  bool isClosed = false;

  /// Everything the user has typed.
  String get sent => utf8.decode(_sent);

  void write(String text) => writeBytes(utf8.encode(text));

  void writeBytes(List<int> bytes) {
    if (!_events.isClosed) {
      _events.add(TerminalOutput(Uint8List.fromList(bytes)));
    }
  }

  void end(TerminalEndReason reason) {
    if (_events.isClosed) return;
    _events.add(TerminalClosed(reason));
    _events.close().ignore();
  }

  // Of the app.

  @override
  Stream<TerminalEvent> get events => _events.stream;

  @override
  void send(List<int> bytes) {
    _sent.addAll(bytes);
    for (final rune in utf8.decode(bytes, allowMalformed: true).runes) {
      switch (rune) {
        case 0x0d:
          if (_line.trim() == 'exit') return end(TerminalEndReason.exit);
          write('\r\n$_prompt');
          _line = '';
        case 0x03:
          write('^C\r\n$_prompt');
          _line = '';
        case 0x7f when _line.isNotEmpty:
          _line = _line.substring(0, _line.length - 1);
          write('\b \b');
        case >= 0x20 && != 0x7f:
          final letter = String.fromCharCode(rune);
          _line += letter;
          write(letter);
      }
    }
  }

  @override
  void resize({required int columns, required int rows}) =>
      size = (columns: columns, rows: rows);

  @override
  void close() {
    isClosed = true;
    _events.close().ignore();
  }
}
