import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/models/models.dart';
import 'package:serverhelm/repositories/fake/fake_terminal.dart';
import 'package:serverhelm/screens/terminal/terminal_keys.dart';
import 'package:xterm2/xterm.dart' show TerminalView;

import 'auth_scenes.dart';
import 'auth_steps.dart';
import 'fake_api.dart';
import 'test_app.dart';

/// What a user does on screen 31.
extension TerminalSteps on TestApp {
  FakeTerminalConnection get connection => backend!.terminals.last;

  /// The text on the screen of the terminal, without the empty lines below it.
  String get output => tester
      .widget<TerminalView>(find.byType(TerminalView))
      .terminal
      .buffer
      .getText()
      .trimRight();

  Future<void> openTerminal([String server = homeServer]) async {
    await go(AppRoutes.server(server));
    await push(AppRoutes.terminal(server));
  }

  Future<void> enterPassword([String password = testPassword]) async {
    await tester.enterText(field(Strings.password), password);
    await tester.pump();
    await tap(Strings.connect);
  }

  /// Signs in to the terminal and waits for its first size.
  Future<void> connectTerminal() async {
    await openTerminal();
    await enterPassword();
    await tester.pump(const Duration(milliseconds: 200));
    await settle();
  }

  Future<void> key(String label) async {
    await tester.tap(
      find.descendant(
        of: find.byType(TerminalKeys),
        matching: find.bySemanticsLabel(label),
      ),
    );
    await settle();
  }

  /// Typed with the keyboard of the phone. The two spaces stand in front of it so that
  /// deleting is noticed.
  Future<void> typeText(String text) async {
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: '  $text',
        selection: TextSelection.collapsed(offset: text.length + 2),
      ),
    );
    await settle();
  }

  Future<void> endTerminal(TerminalEndReason reason) async {
    connection.end(reason);
    await settle();
  }
}

Future<TestApp> _start(WidgetTester tester, Size size) =>
    TestApp.start(tester, session: TestSession.verified, size: size);

/// States of screen 31, for the layout test and the screenshots.
final Map<String, Scene> terminalScenes = {
  'terminal password': (tester, size) async {
    final app = await _start(tester, size);
    await app.openTerminal();
    return app;
  },
  'terminal wrong password': (tester, size) async {
    final app = await _start(tester, size);
    await app.openTerminal();
    await app.enterPassword('short');
    return app;
  },
  'terminal running': (tester, size) async {
    final app = await _start(tester, size);
    await app.connectTerminal();
    return app;
  },
  'terminal ended': (tester, size) async {
    final app = await _start(tester, size);
    await app.connectTerminal();
    await app.endTerminal(TerminalEndReason.idle);
    return app;
  },
  'terminal close question': (tester, size) async {
    final app = await _start(tester, size);
    await app.connectTerminal();
    await app.back();
    return app;
  },
  'terminal disabled': (tester, size) async {
    final app = await _start(tester, size);
    await app.openTerminal(workshopServer);
    return app;
  },
  'terminal offline': (tester, size) async {
    final app = await _start(tester, size);
    await app.openTerminal(nasServer);
    return app;
  },
};
