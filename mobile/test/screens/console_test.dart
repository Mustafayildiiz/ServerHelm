import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/app.dart';
import '../support/auth_steps.dart';
import '../support/console_scenes.dart';
import '../support/fake_api.dart';
import '../support/fake_http.dart';
import '../support/server_http.dart';
import '../support/test_app.dart';

const _services = 'GET /servers/s1/services';

String _send(String service) => 'POST /services/id-$service/commands';
String _sendLog(String service) => 'POST /services/id-$service/logs';

/// A backend whose commands stay in the queue until the test moves them.
class _ConsoleHttp extends ServerHttp {
  _ConsoleHttp(
    Map<String, String> statuses, {
    List<String> capabilities = allServiceCapabilities,
    String health = 'ok',
  }) : super(
         servers: [
           serverJson(
             's1',
             health: health,
             values: const {
               'capabilities': ['server.view', 'service.view'],
             },
           ),
         ],
         services: [
           for (final MapEntry(key: name, value: status) in statuses.entries)
             serviceJson(
               'id-$name',
               name: name,
               status: status,
               capabilities: capabilities,
             ),
         ],
       ) {
    for (final name in statuses.keys) {
      on[_send(name)] = (request) {
        final body = request.data! as Map<String, Object?>;
        return jsonAnswer(202, _start(name, '${body['action']}'));
      };
      on[_sendLog(name)] = (_) => jsonAnswer(202, _start(name, 'logs_tail'));
    }
  }

  /// Every command that was sent, `action service`.
  final sent = <String>[];

  Map<String, Object?> _start(String service, String action) {
    sent.add('$action $service');
    return _set('c${sent.length}', service, action, 'queued');
  }

  Map<String, Object?> _set(
    String id,
    String service,
    String action,
    String status, {
    String? message,
    String? output,
  }) {
    final command = commandJson(
      id,
      action: action,
      status: status,
      message: message,
      output: output,
      values: {'service_id': 'id-$service', 'service_name': service},
    );
    on['GET /commands/$id'] = (_) => jsonAnswer(200, command);
    return command;
  }

  /// Gives the last command a new state.
  void move(String status, {String? message, String? output}) {
    final [action, service] = sent.last.split(' ');
    _set(
      'c${sent.length}',
      service,
      action,
      status,
      message: message,
      output: output,
    );
  }

  void setStatus(String name, String status) => services = [
    for (final service in services)
      service['name'] == name ? {...service, 'status': status} : service,
  ];
}

