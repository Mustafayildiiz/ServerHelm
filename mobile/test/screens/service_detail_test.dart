import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/repositories/fake/fake_backend.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/app.dart';
import '../support/auth_steps.dart';
import '../support/fake_api.dart';
import '../support/fake_http.dart';
import '../support/server_http.dart';
import '../support/test_app.dart';

const _service = 'GET /services/v1';
const _send = 'POST /services/v1/commands';
const _sendLog = 'POST /services/v1/logs';
const _command = 'GET /commands/c1';

const _tick = Duration(seconds: 2);

/// A backend with the service `v1`. Its first command is `c1`. The test moves the last
/// one on.
class _CommandHttp extends ServerHttp {
  _CommandHttp({
    String status = 'running',
    List<String> capabilities = allServiceCapabilities,
    String health = 'ok',
    List<String> serverCapabilities = const [
      'server.view',
      'service.view',
      'command.history',
    ],
  }) : super(
         servers: [
           serverJson(
             's1',
             health: health,
             values: {'capabilities': serverCapabilities},
           ),
         ],
         services: [
           serviceJson('v1', status: status, capabilities: capabilities),
         ],
       ) {
    on[_send] = (request) {
      final body = request.data! as Map<String, Object?>;
      return jsonAnswer(202, _start('${body['action']}'));
    };
    on[_sendLog] = (_) => jsonAnswer(202, _start('logs_tail'));
  }

  int _started = 0;

  Map<String, Object?> _start(String action) {
    _started++;
    move('queued', action: action);
    return commands.single;
  }

  /// Gives the command a new state.
  void move(
    String status, {
    String? action,
    String? message,
    String? output,
    String by = 'user-1',
  }) {
    action ??= '${commands.single['action']}';
    commands = [
      commandJson(
        'c${_started == 0 ? 1 : _started}',
        action: action,
        status: status,
        message: message,
        output: output,
        by: by,
      ),
    ];
    final isOpen = const ['queued', 'sent', 'acked'].contains(status);
    change(
      active: isOpen && action != 'logs_tail'
          ? activeJson(commands.single)
          : null,
    );
  }

  /// Changes the service.
  void change({
    String? status,
    List<String>? capabilities,
    Map<String, Object?>? active,
  }) => services = [
    {
      ...services.single,
      'status': ?status,
      'capabilities': ?capabilities,
      'active_command': active,
    },
  ];
}

