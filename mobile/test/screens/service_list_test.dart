import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/app.dart';
import '../support/auth_steps.dart';
import '../support/fake_api.dart';
import '../support/fake_http.dart';
import '../support/server_http.dart';
import '../support/test_app.dart';

const _list = 'GET /servers/s1/services';
const _send = 'POST /services/v1/commands';

/// High enough for every service: the list builds only those near the screen.
const _tall = Size(360, 1600);

void main() {
  Future<TestApp> startWith(
    WidgetTester tester,
    ServerHttp http, {
    Size size = _tall,
  }) async {
    final app = await TestApp.start(
      tester,
      session: TestSession.verified,
      http: http,
      size: size,
    );
    await app.go(AppRoutes.services('s1'));
    return app;
  }

  /// One service per state.
  ServerHttp everyState() => ServerHttp(
    servers: [serverJson('s1')],
    services: [
      serviceJson('v1', values: {'kind': 'game_server'}),
      for (final (id, name, status) in [
        ('v2', 'jellyfin', 'running'),
        ('v3', 'nextcloud', 'stopped'),
        ('v4', 'mosquitto', 'restarting'),
        ('v5', 'homeassistant', 'unhealthy'),
        ('v6', 'grafana', 'missing'),
      ])
        serviceJson(
          id,
          name: name,
          status: status,
          values: {'kind': 'container'},
        ),
    ],
  );

  /// Names in the list.
  List<String> names(WidgetTester tester) => [
    for (final row in tester.widgetList<ServiceRow>(find.byType(ServiceRow)))
      row.name,
  ];

  ServiceRow row(WidgetTester tester, String name) =>
      tester.widget<ServiceRow>(find.widgetWithText(ServiceRow, name));

  Finder button(String service, String label) => find.descendant(
    of: find.widgetWithText(ServiceRow, service),
    matching: find.byWidgetPredicate(
      (widget) => widget is AppIconButton && widget.label == label,
    ),
  );

  Future<void> press(TestApp app, String service, String label) async {
    // In the middle: the top bar covers the edge.
    await Scrollable.ensureVisible(
      app.tester.element(button(service, label)),
      alignment: 0.5,
    );
    await app.settle();
    await app.tester.tap(button(service, label));
    await app.settle();
  }

  Future<void> search(TestApp app, String text) async {
    await app.tester.enterText(find.byType(TextField), text);
    await app.tester.pump(const Duration(milliseconds: 300));
    await app.settle();
  }

  Future<void> openFilter(TestApp app) async {
    await app.tester.tap(find.bySemanticsLabel(RegExp('^${Strings.filter}')));
    await app.settle();
  }

  /// A chip of the sheet, or of the page when no sheet is open.
  Future<void> choose(TestApp app, String label) async {
    await app.tester.tap(find.widgetWithText(AppFilterChip, label).last);
    await app.settle();
  }

  testWidgets('shows every service with its state and buttons', (tester) async {
    await startWith(tester, everyState());
    expect(names(tester), hasLength(6));
    for (final (name, badge, actions) in [
      ('minecraft', 'Çalışıyor', 3),
      ('nextcloud', 'Durdu', 2),
      ('mosquitto', 'Yeniden başlıyor', 2),
      ('homeassistant', 'Sağlıksız', 3),
      ('grafana', 'Kaldırılmış', 0),
    ]) {
      expect(row(tester, name).badge.label, badge);
      expect(row(tester, name).actions, hasLength(actions));
    }
  });

  testWidgets('the memory limit is left out when there is none', (
    tester,
  ) async {
    await startWith(
      tester,
      ServerHttp(
        servers: [serverJson('s1')],
        services: [
          serviceJson(
            'v1',
            name: 'eins',
            values: {'image': 'nginx', 'mem_limit_bytes': 1610612736},
          ),
          serviceJson(
            'v2',
            name: 'zwei',
            values: {'image': 'nginx', 'mem_limit_bytes': null},
          ),
        ],
      ),
    );
    expect(row(tester, 'eins').detail, 'nginx · 1,5 GB RAM');
    expect(row(tester, 'zwei').detail, 'nginx');
  });

  for (final (role, userId, minecraftActions) in [
    ('owner', ownerId, 3),
    ('admin', adminId, 3),
    ('operator', operatorId, 2),
    ('viewer', viewerId, 0),
  ]) {
    testWidgets('the $role has the buttons of the detail', (tester) async {
      final app = await TestApp.start(
        tester,
        session: TestSession.verified,
        userId: userId,
      );
      await app.go(AppRoutes.services(homeServer));
      final inList = [
        for (final action in row(tester, 'minecraft').actions) action.label,
      ];
      expect(inList, hasLength(minecraftActions));
      await app.tap('minecraft');
      expect(app.path, AppRoutes.service(minecraft));
      expect([
        for (final action
            in tester.widget<ServiceRow>(find.byType(ServiceRow)).actions)
          action.label,
      ], inList);
    });
  }

  group('filter', () {
    testWidgets('chips', (tester) async {
      final app = await startWith(tester, everyState());
      await choose(app, 'Durdu');
      expect(names(tester), ['nextcloud']);
      await choose(app, 'Çalışıyor');
      expect(names(tester), ['minecraft', 'jellyfin']);
      await choose(app, 'Tümü');
      expect(names(tester), hasLength(6));
    });

    testWidgets('sheet with state and kind', (tester) async {
      final app = await startWith(tester, everyState());
      expect(find.bySemanticsLabel(Strings.filterActive), findsNothing);
      await openFilter(app);
      for (final label in [
        'Yeniden başlıyor',
        'Sağlıksız',
        'Kaldırılmış',
        'Konteyner',
        'Oyun sunucusu',
      ]) {
        expect(find.widgetWithText(AppFilterChip, label), findsOneWidget);
      }
      await choose(app, 'Sağlıksız');
      // Nothing happens before "Uygula".
      expect(names(tester), hasLength(6));
      await app.tap('Uygula');
      expect(names(tester), ['homeassistant']);
      expect(find.bySemanticsLabel(Strings.filterActive), findsOneWidget);

      await openFilter(app);
      await choose(app, 'Oyun sunucusu');
      await app.tap('Uygula');
      expect(find.text(Strings.noResults), findsOneWidget);
      // The chips of the page belong to the same choice.
      await choose(app, 'Çalışıyor');
      expect(names(tester), ['minecraft']);

      await openFilter(app);
      await app.tap('Temizle');
      expect(names(tester), hasLength(6));
      expect(find.bySemanticsLabel(Strings.filterActive), findsNothing);
    });

    testWidgets('closing the sheet changes nothing', (tester) async {
      final app = await startWith(tester, everyState());
      await openFilter(app);
      await choose(app, 'Kaldırılmış');
      await app.back();
      expect(find.byType(GlassSheet), findsNothing);
      expect(names(tester), hasLength(6));
      await openFilter(app);
      await app.tap('Uygula');
      expect(names(tester), hasLength(6));
    });
  });

  group('search', () {
    testWidgets('waits until the user stops typing', (tester) async {
      final http = everyState();
      final app = await startWith(tester, http);
      http.requests.clear();
      await tester.enterText(find.byType(TextField), 'mi');
      await tester.pump(const Duration(milliseconds: 200));
      await tester.enterText(find.byType(TextField), ' mine ');
      await tester.pump(const Duration(milliseconds: 200));
      expect(http.count(_list), 0);
      await tester.pump(const Duration(milliseconds: 100));
      await app.settle();
      expect(http.requests.single.uri.queryParameters, {'q': 'mine'});
      expect(names(tester), ['minecraft']);

      await search(app, 'yok');
      expect(find.text('Sonuç yok'), findsOneWidget);
      await search(app, '');
      expect(names(tester), hasLength(6));
    });

    testWidgets('a late answer does not replace a newer one', (tester) async {
      final late = Completer<void>();
      final http = everyState();
      final app = await startWith(tester, http);
      http.on[_list] = (request) async {
        if (request.uri.queryParameters['q'] == 'mine') await late.future;
        return http.servicesAnswer(request);
      };
      await tester.enterText(find.byType(TextField), 'mine');
      await tester.pump(const Duration(milliseconds: 300));
      await search(app, 'jelly');
      late.complete();
      await app.settle();
      expect(names(tester), ['jellyfin']);
    });
  });

  group('command', () {
    /// `v1` runs one command. [end] gives it a result.
    ServerHttp withCommand({String health = 'ok'}) {
      final http = ServerHttp(
        servers: [serverJson('s1', health: health)],
        services: [
          serviceJson('v1'),
          serviceJson('v2', name: 'jellyfin'),
        ],
      );
      http.on[_send] = (_) {
        http
          ..commands = [commandJson('c1')]
          ..services = [
            serviceJson('v1', active: activeJson(commandJson('c1'))),
            http.services.last,
          ];
        return jsonAnswer(202, http.commands.single);
      };
      return http;
    }

    void end(ServerHttp http, String status) => http
      ..commands = [commandJson('c1', status: status)]
      ..services = [
        serviceJson(
          'v1',
          status: status == 'succeeded' ? 'stopped' : 'running',
        ),
        http.services.last,
      ];

    Future<void> stop(TestApp app) async {
      await press(app, 'minecraft', Strings.actionStop);
      expect(find.text('minecraft durdurulsun mu?'), findsOneWidget);
      await app.tap(Strings.actionStop);
    }

    bool isOpen(WidgetTester tester, String service) =>
        tester.widget<AppIconButton>(button(service, Strings.actionLog)).isOpen;

    testWidgets('its state takes the place of the badge', (tester) async {
      final http = withCommand();
      final app = await startWith(tester, http);
      await stop(app);
      expect(find.text(Strings.commandAccepted), findsOneWidget);
      expect(row(tester, 'minecraft').badge.label, 'Kuyrukta');
      expect(row(tester, 'minecraft').statusText, isNull);
      expect(isOpen(tester, 'minecraft'), isFalse);
      expect(isOpen(tester, 'jellyfin'), isTrue);

      http.commands = [commandJson('c1', status: 'acked')];
      await tester.pump(const Duration(seconds: 2));
      await app.settle();
      expect(row(tester, 'minecraft').badge.label, 'Yürütülüyor');

      end(http, 'succeeded');
      await tester.pump(const Duration(seconds: 2));
      await app.settle();
      expect(find.text('minecraft durduruldu'), findsOneWidget);
      expect(row(tester, 'minecraft').badge.label, 'Durdu');
      expect(isOpen(tester, 'minecraft'), isTrue);
    });

    testWidgets('that failed says why', (tester) async {
      final http = withCommand();
      final app = await startWith(tester, http);
      await stop(app);
      end(http, 'timeout');
      await tester.pump(const Duration(seconds: 2));
      await app.settle();
      expect(find.text('Durdur tamamlanamadı: Zaman aşımı'), findsOneWidget);
      expect(row(tester, 'minecraft').badge.label, 'Çalışıyor');
    });

    testWidgets('tells its result while the row is far off the screen', (
      tester,
    ) async {
      final http = withCommand();
      http.services = [
        ...http.services,
        for (var i = 3; i < 30; i++) serviceJson('v$i', name: 'dienst-$i'),
      ];
      final app = await startWith(tester, http, size: portrait);
      await stop(app);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(find.text('minecraft').hitTestable(), findsNothing);
      http.commands = [commandJson('c1', status: 'succeeded')];
      await tester.pump(const Duration(seconds: 2));
      await app.settle();
      expect(find.text('minecraft durduruldu'), findsOneWidget);
    });

    testWidgets('goes on in the detail', (tester) async {
      final http = withCommand();
      final app = await startWith(tester, http);
      await stop(app);
      await app.tap('minecraft');
      expect(find.text('Kuyrukta…'), findsOneWidget);
      end(http, 'succeeded');
      http.requests.clear();
      await tester.pump(const Duration(seconds: 2));
      await app.settle();
      expect(http.count('GET /commands/c1'), 1);
      expect(find.text('minecraft durduruldu'), findsOneWidget);
      expect(find.text('Durdu'), findsOneWidget);
      await app.back();
      expect(row(tester, 'minecraft').badge.label, 'Durdu');
      expect(isOpen(tester, 'minecraft'), isTrue);
    });

    testWidgets('without an agent it says when it is cancelled', (
      tester,
    ) async {
      final app = await startWith(tester, withCommand(health: 'offline'));
      await stop(app);
      expect(find.text(Strings.commandOffline), findsOneWidget);
    });

    testWidgets('403 shows the message and takes the button away', (
      tester,
    ) async {
      final http = withCommand();
      http.on[_send] = (_) {
        http.services = [
          serviceJson('v1', capabilities: ['logs.read']),
          http.services.last,
        ];
        return errorAnswer(403, 'forbidden');
      };
      final app = await startWith(tester, http);
      await stop(app);
      expect(find.text(Strings.denied), findsOneWidget);
      expect(button('minecraft', Strings.actionStop), findsNothing);
      expect(button('jellyfin', Strings.actionStop), findsOneWidget);
    });
  });

  testWidgets('the log button opens the detail and fetches the log once', (
    tester,
  ) async {
    final http = everyState();
    http.on['POST /services/v1/logs'] = (_) {
      http.commands = [
        commandJson(
          'c1',
          action: 'logs_tail',
          status: 'succeeded',
          output: 'eins',
        ),
      ];
      return jsonAnswer(
        202,
        commandJson('c1', action: 'logs_tail', status: 'queued'),
      );
    };
    final app = await startWith(tester, http);
    await press(app, 'minecraft', Strings.actionLog);
    expect(app.path, AppRoutes.service('v1'));
    expect(find.text(Strings.fetchingLog), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await app.settle();
    expect(find.byType(LogBox), findsOneWidget);
    setScreen(tester, landscape);
    await app.settle();
    expect(find.byType(LogBox), findsOneWidget);
    expect(http.count('POST /services/v1/logs'), 1);

    // The row itself does not.
    setScreen(tester, portrait);
    await app.back();
    await app.tap('minecraft');
    expect(find.text(Strings.fetchLog), findsOneWidget);
    expect(http.count('POST /services/v1/logs'), 1);
  });

  testWidgets('is loaded again every 30 seconds while visible', (tester) async {
    final http = everyState();
    final app = await startWith(tester, http);
    expect(http.count(_list), 1);
    await tester.pump(const Duration(seconds: 30));
    await app.settle();
    expect(http.count(_list), 2);
    await app.tap('jellyfin');
    http.requests.clear();
    await tester.pump(const Duration(minutes: 2));
    expect(http.count(_list), 0);
    await app.back();
    expect(http.count(_list), 1);
  });

  testWidgets('no services', (tester) async {
    await startWith(tester, ServerHttp(servers: [serverJson('s1')]));
    expect(find.text('Servis bulunamadı'), findsOneWidget);
    expect(find.text(Strings.noServicesText), findsOneWidget);
    expect(find.byType(AppFilterChip), findsNothing);
  });

  testWidgets('loading, then an error with another try', (tester) async {
    final answer = Completer<void>();
    final http = everyState();
    http.on[_list] = (request) async {
      await answer.future;
      return noConnection(request);
    };
    final app = await startWith(tester, http);
    expect(find.text(Strings.loading), findsWidgets);
    answer.complete();
    await app.settle();
    expect(find.text('Servisler yüklenemedi'), findsOneWidget);
    http.on.clear();
    await app.tap(Strings.retry);
    expect(names(tester), hasLength(6));
  });

  testWidgets('landscape has the search in the header row and two columns', (
    tester,
  ) async {
    await startWith(tester, everyState(), size: landscape);
    double left(String text) => tester.getTopLeft(find.text(text)).dx;
    expect(left('jellyfin'), greaterThan(left('minecraft') + 200));
    expect(left('nextcloud'), left('minecraft'));
    expect(
      tester.getRect(find.byType(AppSearchBar)).bottom,
      lessThanOrEqualTo(56),
    );
  });

  group('groups', () {
    Map<String, Object?> grouped(
      String id,
      String name,
      String status, {
      String? group = 'media',
      List<String> capabilities = allServiceCapabilities,
    }) => serviceJson(
      id,
      name: name,
      status: status,
      capabilities: capabilities,
      values: {'group_name': group},
    );

    ServerHttp media({String health = 'ok'}) => ServerHttp(
      servers: [
        serverJson('s1', values: {'health': health}),
      ],
      services: [
        grouped('v1', 'alpha', 'stopped', group: null),
        grouped('v2', 'beta', 'running'),
        grouped('v3', 'gamma', 'stopped'),
        grouped('v4', 'delta', 'stopped'),
        grouped('v5', 'epsilon', 'stopped', capabilities: ['logs.read']),
        grouped('v6', 'zeta', 'missing'),
      ],
    );

    testWidgets('are headed by name and state, the rest comes last', (
      tester,
    ) async {
      await startWith(tester, media());
      expect(find.text('media · 1/4 çalışıyor'), findsOneWidget);
      expect(find.text('Diğer · 0/1 çalışıyor'), findsOneWidget);
      expect(names(tester), [
        'beta',
        'gamma',
        'delta',
        'epsilon',
        'zeta',
        'alpha',
      ]);
      expect(find.text(Strings.startAll), findsOneWidget);
    });

    testWidgets('a list without groups stays flat', (tester) async {
      await startWith(tester, everyState());
      expect(find.textContaining('çalışıyor'), findsNothing);
      expect(find.text(Strings.startAll), findsNothing);
    });

    testWidgets('an offline server has no start button', (tester) async {
      await startWith(tester, media(health: 'offline'));
      expect(find.text(Strings.startAll), findsNothing);
    });

    testWidgets('starts the allowed stopped services one by one', (
      tester,
    ) async {
      final http = media();
      final sent = <String>[];
      http.on['POST /services/v3/commands'] = (_) {
        sent.add('v3');
        return jsonAnswer(202, commandJson('c3', action: 'start'));
      };
      http.on['POST /services/v4/commands'] = (_) {
        sent.add('v4');
        return jsonAnswer(
          202,
          commandJson('c4', action: 'start', status: 'succeeded'),
        );
      };
      var status = 'acked';
      http.on['GET /commands/c3'] = (_) =>
          jsonAnswer(200, commandJson('c3', action: 'start', status: status));
      final app = await startWith(tester, http);

      await app.tester.tap(find.text(Strings.startAll));
      await app.tester.pump(const Duration(seconds: 2));
      await app.tester.pump(const Duration(milliseconds: 100));
      expect(sent, ['v3']);
      expect(find.text('Başlatılıyor 1/2'), findsOneWidget);

      status = 'failed';
      await app.tester.pump(const Duration(seconds: 2));
      await app.settle();
      expect(sent, ['v3', 'v4']);
      expect(find.text('media: 1/2 servis başlatıldı'), findsOneWidget);
      await app.tester.pump(const Duration(seconds: 3));
      await app.settle();
    });
  });
}

extension on AppIconButton {
  bool get isOpen => onPressed != null;
}
