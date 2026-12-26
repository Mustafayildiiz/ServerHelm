import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/widgets/widgets.dart';

import 'auth_scenes.dart';
import 'fake_api.dart';
import 'fake_http.dart';
import 'server_http.dart';
import 'test_app.dart';

/// What a user does on screen 26.
extension ConsoleSteps on TestApp {
  Finder get consoleInput => find.descendant(
    of: find.byType(ConsoleInput),
    matching: find.byType(TextField),
  );

  String get typed => tester.widget<TextField>(consoleInput).controller!.text;

  Finder chip(String label) => find.byWidgetPredicate(
    (widget) => widget is CommandChip && widget.label == label,
  );

  List<String> get chips => [
    for (final chip in tester.widgetList<CommandChip>(
      find.byType(CommandChip, skipOffstage: false),
    ))
      chip.label,
  ];

  Future<void> tapChip(String label) async {
    await tester.ensureVisible(chip(label));
    await tester.pump();
    await tester.tap(chip(label));
    await settle();
  }

  Future<void> type(String line) async {
    await tester.enterText(consoleInput, line);
    await tester.pump();
  }

  /// Types [line] and sends it with the button.
  Future<void> run(String line) async {
    await type(line);
    await tester.tap(find.bySemanticsLabel(Strings.run));
    await settle();
  }

  /// Presses a button of the question in the panel.
  Future<void> answer(String label) async {
    await tester.tap(
      find.descendant(
        of: find.byType(ConsolePanel),
        matching: find.widgetWithText(AppButton, label),
      ),
    );
    await settle();
  }

  /// The commands of the output, each followed by its lines, oldest first.
  List<List<String>> get output => [
    if (find.byType(ConsoleOutput).evaluate().isNotEmpty)
      for (final block
          in tester.widget<ConsoleOutput>(find.byType(ConsoleOutput)).blocks)
        [block.command, for (final line in block.lines) line.plainText],
  ];

  /// Lets time pass until the commands have ended.
  Future<void> wait({int seconds = 8}) async {
    for (var i = 0; i < seconds; i += 2) {
      await tester.pump(const Duration(seconds: 2));
      await settle();
    }
  }
}

/// Screen 26 and its states.
final consoleScenes = <String, Scene>{
  '26-konsol': (tester, size) async {
    final app = await _open(tester, size);
    await app.run('status');
    await app.run('restart minecraft');
    await app.answer(Strings.actionRestart);
    await app.wait();
    await app.run('help');
    return app;
  },
  '26-konsol-ilk': _open,
  '26-konsol-log': (tester, size) async {
    final app = await _open(tester, size);
    await app.run('logs minecraft');
    await app.wait();
    return app;
  },
  '26-konsol-komut': (tester, size) async {
    // The fake API would end the command during the test.
    final http = ServerHttp(
      servers: [serverJson('s1')],
      services: [
        for (final name in ['minecraft', 'valheim', 'terraria', 'jellyfin'])
          serviceJson('id-$name', name: name),
      ],
    );
    final command = commandJson('c1', action: 'restart', status: 'acked');
    http.on['POST /services/id-minecraft/commands'] = (_) =>
        jsonAnswer(202, command);
    http.on['GET /commands/c1'] = (_) => jsonAnswer(200, command);
    final app = await TestApp.start(
      tester,
      size: size,
      session: TestSession.verified,
      http: http,
    );
    await app.go(AppRoutes.console('s1'));
    await app.run('restart minecraft');
    await app.answer(Strings.actionRestart);
    await app.type('stop ');
    return app;
  },
  '26-konsol-onay': (tester, size) async {
    final app = await _open(tester, size);
    await app.run('status');
    await app.run('stop minecraft');
    return app;
  },
  '26-konsol-operator': (tester, size) async {
    final app = await _open(tester, size, userId: operatorId);
    app.backend!.permissions[(homeServer, operatorId)] = [];
    await app.run('stop minecraft');
    await app.answer(Strings.actionStop);
    await app.run('reboot');
    await app.type('start ');
    return app;
  },
  '26-konsol-izleyici': (tester, size) => _open(tester, size, userId: viewerId),
  '26-konsol-cevrimdisi': (tester, size) async {
    final app = await _open(tester, size, server: nasServer);
    await app.run('status');
    return app;
  },
  '26-konsol-durumlar': (tester, size) async {
    final app = await TestApp.start(
      tester,
      size: size,
      session: TestSession.verified,
      http: ServerHttp(
        servers: [serverJson('s1')],
        services: [
          for (final (name, status) in [
            ('minecraft', 'running'),
            ('valheim', 'unhealthy'),
            ('terraria', 'stopped'),
            ('cs2', 'restarting'),
            ('grafana', 'missing'),
          ])
            serviceJson('id-$name', name: name, status: status),
        ],
      ),
    );
    await app.go(AppRoutes.console('s1'));
    await app.run('status');
    return app;
  },
};

Future<TestApp> _open(
  WidgetTester tester,
  Size size, {
  String userId = ownerId,
  String server = homeServer,
}) async {
  final app = await TestApp.start(
    tester,
    size: size,
    session: TestSession.verified,
    userId: userId,
  );
  await app.go(AppRoutes.console(server));
  return app;
}