void main() {
  Future<TestApp> startWith(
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
    // The overview has loaded a part of the same.
    http.requests.clear();
    await app.go(AppRoutes.service('v1'));
    return app;
  }

  Finder button(String label) => find.descendant(
    of: find.byType(ServiceRow),
    matching: find.byWidgetPredicate(
      (widget) => widget is AppIconButton && widget.label == label,
    ),
  );

  Set<String> buttons(WidgetTester tester) => {
    for (final button in tester.widgetList<AppIconButton>(
      find.descendant(
        of: find.byType(ServiceRow),
        matching: find.byType(AppIconButton),
      ),
    ))
      button.label,
  };

  bool isOpen(WidgetTester tester, String label) =>
      tester.widget<AppIconButton>(button(label)).onPressed != null;

  Future<void> press(TestApp app, String label) async {
    await app.tester.tap(button(label));
    await app.settle();
  }

  /// Presses "Durdur" and confirms.
  Future<void> stop(TestApp app) async {
    await press(app, Strings.actionStop);
    await app.tap(Strings.actionStop);
  }

  Future<void> tick(TestApp app) async {
    await app.tester.pump(_tick);
    await app.settle();
  }

  String? badge(WidgetTester tester) =>
      tester.widget<ServiceRow>(find.byType(ServiceRow)).badge.label;

  group('buttons', () {
    const start = Strings.actionStart;
    const stopLabel = Strings.actionStop;
    const restart = Strings.actionRestart;
    const log = Strings.actionLog;
    const all = {start, stopLabel, restart, log};

    // Table of docs/17, 9.
    for (final (status, label, expected) in [
      ('running', 'Çalışıyor', {restart, stopLabel, log}),
      ('unhealthy', 'Sağlıksız', {restart, stopLabel, log}),
      ('stopped', 'Durdu', {start, log}),
      ('restarting', 'Yeniden başlıyor', {stopLabel, log}),
      ('missing', 'Kaldırılmış', <String>{}),
      ('paused', '-', <String>{}),
    ]) {
      testWidgets('of a service that is $status', (tester) async {
        final http = _CommandHttp(status: status);
        final app = await startWith(tester, http);
        expect(badge(tester), label);
        expect(buttons(tester), expected);
        expect(
          find.text(Strings.fetchLog),
          expected.contains(log) ? findsOneWidget : findsNothing,
        );

        // Each permission opens its own button only.
        for (final (capability, action) in [
          ('service.start', start),
          ('service.stop', stopLabel),
          ('service.restart', restart),
          ('logs.read', log),
        ]) {
          http.change(capabilities: [capability]);
          await tester.fling(
            find.byType(ServiceRow),
            const Offset(0, 300),
            1000,
          );
          await app.settle();
          expect(buttons(tester), expected.intersection({action}));
        }
        expect(all.containsAll(expected), isTrue);
      });
    }

    testWidgets('a removed service says so', (tester) async {
      await startWith(tester, _CommandHttp(status: 'missing'));
      expect(find.text('Servis kaldırılmış'), findsOneWidget);
      expect(find.text(Strings.statusOnly), findsNothing);
    });
  });

  group('roles', () {
    Future<TestApp> startAs(WidgetTester tester, String userId) async {
      final app = await TestApp.start(
        tester,
        session: TestSession.verified,
        userId: userId,
      );
      await app.go(AppRoutes.service(minecraft));
      return app;
    }

    for (final (role, userId) in [('owner', ownerId), ('admin', adminId)]) {
      testWidgets('the $role sees everything', (tester) async {
        await startAs(tester, userId);
        expect(buttons(tester), {
          Strings.actionLog,
          Strings.actionRestart,
          Strings.actionStop,
        });
        expect(find.text(Strings.fetchLog), findsOneWidget);
        expect(find.bySemanticsLabel(Strings.commandHistory), findsOneWidget);
        expect(find.byType(AuditRow), findsWidgets);
        expect(find.text(Strings.historyHidden), findsNothing);
        expect(find.text(Strings.statusOnly), findsNothing);
      });
    }

    testWidgets('an operator sees what was granted, without the history', (
      tester,
    ) async {
      await startAs(tester, operatorId);
      expect(buttons(tester), {Strings.actionLog, Strings.actionStop});
      expect(
        find.text('Komut geçmişi yalnızca yönetici ve sahibe görünür.'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel(Strings.commandHistory), findsNothing);
      expect(find.text(Strings.statusOnly), findsNothing);
    });

    testWidgets('a viewer sees the state only', (tester) async {
      await startAs(tester, viewerId);
      expect(badge(tester), 'Çalışıyor');
      expect(buttons(tester), isEmpty);
      expect(find.text('Yalnızca durum görünür'), findsOneWidget);
      expect(find.text(Strings.fetchLog), findsNothing);
      expect(find.text(Strings.historyHidden), findsNothing);
      expect(find.byType(AuditRow), findsNothing);
    });
  });

  group('confirmation', () {
    testWidgets('stopping asks first', (tester) async {
      final http = _CommandHttp();
      final app = await startWith(tester, http);
      await press(app, Strings.actionStop);
      expect(find.text('minecraft durdurulsun mu?'), findsOneWidget);
      expect(
        find.text('Bu servisi kullananların bağlantısı kesilir.'),
        findsOneWidget,
      );
      await app.tap(Strings.cancel);
      expect(http.count(_send), 0);

      await stop(app);
      expect(http.bodies(_send).single['action'], 'stop');
    });

    testWidgets('restarting asks first', (tester) async {
      final http = _CommandHttp();
      final app = await startWith(tester, http);
      await press(app, Strings.actionRestart);
      expect(find.text('minecraft yeniden başlatılsın mı?'), findsOneWidget);
      expect(find.text('Servis kısa süre kullanılamaz.'), findsOneWidget);
      expect(http.count(_send), 0);
      await app.tap(Strings.actionRestart);
      expect(http.bodies(_send).single['action'], 'restart');
    });

    testWidgets('starting does not', (tester) async {
      final http = _CommandHttp(status: 'stopped');
      final app = await startWith(tester, http);
      await press(app, Strings.actionStart);
      expect(http.bodies(_send).single['action'], 'start');
    });
  });

  group('command', () {
    testWidgets('is followed every 2 seconds until it has ended', (
      tester,
    ) async {
      final http = _CommandHttp();
      final app = await startWith(tester, http);
      expect(http.count(_service), 1);
      await stop(app);
      expect(find.text('Komut kuyruğa alındı'), findsOneWidget);
      expect(find.text('Kuyrukta…'), findsOneWidget);
      for (final label in buttons(tester)) {
        expect(isOpen(tester, label), isFalse, reason: label);
      }
      expect(badge(tester), 'Çalışıyor');
      expect(http.count(_command), 0);

      http.move('sent');
      await tester.pump(const Duration(seconds: 1));
      expect(http.count(_command), 0);
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(http.count(_command), 1);
      expect(find.text('Ajana iletildi…'), findsOneWidget);

      http.move('acked');
      await tick(app);
      expect(http.count(_command), 2);
      expect(find.text('Yürütülüyor…'), findsOneWidget);
      expect(http.count(_service), 1);

      http
        ..move('succeeded')
        ..change(status: 'stopped');
      await tick(app);
      expect(http.count(_command), 3);
      expect(find.text('minecraft durduruldu'), findsOneWidget);
      expect(http.count(_service), 2);
      expect(badge(tester), 'Durdu');
      expect(find.textContaining('…'), findsNothing);
      expect(isOpen(tester, Strings.actionStart), isTrue);

      await tester.pump(const Duration(minutes: 1));
      expect(http.count(_command), 3);
    });

    testWidgets('the state that the agent sends a moment later is shown', (
      tester,
    ) async {
      final http = _CommandHttp();
      final app = await startWith(tester, http);
      await stop(app);
      http.move('succeeded');
      await tick(app);
      // The container list of the agent has not arrived yet.
      expect(badge(tester), 'Çalışıyor');
      http.change(status: 'stopped');
      await tick(app);
      expect(badge(tester), 'Durdu');

      // Once, not from now on.
      final loads = http.count(_service);
      await tester.pump(const Duration(minutes: 1));
      expect(http.count(_service), loads);
    });

    for (final (action, status, text) in [
      (Strings.actionStart, 'stopped', 'minecraft başlatıldı'),
      (Strings.actionStop, 'running', 'minecraft durduruldu'),
      (Strings.actionRestart, 'running', 'minecraft yeniden başlatıldı'),
    ]) {
      testWidgets('"$action" that worked', (tester) async {
        final http = _CommandHttp(status: status);
        final app = await startWith(tester, http);
        await press(app, action);
        if (action != Strings.actionStart) await app.tap(action);
        http.move('succeeded');
        await tick(app);
        expect(find.text(text), findsOneWidget);
      });
    }

    for (final (status, message, text) in [
      ('failed', 'Konteyner durmadı.', 'Konteyner durmadı.'),
      ('failed', null, 'Başarısız'),
      ('failed', '', 'Başarısız'),
      ('rejected', 'Etiket kaldırılmış.', 'Etiket kaldırılmış.'),
      ('rejected', null, 'Ajan reddetti'),
      ('timeout', null, 'Zaman aşımı'),
      // Of a later version.
      ('cancelled', null, '-'),
    ]) {
      testWidgets('that is $status with "$message"', (tester) async {
        final http = _CommandHttp();
        final app = await startWith(tester, http);
        await stop(app);
        http.move(status, message: message);
        await tick(app);
        expect(find.text('Durdur tamamlanamadı: $text'), findsOneWidget);
        expect(
          tester.widget<GlassSnackbar>(find.byType(GlassSnackbar)).kind,
          SnackbarKind.error,
        );
        expect(http.count(_service), 2);
        expect(isOpen(tester, Strings.actionStop), isTrue);
        await tester.pump(const Duration(minutes: 1));
        expect(http.count(_command), 1);
      });
    }

    testWidgets('without an agent it says when the command is cancelled', (
      tester,
    ) async {
      final app = await startWith(tester, _CommandHttp(health: 'offline'));
      await stop(app);
      expect(
        find.text(
          'Ajan çevrimdışı. 5 dakika içinde bağlanmazsa komut iptal olur.',
        ),
        findsOneWidget,
      );
      expect(find.text('Kuyrukta…'), findsOneWidget);
    });

    testWidgets('every tap has its own key, a repeated request the same', (
      tester,
    ) async {
      final http = _CommandHttp(status: 'stopped');
      final app = await startWith(tester, http);
      final answer = http.on[_send]!;
      http.on[_send] = (request) {
        http.on[_send] = answer;
        return noConnection(request);
      };
      await press(app, Strings.actionStart);
      http.move('failed');
      await tick(app);
      await press(app, Strings.actionStart);

      final keys = [
        for (final body in http.bodies(_send)) body['idempotency_key'],
      ];
      expect(keys, hasLength(3));
      expect(keys[0], keys[1]);
      expect(keys[2], isNot(keys[0]));
      expect(keys[0], matches(RegExp(r'^[0-9a-f-]{36}$')));
    });

    testWidgets('a lost request is repeated once, then the state is loaded', (
      tester,
    ) async {
      final http = _CommandHttp(status: 'stopped')..on[_send] = noConnection;
      final app = await startWith(tester, http);
      await press(app, Strings.actionStart);
      expect(http.count(_send), 2);
      expect(find.text(Strings.errorNetwork), findsOneWidget);
      expect(http.count(_service), 2);
      expect(isOpen(tester, Strings.actionStart), isTrue);
    });

    testWidgets('a fast second tap sends nothing', (tester) async {
      final answer = Completer<void>();
      final http = _CommandHttp(status: 'stopped');
      final accept = http.on[_send]!;
      http.on[_send] = (request) async {
        await answer.future;
        return accept(request);
      };
      await startWith(tester, http);
      await tester.tap(button(Strings.actionStart));
      await tester.pump();
      expect(isOpen(tester, Strings.actionStart), isFalse);
      await tester.tap(button(Strings.actionStart), warnIfMissed: false);
      answer.complete();
      await tester.pumpAndSettle();
      expect(http.count(_send), 1);
    });

    testWidgets('errors while following are not shown and it goes on', (
      tester,
    ) async {
      final http = _CommandHttp();
      final app = await startWith(tester, http);
      await stop(app);
      await tester.pump(AppMotion.snackbar);
      await app.settle();
      for (final answer in <Answer>[
        noConnection,
        (_) => htmlAnswer(502),
        (_) => errorAnswer(429, 'rate_limited', headers: {'retry-after': '7'}),
      ]) {
        http.on[_command] = answer;
        await tick(app);
        expect(find.byType(GlassSnackbar), findsNothing);
        expect(find.text('Kuyrukta…'), findsOneWidget);
      }

      // The wait of the 429 is respected.
      http
        ..on.remove(_command)
        ..move('succeeded')
        ..requests.clear();
      await tester.pump(const Duration(seconds: 6));
      expect(http.count(_command), 0);
      await tick(app);
      expect(http.count(_command), 1);
      expect(find.text('minecraft durduruldu'), findsOneWidget);
    });

    testWidgets('a slow answer is waited for', (tester) async {
      final answer = Completer<void>();
      final http = _CommandHttp();
      final app = await startWith(tester, http);
      await stop(app);
      http.on[_command] = (_) async {
        await answer.future;
        return jsonAnswer(200, http.commands.single);
      };
      await tester.pump(_tick);
      await tester.pump(_tick);
      await tester.pump(_tick);
      expect(http.count(_command), 1);
      answer.complete();
      await app.settle();
    });
  });

  group('polling', () {
    testWidgets('stops when the screen is left and goes on after', (
      tester,
    ) async {
      final http = _CommandHttp();
      final app = await startWith(tester, http);
      await app.go(AppRoutes.services('s1'));
      await app.push(AppRoutes.service('v1'));
      await stop(app);
      await tick(app);
      expect(http.count(_command), 1);

      // Another page covers it.
      await app.push(AppRoutes.metrics('s1'));
      http.requests.clear();
      await tester.pump(const Duration(seconds: 20));
      expect(http.count(_command), 0);
      await app.back();
      expect(http.count(_command), 1);

      // Another destination is selected. The overview would ask itself.
      await app.go(AppRoutes.settings);
      http.requests.clear();
      await tester.pump(const Duration(seconds: 20));
      expect(http.count(_command), 0);

      // It is closed. The answer to the service names the command later.
      await app.go(AppRoutes.server('s1'));
      http.requests.clear();
      await tester.pump(const Duration(seconds: 20));
      expect(http.count(_command), 0);
      await app.push(AppRoutes.service('v1'));
      expect(find.text('Kuyrukta…'), findsOneWidget);
      expect(isOpen(tester, Strings.actionStop), isFalse);
      http.move('succeeded');
      await tick(app);
      expect(http.count(_command), 1);
      expect(find.text('minecraft durduruldu'), findsOneWidget);
    });

    testWidgets('stops in the background', (tester) async {
      final http = _CommandHttp();
      final app = await startWith(tester, http);
      await stop(app);
      final binding = tester.binding;
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump(const Duration(seconds: 20));
      expect(http.count(_command), 0);
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        binding.handleAppLifecycleStateChanged(state);
      }
      await app.settle();
      expect(http.count(_command), 1);
      await tick(app);
      expect(http.count(_command), 2);
    });

    testWidgets('a command of someone else that may not be read', (
      tester,
    ) async {
      final http = _CommandHttp(
        capabilities: ['service.stop'],
        serverCapabilities: ['server.view', 'service.view'],
      )..move('acked', action: 'restart', by: 'user-2');
      http.on[_command] = (_) => errorAnswer(404, 'not_found');
      final app = await startWith(tester, http);
      expect(find.text('Yürütülüyor…'), findsOneWidget);
      expect(isOpen(tester, Strings.actionStop), isFalse);

      // The user stays here. The service itself tells when it is over.
      await tick(app);
      await tick(app);
      expect(app.path, AppRoutes.service('v1'));
      expect(http.count(_command), 1);
      http.move('succeeded');
      await tick(app);
      expect(isOpen(tester, Strings.actionStop), isTrue);
      final loads = http.count(_service);
      await tester.pump(const Duration(minutes: 1));
      expect(http.count(_service), loads);
    });
  });

  group('refused', () {
    for (final (action, status, what) in [
      (Strings.actionStop, 'running', 'servisini durdurma'),
      (Strings.actionRestart, 'running', 'servisini yeniden başlatma'),
      (Strings.actionStart, 'stopped', 'servisini başlatma'),
    ]) {
      testWidgets('403 on "$action": message, new state, no button', (
        tester,
      ) async {
        final http = _CommandHttp(status: status);
        final accept = http.on[_send]!;
        http.on[_send] = (_) {
          http.change(capabilities: ['logs.read']);
          return errorAnswer(403, 'forbidden');
        };
        final app = await startWith(tester, http);
        await press(app, action);
        if (action != Strings.actionStart) await app.tap(action);

        expect(find.text('Bu eylem için yetkin yok (403)'), findsOneWidget);
        expect(find.text('İşlem reddedildi (403)'), findsOneWidget);
        expect(
          find.text('minecraft $what iznin yok. Sunucu sahibinden izin iste.'),
          findsOneWidget,
        );
        expect(http.count(_service), 2);
        expect(http.count('GET /servers/s1'), 2);
        expect(buttons(tester), {Strings.actionLog});

        // The box stays until something works again.
        await tester.pump(const Duration(minutes: 1));
        await app.settle();
        expect(find.text('Bu eylem için yetkin yok (403)'), findsNothing);
        expect(find.text('İşlem reddedildi (403)'), findsOneWidget);
        http.on[_send] = accept;
        await app.tap(Strings.fetchLog);
        expect(find.text('İşlem reddedildi (403)'), findsNothing);
      });
    }

    testWidgets('403 on the log', (tester) async {
      final http = _CommandHttp();
      http.on[_sendLog] = (_) {
        http.change(capabilities: []);
        return errorAnswer(403, 'forbidden');
      };
      final app = await startWith(tester, http);
      await app.tap(Strings.fetchLog);
      expect(find.text(Strings.denied), findsOneWidget);
      expect(
        find.text(
          'minecraft servisinin logunu okuma iznin yok. '
          'Sunucu sahibinden izin iste.',
        ),
        findsOneWidget,
      );
      expect(find.text(Strings.fetchLog), findsNothing);
      expect(find.text(Strings.statusOnly), findsOneWidget);
    });

    testWidgets('demo: the owner takes a permission away', (tester) async {
      final app = await TestApp.start(
        tester,
        session: TestSession.verified,
        userId: operatorId,
      );
      await app.go(AppRoutes.service(minecraft));
      app.backend!.grants[(homeServer, operatorId)] = [];
      // Nothing changes by itself.
      await tester.pump(const Duration(minutes: 5));
      await app.sleep(const Duration(minutes: 5));
      await app.settle();
      expect(isOpen(tester, Strings.actionStop), isTrue);

      await stop(app);
      expect(find.text(Strings.denied), findsOneWidget);
      expect(find.text(Strings.deniedTitle), findsOneWidget);
      expect(buttons(tester), isEmpty);
      expect(find.text(Strings.statusOnly), findsOneWidget);
    });

    for (final code in ['command_in_progress', 'service_missing']) {
      testWidgets('$code shows what has changed', (tester) async {
        final http = _CommandHttp();
        http.on[_send] = (_) {
          if (code == 'service_missing') {
            http.change(status: 'missing');
          } else {
            http.move('acked', action: 'restart', by: 'user-2');
          }
          return errorAnswer(409, code, message: 'Olmaz.');
        };
        final app = await startWith(tester, http);
        await stop(app);
        expect(find.text('Olmaz.'), findsOneWidget);
        expect(
          find.text(
            code == 'service_missing' ? Strings.serviceGone : 'Yürütülüyor…',
          ),
          findsOneWidget,
        );
      });
    }
  });

  testWidgets('does not load by itself', (tester) async {
    final http = _CommandHttp();
    final app = await startWith(tester, http);
    await app.push(AppRoutes.metrics('s1'));
    http.requests.clear();
    await app.back();
    await tester.pump(const Duration(minutes: 5));
    await app.sleep(const Duration(minutes: 5));
    await app.settle();
    expect(http.calls, isEmpty);

    await tester.fling(find.byType(ServiceRow), const Offset(0, 300), 1000);
    await app.settle();
    expect(http.calls.toSet(), {
      _service,
      'GET /servers/s1',
      'GET /servers/s1/commands',
    });
  });

  group('log', () {
    testWidgets('is fetched on request and can be fetched again', (
      tester,
    ) async {
      final printed = <String>[];
      final print = debugPrint;
      debugPrint = (message, {wrapWidth}) => printed.add('$message');
      addTearDown(() => debugPrint = print);

      final http = _CommandHttp();
      final app = await startWith(tester, http);
      expect(find.byType(LogBox), findsNothing);
      expect(find.textContaining('SATIR'), findsNothing);
      await app.tap('Logu getir');
      expect(http.bodies(_sendLog).single['lines'], 200);
      expect(find.text('Log isteniyor…'), findsOneWidget);
      // Other commands may run next to it.
      expect(isOpen(tester, Strings.actionStop), isTrue);
      expect(isOpen(tester, Strings.actionLog), isFalse);

      http.move('succeeded', output: 'eins\n\n  zwei WARN\n');
      await tick(app);
      expect(find.text('Log (son 3 satır)'), findsOneWidget);
      expect(tester.widget<LogBox>(find.byType(LogBox)).lines, [
        'eins',
        '',
        '  zwei WARN',
      ]);
      expect(
        tester.widget<Text>(find.text('eins')).style!.fontFamily,
        AppText.code.fontFamily,
      );
      expect(AppText.code.fontFamily, contains('JetBrains'));
      // The state of the service did not change.
      expect(http.count(_service), 1);

      await app.tap('Logu yenile');
      http.move('succeeded', output: '');
      await tick(app);
      expect(find.text('Log boş.'), findsOneWidget);
      expect(find.byType(LogBox), findsNothing);
      final keys = {
        for (final body in http.bodies(_sendLog)) body['idempotency_key'],
      };
      expect(keys, hasLength(2));

      debugPrint = print;
      expect(printed, isEmpty);
    });

    testWidgets('the button of the card does the same', (tester) async {
      final http = _CommandHttp();
      final app = await startWith(tester, http);
      await press(app, Strings.actionLog);
      expect(http.count(_sendLog), 1);
    });

    for (final (status, text) in [
      ('failed', 'Başarısız'),
      ('rejected', 'Ajan reddetti'),
      ('timeout', 'Zaman aşımı'),
    ]) {
      testWidgets('that is $status', (tester) async {
        final http = _CommandHttp();
        final app = await startWith(tester, http);
        await app.tap(Strings.fetchLog);
        http.move(status);
        await tick(app);
        expect(find.text('Log tamamlanamadı: $text'), findsOneWidget);
        expect(find.text(Strings.fetchLog), findsOneWidget);
      });
    }

    testWidgets('of a server that is gone leads to the list', (tester) async {
      final http = _CommandHttp();
      final app = await startWith(tester, http);
      await app.tap(Strings.fetchLog);
      for (final call in [_command, _service, 'GET /servers/s1']) {
        http.on[call] = (_) => errorAnswer(404, 'not_found');
      }
      await tick(app);
      expect(app.path, AppRoutes.servers);
      expect(find.text(Strings.errorNoAccess), findsOneWidget);
    });

    testWidgets('disappears with the permission', (tester) async {
      final http = _CommandHttp();
      final app = await startWith(tester, http);
      await app.tap(Strings.fetchLog);
      // The backend leaves the output out.
      http
        ..move('succeeded')
        ..change(capabilities: []);
      await tick(app);
      expect(find.text(Strings.logEmpty), findsNothing);
      expect(find.text(Strings.statusOnly), findsOneWidget);
    });

    testWidgets('a 429 closes the button for Retry-After', (tester) async {
      final http = _CommandHttp()
        ..on[_sendLog] = (_) =>
            errorAnswer(429, 'rate_limited', headers: {'retry-after': '65'});
      final app = await startWith(tester, http);
      await app.tap(Strings.fetchLog);
      expect(find.text('Logu getir · 01:05'), findsOneWidget);
      await tester.pump(const Duration(seconds: 65));
      expect(find.text('Logu getir'), findsOneWidget);
    });
  });

  group('history', () {
    testWidgets('shows the last 20 commands of the service', (tester) async {
      final http = _CommandHttp();
      http.commands = [
        commandJson('c3', action: 'start', status: 'succeeded'),
        commandJson('c2', action: 'logs_tail', status: 'timeout'),
      ];
      final app = await startWith(tester, http);
      expect(find.text('Komut geçmişi'), findsOneWidget);
      expect(find.text('Derya Aksoy, Başlat komutunu verdi'), findsOneWidget);
      expect(find.text('Derya Aksoy, Log komutunu verdi'), findsOneWidget);
      expect(find.text('Tamamlandı'), findsOneWidget);
      expect(find.text('Zaman aşımı'), findsOneWidget);
      final query = http.requests
          .firstWhere((request) => request.call == 'GET /servers/s1/commands')
          .uri
          .queryParameters;
      expect(query, {'service_id': 'v1', 'limit': '20'});

      // A new command appears in it, and its result.
      await stop(app);
      expect(find.widgetWithText(AuditRow, 'Kuyrukta'), findsOneWidget);
      http.move('rejected');
      await tick(app);
      expect(find.widgetWithText(AuditRow, 'Ajan reddetti'), findsOneWidget);
    });

    testWidgets('may be empty or fail on its own', (tester) async {
      final http = _CommandHttp()
        ..on['GET /servers/s1/commands'] = noConnection;
      final app = await startWith(tester, http);
      expect(find.text(Strings.historyFailed), findsOneWidget);
      expect(find.byType(ServiceRow), findsOneWidget);
      http.on.remove('GET /servers/s1/commands');
      await app.tap(Strings.retry);
      expect(find.text('Henüz komut yok'), findsOneWidget);
    });

    testWidgets('is not asked for without the permission', (tester) async {
      final http = _CommandHttp(
        capabilities: ['logs.read'],
        serverCapabilities: ['server.view', 'service.view'],
      );
      await startWith(tester, http);
      expect(http.count('GET /servers/s1/commands'), 0);
      // The hint is for those who can give commands.
      expect(find.text(Strings.historyHidden), findsNothing);
      expect(find.text(Strings.statusOnly), findsNothing);
    });
  });

  testWidgets('loading, then an error with another try', (tester) async {
    final answer = Completer<void>();
    final http = _CommandHttp();
    http.on[_service] = (request) async {
      await answer.future;
      return noConnection(request);
    };
    final app = await startWith(tester, http);
    expect(find.text(Strings.loading), findsOneWidget);
    expect(find.text(Strings.titleService), findsOneWidget);
    answer.complete();
    await app.settle();
    expect(find.text('Servis yüklenemedi'), findsOneWidget);
    http.on.remove(_service);
    await app.tap(Strings.retry);
    expect(badge(tester), 'Çalışıyor');
  });

  testWidgets('landscape has the log on the right', (tester) async {
    final app = await startWith(tester, _CommandHttp(), size: landscape);
    final log = tester.getTopLeft(find.text(Strings.fetchLog));
    final history = tester.getTopLeft(
      find.bySemanticsLabel(Strings.commandHistory),
    );
    expect(log.dx, greaterThan(history.dx + 200));
    expect(log.dy, lessThan(history.dy));

    setScreen(tester, portrait);
    await app.settle();
    expect(
      tester.getTopLeft(find.text(Strings.fetchLog)).dy,
      lessThan(
        tester.getTopLeft(find.bySemanticsLabel(Strings.commandHistory)).dy,
      ),
    );
  });

  testWidgets('with the fake API a command runs to its end', (tester) async {
    final app = await TestApp.start(tester, session: TestSession.verified);
    await app.go(AppRoutes.service(minecraft));
    app.backend!.planNextCommand(const CommandResultPlan.fail('Olmadı.'));
    await stop(app);
    for (var i = 0; i < 4; i++) {
      await tick(app);
    }
    expect(find.textContaining('Olmadı.'), findsOneWidget);

    await app.tap(Strings.fetchLog);
    for (var i = 0; i < 4; i++) {
      await tick(app);
    }
    expect(find.byType(LogBox), findsOneWidget);
  });
}
