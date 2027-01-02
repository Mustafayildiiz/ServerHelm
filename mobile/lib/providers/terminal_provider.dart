import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:xterm2/xterm.dart'
    show Terminal, TerminalKey, TerminalTargetPlatform;

import '../models/models.dart';
import '../repositories/repositories.dart';
import '../services/api_exception.dart';
import '../services/background_connection.dart';
import 'app_providers.dart';
import 'form_notifier.dart';

// 31. Terminal. Passwords for `sudo` pass through here: nothing is stored or logged, and
// everything is gone once the screen is closed.

/// Asks for a terminal with the password.
final openTerminalProvider = NotifierProvider.autoDispose
    .family<TerminalOpener, FormStatus, String>(TerminalOpener.new);

class TerminalOpener extends FormNotifier<String> {
  TerminalOpener(this._serverId);

  static const password = 'password';

  final String _serverId;

  @override
  Set<String> get fields => const {password};

  @override
  Future<void> send(String values) async {
    final id = await ref
        .read(repositoriesProvider)
        .terminals
        .open(_serverId, password: values);
    if (!ref.mounted) return;
    ref.read(terminalProvider(_serverId).notifier).connect(id).ignore();
  }

  /// Every message goes below the field: a snackbar would be behind the sheet.
  @override
  Map<String, String> fieldErrors(ApiException error) {
    final own = super.fieldErrors(error);
    return own.isEmpty ? {password: error.message} : own;
  }

  @override
  FormStatus get statusAfterSuccess => const FormStatus();
}

enum TerminalPhase {
  /// Never connected.
  none,
  connecting,
  open,

  /// The last output stays.
  ended,
}

@immutable
class TerminalStatus {
  const TerminalStatus({
    this.terminal,
    this.phase = TerminalPhase.none,
    this.reason = TerminalEndReason.unknown,
    this.ctrl = false,
  });

  /// What is shown, `null` before the first connection.
  final Terminal? terminal;
  final TerminalPhase phase;

  /// Only for [TerminalPhase.ended].
  final TerminalEndReason reason;

  /// Whether the next key goes together with Ctrl.
  final bool ctrl;

  bool get isRunning =>
      phase == TerminalPhase.connecting || phase == TerminalPhase.open;
}

final terminalProvider = NotifierProvider.autoDispose
    .family<TerminalSession, TerminalStatus, String>((_) => TerminalSession());

class TerminalSession extends Notifier<TerminalStatus> {
  static const maxLines = 5000;

  /// How long it stays open while another app is in front.
  static const maxHidden = Duration(minutes: 2);

  /// The keyboard and two fingers change the size in many small steps.
  static const _resizeDelay = Duration(milliseconds: 150);

  TerminalConnection? _connection;
  ByteConversionSink? _output;
  Timer? _resize;
  Timer? _hidden;
  DateTime? _hiddenAt;

  @override
  TerminalStatus build() {
    final lifecycle = AppLifecycleListener(onHide: _hide, onShow: _show);
    ref.onDispose(() {
      lifecycle.dispose();
      _hidden?.cancel();
      _disconnect();
    });
    return const TerminalStatus();
  }