void main() {
  Future<TestApp> open(
    WidgetTester tester,
    ServerHttp http, {
    Size size = portrait,
  }) async {
    final app = await TestApp.start(
      tester,
      session: TestSession.verified,
      http: http,
      size: size,
    );
    await app.go(AppRoutes.console('s1'));
    return app;
  }

  Future<TestApp> openAs(WidgetTester tester, String userId) async {
    final app = await TestApp.start(
      tester,
      session: TestSession.verified,
      userId: userId,
    );
    await app.go(AppRoutes.console(homeServer));
    return app;
  }

  group('roles', () {
    for (final (role, userId, chips) in [
      ('owner', ownerId, ['logs', 'restart', 'start', 'stop']),
      ('admin', adminId, ['logs', 'restart', 'start', 'stop']),
      ('operator', operatorId, ['logs', 'start', 'stop']),
      ('viewer', viewerId, <String>[]),
    ]) {
      testWidgets('$role gets only commands that are allowed', (tester) async {
        final app = await openAs(tester, userId);
        expect(app.chips, ['status', ...chips, 'help', 'clear']);
        await app.run('help');
        expect(
          app.output.single.skip(1).map((line) => line.split(' ').first),
          app.chips,
        );
      });
    }

    testWidgets('a typed command without permission is still sent', (
      tester,
    ) async {
      final http = _ConsoleHttp({'cs2': 'running'}, capabilities: const []);
      http.on[_send('cs2')] = (_) => errorAnswer(403, 'forbidden');
      http.on[_sendLog('cs2')] = (_) => errorAnswer(403, 'forbidden');
      final app = await open(tester, http);
      final loaded = http.count(_services);

      await app.run('stop cs2');
      await app.answer(Strings.actionStop);
      await app.run('logs cs2');
      expect(app.output, [
        ['stop cs2', Strings.deniedStop('cs2')],
        ['logs cs2', Strings.deniedLog('cs2')],
      ]);
      expect(http.count(_send('cs2')), 1);
      // The buttons elsewhere have to know it too.
      expect(http.count(_services), greaterThanOrEqualTo(loaded + 2));
    });
  });

  group('tapping', () {
    testWidgets('a command, then a service, runs it', (tester) async {
      final http = _ConsoleHttp({'cs2': 'running', 'terraria': 'stopped'});
      final app = await open(tester, http);
      expect(find.text(Strings.consoleEmpty), findsOneWidget);
      await app.tapChip('start');
      expect(app.typed, 'start ');
      expect(app.chips, ['terraria']);
      await app.tapChip('terraria');
      expect(app.typed, isEmpty);
      expect(http.sent, ['start terraria']);
      expect(app.output, [
        ['start terraria', 'Kuyrukta…'],
      ]);
      expect(find.text(Strings.consoleEmpty), findsNothing);
      // No keyboard: nobody has touched the field.
      expect(tester.testTextInput.isVisible, isFalse);
    });

    testWidgets('an old command writes it again, but does not run it', (
      tester,
    ) async {
      final http = _ConsoleHttp({'cs2': 'running'});
      final app = await open(tester, http);
      await app.run('logs cs2');
      await tester.tap(find.text('logs cs2'));
      await app.settle();
      expect(app.typed, 'logs cs2');
      expect(http.sent, hasLength(1));
    });

    testWidgets('the eraser and "clear" empty the screen', (tester) async {
      final app = await open(tester, _ConsoleHttp({'cs2': 'running'}));
      await app.run('help');
      await tester.tap(find.bySemanticsLabel(Strings.clearScreen));
      await app.settle();
      expect(app.output, isEmpty);
      await app.run('help');
      await app.run('CLEAR');
      expect(app.output, isEmpty);
      expect(find.text(Strings.consoleEmpty), findsOneWidget);
    });
  });

  group('the question', () {
    testWidgets('comes before anything is sent', (tester) async {
      final http = _ConsoleHttp({'cs2': 'running'});
      final app = await open(tester, http);
      await app.type('stop cs2');
      await tester.showKeyboard(app.consoleInput);
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await app.settle();
      expect(find.text(Strings.stopTitle('cs2')), findsOneWidget);
      expect(app.consoleInput, findsNothing);
      expect(tester.testTextInput.isVisible, isFalse);
      expect(http.sent, isEmpty);
      expect(app.output, isEmpty);

      await app.answer(Strings.cancel);
      expect(http.sent, isEmpty);
      expect(app.output, isEmpty);
      // Still there to be changed.
      expect(app.typed, 'stop cs2');

      await tester.tap(find.bySemanticsLabel(Strings.run));
      await app.settle();
      await app.answer(Strings.actionStop);
      expect(http.sent, ['stop cs2']);
      expect(app.typed, isEmpty);
      expect(app.output.single.first, 'stop cs2');
    });

    testWidgets('does not stop a command of another service', (tester) async {
      final http = _ConsoleHttp({'cs2': 'stopped', 'terraria': 'running'});
      final app = await open(tester, http);
      await app.run('start cs2');
      await app.run('stop terraria');
      http
        ..move('succeeded')
        ..setStatus('cs2', 'running');
      await app.wait(seconds: 6);
      await app.answer(Strings.cancel);
      expect(app.output.single, ['start cs2', Strings.serviceStarted('cs2')]);
      await app.type('stop ');
      expect(app.chips, ['cs2', 'terraria']);
    });

    testWidgets('closes before the screen does', (tester) async {
      final app = await open(tester, _ConsoleHttp({'cs2': 'running'}));
      for (final goBack in [
        () => app.back(),
        () async {
          await tester.tap(find.bySemanticsLabel(Strings.back));
          await app.settle();
        },
      ]) {
        await app.run('restart cs2');
        expect(find.text(Strings.restartTitle('cs2')), findsOneWidget);
        await goBack();
        expect(find.text(Strings.restartTitle('cs2')), findsNothing);
        expect(app.path, AppRoutes.console('s1'));
      }
      await app.back();
      expect(app.path, AppRoutes.server('s1'));
    });
  });

  group('a command', () {
    testWidgets('shows how far it is and how it ended', (tester) async {
      final http = _ConsoleHttp({'cs2': 'stopped'});
      final app = await open(tester, http);
      await app.run('start cs2');
      expect(app.output.single.skip(1), ['Kuyrukta…']);
      http.move('acked');
      await app.wait(seconds: 2);
      expect(app.output.single.skip(1), ['Yürütülüyor…']);
      // Another one for the same service waits.
      await app.run('stop cs2');
      expect(app.output.last.skip(1), [Strings.errorCommandInProgress]);

      final loaded = http.count(_services);
      http.move('succeeded');
      await app.wait(seconds: 2);
      expect(app.output.first.skip(1), [Strings.serviceStarted('cs2')]);
      expect(http.count(_services), greaterThan(loaded));

      // The status is still the old one, and that is no reason to refuse.
      await app.run('stop cs2');
      expect(find.text(Strings.stopTitle('cs2')), findsOneWidget);
      await app.answer(Strings.cancel);

      http.setStatus('cs2', 'running');
      await app.wait(seconds: 2);
      await app.type('stop ');
      expect(app.chips, ['cs2']);
    });

    for (final (status, message, text) in [
      ('failed', 'Konteyner bulunamadı', 'Konteyner bulunamadı'),
      ('timeout', null, 'Zaman aşımı'),
    ]) {
      testWidgets('that ends as $status says why', (tester) async {
        final http = _ConsoleHttp({'cs2': 'stopped'});
        final app = await open(tester, http);
        await app.run('start cs2');
        http.move(status, message: message);
        await app.wait(seconds: 2);
        expect(app.output.single.last, contains(text));
      });
    }

    testWidgets('for an offline server says that it may expire', (
      tester,
    ) async {
      final http = _ConsoleHttp({'cs2': 'stopped'}, health: 'offline');
      final app = await open(tester, http);
      await app.run('start cs2');
      expect(app.output.single.skip(1), ['Kuyrukta…', Strings.commandOffline]);
      await app.run('status');
      expect(app.output.last[1], Strings.offlineText);
    });

    testWidgets('that does not get through says so', (tester) async {
      final http = _ConsoleHttp({'cs2': 'stopped'});
      http.on[_send('cs2')] = noConnection;
      final app = await open(tester, http);
      await app.run('start cs2');
      expect(app.output.single.skip(1), [Strings.errorNetwork]);
      http.on[_services] = noConnection;
      await app.run('status');
      expect(app.output.last.skip(1), [Strings.errorNetwork]);
    });

    testWidgets('goes on after the screen was cleared', (tester) async {
      final http = _ConsoleHttp({'cs2': 'stopped'});
      final app = await open(tester, http);
      await app.run('start cs2');
      await app.run('clear');
      http
        ..move('succeeded')
        ..setStatus('cs2', 'running');
      await app.wait(seconds: 4);
      expect(app.output, isEmpty);
      await app.type('restart ');
      expect(app.chips, ['cs2']);
    });
  });

  group('the log', () {
    testWidgets('is shown line by line', (tester) async {
      final http = _ConsoleHttp({'cs2': 'running'});
      final app = await open(tester, http);
      await app.run('logs cs2');
      expect(app.output.single.skip(1), [Strings.fetchingLog]);
      // The answer to the first one is also the answer to this.
      await app.run('logs cs2');
      expect(http.sent, hasLength(1));
      http.move('succeeded', output: 'a\nWARN b\n\nc\n');
      await app.wait(seconds: 2);
      for (final entry in app.output) {
        expect(entry.skip(1), ['a', 'WARN b', '', 'c']);
      }
    });

    testWidgets('may be empty, or not for the user', (tester) async {
      final http = _ConsoleHttp({'cs2': 'running'});
      final app = await open(tester, http);
      await app.run('logs cs2');
      http.move('succeeded', output: '\n');
      await app.wait(seconds: 2);
      expect(app.output.last.skip(1), [Strings.logEmpty]);
      await app.run('logs cs2');
      http.move('succeeded');
      await app.wait(seconds: 2);
      expect(app.output.last.skip(1), [Strings.deniedLog('cs2')]);
    });

    testWidgets('that has just come is no answer to a new line', (
      tester,
    ) async {
      final http = _ConsoleHttp({'cs2': 'running'});
      final app = await open(tester, http);
      await app.run('logs cs2');
      // Without an output the services are loaded again, which takes long here.
      final answer = Completer<void>();
      http.on[_services] = (request) async {
        await answer.future;
        return http.servicesAnswer(request);
      };
      http.move('succeeded');
      await tester.pump(const Duration(seconds: 2));
      await app.settle();
      expect(app.output.single, ['logs cs2', Strings.deniedLog('cs2')]);
      await app.run('logs cs2');
      expect(http.sent, hasLength(2));
      answer.complete();
      await app.settle();
      http.move('succeeded', output: 'a');
      await app.wait(seconds: 4);
      expect(app.output.last, ['logs cs2', 'a']);
    });

    testWidgets('asked for too often says how long to wait', (tester) async {
      final http = _ConsoleHttp({'cs2': 'running'});
      http.on[_sendLog('cs2')] = (_) => errorAnswer(
        429,
        'rate_limited',
        message: 'Çok sık denedin.',
        headers: {'retry-after': '30'},
      );
      final app = await open(tester, http);
      for (var i = 0; i < 2; i++) {
        await app.run('logs cs2');
        expect(app.output.last.last, contains('Çok sık denedin.'));
      }
      expect(http.count(_sendLog('cs2')), 1);
    });
  });

  group('without a request', () {
    testWidgets('unclear lines are answered', (tester) async {
      final http = _ConsoleHttp({
        'cs2': 'running',
        'Kopya': 'running',
        'kopya': 'running',
      });
      final app = await open(tester, http);
      for (final (line, answer) in [
        ('reboot', Strings.unknownCommand('reboot')),
        ('stop', Strings.whichService('stop', 'cs2')),
        ('stop valheim', Strings.unknownService('valheim')),
        ('stop kopya', Strings.ambiguousService('kopya')),
      ]) {
        await app.run(line);
        expect(app.output.last, [line, answer]);
      }
      await app.type('  ');
      await tester.tap(find.bySemanticsLabel(Strings.run));
      await app.settle();
      expect(app.output, hasLength(4));
      expect(http.sent, isEmpty);
    });

    testWidgets('a status is checked again before it refuses', (tester) async {
      final http = _ConsoleHttp({'cs2': 'running'});
      final app = await open(tester, http);
      await app.run('start cs2');
      expect(app.output.single.skip(1), [Strings.alreadyRunning('cs2')]);
      expect(http.sent, isEmpty);
      // Somebody else has stopped it.
      http.setStatus('cs2', 'stopped');
      await app.run('start cs2');
      expect(http.sent, ['start cs2']);
    });

    testWidgets('while the services load again, the next line waits', (
      tester,
    ) async {
      final http = _ConsoleHttp({'cs2': 'running'});
      final app = await open(tester, http);
      final answer = Completer<void>();
      http.on[_services] = (request) async {
        await answer.future;
        return http.servicesAnswer(request);
      };
      await app.type('start cs2');
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.bySemanticsLabel(Strings.run));
        await tester.pump();
      }
      answer.complete();
      await app.settle();
      expect(app.output, hasLength(1));
      expect(app.typed, isEmpty);
    });
  });

  testWidgets('a server that is gone', (tester) async {
    final http = _ConsoleHttp({'cs2': 'running'});
    http.on['GET /servers/s1'] = (_) => errorAnswer(404, 'not_found');
    final app = await open(tester, http);
    expect(app.path, AppRoutes.servers);
  });

  testWidgets('a server that does not load has no command line', (
    tester,
  ) async {
    final http = _ConsoleHttp({'cs2': 'running'});
    http.on['GET /servers/s1'] = noConnection;
    final app = await open(tester, http);
    expect(find.text(Strings.serverFailed), findsOneWidget);
    expect(find.byType(ConsolePanel), findsNothing);
    http.on.remove('GET /servers/s1');
    await app.tap(Strings.retry);
    expect(app.chips, contains('status'));
  });

  testWidgets('typed text and output survive turning the phone', (
    tester,
  ) async {
    final app = await open(tester, _ConsoleHttp({'cs2': 'running'}));
    await app.run('help');
    await app.type('logs c');
    for (final size in [landscape, portrait]) {
      setScreen(tester, size);
      await tester.pumpAndSettle();
      expect(app.typed, 'logs c');
      expect(app.output.single.first, 'help');
      expect(app.chips, ['cs2']);
    }
  });

  testWidgets('leaving while something loads does no harm', (tester) async {
    final http = _ConsoleHttp({'cs2': 'stopped'});
    final app = await open(tester, http);
    final answer = Completer<void>();
    for (final call in [_services, _send('cs2')]) {
      final usual = http.on[call] ?? http.servicesAnswer;
      http.on[call] = (request) async {
        await answer.future;
        return usual(request);
      };
    }
    await app.run('start cs2');
    await app.run('status');
    await app.run('stop cs2');
    await app.back();
    expect(app.path, AppRoutes.server('s1'));
    answer.complete();
    await app.wait(seconds: 6);
    expect(tester.takeException(), isNull);
  });

  testWidgets('leaving forgets the output', (tester) async {
    final app = await open(tester, _ConsoleHttp({'cs2': 'running'}));
    await app.run('help');
    await app.back();
    await app.tap(Strings.titleConsole);
    expect(app.output, isEmpty);
  });

  group('the menu', () {
    final bar = find.byType(GlassTabBar);

    testWidgets('is away only while the console is visible', (tester) async {
      final app = await open(tester, _ConsoleHttp({'cs2': 'running'}));
      expect(bar, findsNothing);
      await app.back();
      expect(bar.hitTestable(), findsOneWidget);
      await app.tap(Strings.titleConsole);
      expect(bar, findsNothing);
      // Another page above it.
      await app.push(AppRoutes.services('s1'));
      expect(bar.hitTestable(), findsOneWidget);
      await app.back();
      expect(bar, findsNothing);
      await app.go(AppRoutes.settings);
      expect(bar.hitTestable(), findsOneWidget);
    });

    testWidgets('stays at the side, and comes back with another tab', (
      tester,
    ) async {
      final app = await open(
        tester,
        _ConsoleHttp({'cs2': 'running'}),
        size: landscape,
      );
      expect(find.byType(GlassNavRail).hitTestable(), findsOneWidget);
      await app.openTab(AppDestination.settings);
      setScreen(tester, portrait);
      await tester.pumpAndSettle();
      expect(bar.hitTestable(), findsOneWidget);
      await app.openTab(AppDestination.servers);
      expect(bar, findsNothing);
      expect(app.path, AppRoutes.console('s1'));
    });
  });

  testWidgets('a screen reader says how the last command ended', (
    tester,
  ) async {
    final app = await open(tester, _ConsoleHttp({'cs2': 'running'}));
    await app.run('status');
    await app.run('reboot');
    expect(
      [
        for (final row in tester.widgetList<ConsoleRow>(
          find.byType(ConsoleRow),
        ))
          if (row.isLive) row.line.text,
      ],
      [Strings.unknownCommand('reboot')],
    );
  });

  testWidgets('the command line and its button are 48 high', (tester) async {
    final app = await open(tester, _ConsoleHttp({'cs2': 'running'}));
    expect(tester.getSize(app.consoleInput).height, 48);
    expect(tester.getSize(find.bySemanticsLabel(Strings.run)).height, 48);
  });

  group('the keyboard', () {
    void openKeyboard(WidgetTester tester, double height) =>
        tester.view.viewInsets = FakeViewPadding(bottom: height);

    testWidgets('has the panel above it and keeps the end in view', (
      tester,
    ) async {
      final app = await open(tester, _ConsoleHttp({'cs2': 'running'}));
      for (var i = 0; i < 4; i++) {
        await app.run('help');
      }
      openKeyboard(tester, 300);
      await tester.pumpAndSettle();
      final panel = tester.getRect(find.byType(ConsolePanel));
      expect(panel.bottom, 500);
      final rows = find.byType(ConsoleRow, skipOffstage: false);
      final end = [
        for (var i = 0; i < rows.evaluate().length; i++)
          tester.getRect(rows.at(i)).bottom,
      ].reduce(math.max);
      expect(end, inInclusiveRange(panel.top - 24, panel.top));
      // It stays open for the next command.
      expect(tester.testTextInput.isVisible, isTrue);
    });

    testWidgets('keeps focus, output and place when the top bar goes', (
      tester,
    ) async {
      final app = await open(
        tester,
        _ConsoleHttp({'cs2': 'running'}),
        size: landscape,
      );
      tester.view.viewPadding = const FakeViewPadding(top: 24);
      addTearDown(tester.view.resetViewPadding);
      await app.run('help');
      await app.run('help');
      await tester.showKeyboard(app.consoleInput);
      final state = tester.state(find.byType(ConsoleOutput));
      final field = tester.widget<TextField>(app.consoleInput).focusNode!;

      for (final isScrolledUp in [false, true]) {
        if (isScrolledUp) {
          await tester.drag(find.byType(ConsoleOutput), const Offset(0, 120));
          await tester.pumpAndSettle();
        }
        openKeyboard(tester, 220);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.bySemanticsLabel(Strings.clearScreen), findsNothing);
        expect(field.hasFocus, isTrue);
        expect(tester.testTextInput.isVisible, isTrue);
        expect(tester.state(find.byType(ConsoleOutput)), same(state));
        final output = tester.getRect(find.byType(ConsoleOutput));
        expect(output.top, 24);
        expect(output.bottom, landscape.height - 220);
        // A long output builds its rows from the end, so the order says nothing.
        final rows = find.byType(ConsoleRow, skipOffstage: false);
        final end = [
          for (var i = 0; i < rows.evaluate().length; i++)
            tester.getRect(rows.at(i)).bottom,
        ].reduce(math.max);
        expect(
          end,
          isScrolledUp
              ? greaterThan(output.bottom)
              : inInclusiveRange(output.bottom - 24, output.bottom),
        );
        openKeyboard(tester, 0);
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel(Strings.clearScreen), findsOneWidget);
      }
    });

    testWidgets('leaves one line of suggestions in landscape', (tester) async {
      final app = await open(
        tester,
        _ConsoleHttp({'cs2': 'running'}),
        size: landscape,
      );
      for (final (height, hasTopBar) in [(120.0, true), (220.0, false)]) {
        openKeyboard(tester, height);
        await tester.pumpAndSettle();
        expect(
          find.bySemanticsLabel(Strings.clearScreen),
          hasTopBar ? findsOneWidget : findsNothing,
        );
        final free =
            Offset.zero & Size(landscape.width, landscape.height - height);
        for (final part in [app.consoleInput, app.chip('status')]) {
          final box = tester.getRect(part);
          expect(free.contains(box.topLeft), isTrue, reason: '$height: $box');
          expect(
            free.contains(box.bottomLeft),
            isTrue,
            reason: '$height: $box',
          );
          expect(part.hitTestable(), findsOneWidget);
        }
        expect(find.byType(GlassNavRail).hitTestable(), findsOneWidget);
      }
    });
  });
}