  /// Begins with an empty screen, so that no mode of the last program is left.
  Future<void> connect(String sessionId) async {
    _disconnect();
    final terminal = Terminal(
      maxLines: maxLines,
      platform: TerminalTargetPlatform.android,
      onOutput: _send,
      onResize: (_, _, _, _) => _resizeSoon(),
      // A program on the server must not write to the clipboard of the phone.
      onClipboardStore: (_, _) {},
    );
    state = TerminalStatus(terminal: terminal, phase: TerminalPhase.connecting);
    bool isCurrent() =>
        ref.mounted && state.terminal == terminal && state.isRunning;

    final TerminalConnection connection;
    try {
      connection = await ref
          .read(repositoriesProvider)
          .terminals
          .connect(sessionId);
    } on ApiException {
      if (isCurrent()) _end(TerminalEndReason.connectionLost);
      return;
    }
    if (!isCurrent()) return connection.close();

    _connection = connection;
    // One for the whole session: a letter may arrive in two pieces.
    _output = const Utf8Decoder(allowMalformed: true)
        .startChunkedConversion(_TerminalSink(terminal));
    connection.events.listen((event) {
      if (_connection != connection) return;
      switch (event) {
        case TerminalReady():
          _change(phase: TerminalPhase.open);
        case TerminalOutput(:final bytes):
          _output?.add(bytes);
        case TerminalClosed(:final reason):
          _end(reason);
      }
    });
    // Has to be the first message.
    connection.resize(columns: terminal.viewWidth, rows: terminal.viewHeight);
  }

  void close() {
    if (state.isRunning) _end(TerminalEndReason.closedByUser);
  }

  // Keys.

  void toggleCtrl() => _change(ctrl: !state.ctrl);

  void type(String text) => state.terminal?.textInput(text);

  void paste(String text) {
    _change(ctrl: false);
    state.terminal?.paste(text);
  }

  void press(TerminalKey key) {
    final ctrl = state.ctrl;
    if (ctrl) _change(ctrl: false);
    state.terminal?.keyInput(key, ctrl: ctrl);
  }

  /// Takes what was typed on any keyboard, and what the terminal answers by itself.
  void _send(String data) {
    if (state.phase != TerminalPhase.open) return;
    if (state.ctrl) {
      if (withCtrl(data) case final combined?) {
        data = combined;
        _change(ctrl: false);
      }
    }
    _connection?.send(utf8.encode(data));
  }

  /// The control character for one typed character, `null` if there is none.
  @visibleForTesting
  static String? withCtrl(String data) {
    if (data.length != 1) return null;
    final code = switch (data.codeUnitAt(0)) {
      0x20 => 0,
      0x2d || 0x2f => 0x1f, // - and /
      final code when code >= 0x40 && code < 0x7f => code & 0x1f,
      _ => null,
    };
    return code == null ? null : String.fromCharCode(code);
  }

  void _resizeSoon() {
    _resize?.cancel();
    _resize = Timer(_resizeDelay, () {
      if (state.terminal case final terminal?) {
        _connection?.resize(
          columns: terminal.viewWidth,
          rows: terminal.viewHeight,
        );
      }
    });
  }

  // The app goes to the background.

  void _hide() {
    if (!state.isRunning) return;
    _hiddenAt = ref.read(clockProvider)();
    _hidden = Timer(maxHidden, close);
    const BackgroundConnection().set(keep: true).ignore();
  }

  void _show() {
    _hidden?.cancel();
    // The phone may have slept, and no timer runs then.
    final since = _hiddenAt;
    _hiddenAt = null;
    if (since != null) _endBackground();
    if (since != null &&
        ref.read(clockProvider)().difference(since) >= maxHidden) {
      close();
    }
  }

  void _endBackground() =>
      const BackgroundConnection().set(keep: false).ignore();

  void _change({TerminalPhase? phase, bool? ctrl}) => state = TerminalStatus(
    terminal: state.terminal,
    phase: phase ?? state.phase,
    reason: state.reason,
    ctrl: ctrl ?? state.ctrl,
  );

  void _end(TerminalEndReason reason) {
    _disconnect();
    state = TerminalStatus(
      terminal: state.terminal,
      phase: TerminalPhase.ended,
      reason: reason,
    );
  }

  void _disconnect() {
    _resize?.cancel();
    if (_hiddenAt != null) _endBackground();
    final connection = _connection;
    _connection = null;
    _output = null;
    connection?.close();
  }
}

class _TerminalSink implements Sink<String> {
  const _TerminalSink(this._terminal);

  final Terminal _terminal;

  @override
  void add(String data) => _terminal.write(data);

  @override
  void close() {}
}
