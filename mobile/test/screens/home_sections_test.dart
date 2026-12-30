import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/app.dart';
import '../support/auth_steps.dart';
import '../support/fake_http.dart';
import '../support/server_http.dart';
import '../support/test_app.dart';

/// 3. What the overview shows of the server whose card is visible.
void main() {
  const every = [
    'server.view',
    'service.view',
    'command.history',
    'audit.read',
  ];

  Map<String, Object?> server(
    String id, {
    String health = 'ok',
    List<String> capabilities = every,
  }) => serverJson(
    id,
    name: id,
    health: health,
    values: {'capabilities': capabilities, 'open_alert_count': 0},
  );

  /// Tall enough for the whole page.
  Future<TestApp> startWith(
    WidgetTester tester,
    ServerHttp http, {
    Size size = const Size(360, 1600),
  }) => TestApp.start(
    tester,
    session: TestSession.verified,
    http: http,
    size: size,
  );

  List<ServiceCompactRow> services(WidgetTester tester) => tester
      .widgetList<ServiceCompactRow>(find.byType(ServiceCompactRow))
      .toList();

  List<CommandRow> commands(WidgetTester tester) =>
      tester.widgetList<CommandRow>(find.byType(CommandRow)).toList();

  Finder allOf(String title) => find.descendant(
    of: find.widgetWithText(SectionHeader, title),
    matching: find.text(Strings.all),
  );

  int sectionRequests(ServerHttp http, String id) => http.calls
      .where(
        (call) => [
          'services',
          'metrics',
          'commands',
        ].any((part) => call == 'GET /servers/$id/$part'),
      )
      .length;

  group('the shown server', () {
    ServerHttp three() =>
        ServerHttp(servers: [for (final id in 'abc'.split('')) server(id)])
          ..on.addAll({
            for (final id in 'abc'.split(''))
              'GET /servers/$id/services': (_) => jsonAnswer(200, {
                'items': [serviceJson('v$id', name: 'servis-$id')],
              }),
          });

    testWidgets('changes with the card, and only that one is asked', (
      tester,
    ) async {
      final http = three();
      final app = await startWith(tester, http);
      expect(find.text('servis-a'), findsOneWidget);
      expect(sectionRequests(http, 'a'), 3);
      expect(sectionRequests(http, 'b'), 0);

      await app.swipeCards();
      expect(find.text('servis-b'), findsOneWidget);
      expect(find.text('servis-a'), findsNothing);
      expect(sectionRequests(http, 'b'), 3);
      expect(sectionRequests(http, 'c'), 0);
    });

    testWidgets('is not one that is only passed', (tester) async {
      final http = three();
      final app = await startWith(tester, http);
      final row = find.byType(CardCarousel);
      double left() => tester
          .getRect(
            find.ancestor(
              of: find.text('b'),
              matching: find.byType(ServerCard),
            ),
          )
          .left;
      await tester.fling(row, const Offset(-150, 0), 800);
      while (left() > 116) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      // The next one catches the row on its way.
      expect(left(), greaterThan(18));
      await tester.fling(row, const Offset(-150, 0), 800);
      await app.settle();
      expect(find.text('servis-c'), findsOneWidget);
      expect(sectionRequests(http, 'b'), 0);
    });

    testWidgets('is the one that takes the place of a deleted one', (
      tester,
    ) async {
      final http = three();
      final app = await startWith(tester, http);
      await app.swipeCards();
      http.servers = [server('a'), server('c')];
      await tester.pump(AutoRefresh.usual);
      await app.settle();
      expect(find.text('servis-c'), findsOneWidget);
      // The last one: the one before it.
      http.servers = [server('a')];
      await tester.pump(AutoRefresh.usual);
      await app.settle();
      expect(find.text('servis-a'), findsOneWidget);
    });

    /// The card at its place and the sections are about the same server.
    void expectShown(WidgetTester tester, String id) {
      final card = find.ancestor(
        of: find.text(id),
        matching: find.byType(ServerCard),
      );
      expect(
        tester.getRect(card).left,
        closeTo(tester.getRect(find.byType(CardCarousel)).left, 21),
      );
      expect(find.text('servis-$id'), findsOneWidget);
      expect(find.byType(ServiceCompactRow), findsOneWidget);
    }

    Future<void> change(TestApp app, ServerHttp http, String ids) async {
      http.servers = [for (final id in ids.split('')) server(id)];
      await app.tester.pump(AutoRefresh.usual);
      await app.settle();
    }

    testWidgets('stays when the order changes before any swipe', (
      tester,
    ) async {
      final http = three();
      final app = await startWith(tester, http);
      expectShown(tester, 'a');
      await change(app, http, 'bac');
      expectShown(tester, 'a');
    });

    testWidgets('stays when the order changes after a deletion', (
      tester,
    ) async {
      final http = three();
      final app = await startWith(tester, http);
      await app.swipeCards();
      await change(app, http, 'ac');
      expectShown(tester, 'c');
      await change(app, http, 'ca');
      expectShown(tester, 'c');
    });

    testWidgets('stays when the order changes and the phone is turned', (
      tester,
    ) async {
      final http = three();
      final app = await startWith(tester, http);
      await app.swipeCards();
      http.servers = [server('c'), server('b'), server('a')];
      await tester.pump(AutoRefresh.usual);
      await app.settle();
      expect(find.text('servis-b'), findsOneWidget);
      setScreen(tester, landscape);
      await app.settle();
      expect(find.text('servis-b'), findsOneWidget);
      expect(find.byType(ServiceCompactRow), findsOneWidget);
    });
  });

  group('states', () {
    testWidgets('offline says so and shows the last known state', (
      tester,
    ) async {
      final app = await startWith(
        tester,
        ServerHttp(
          servers: [server('s1', health: 'offline')],
          services: [serviceJson('v1', status: 'stopped')],
        ),
      );
      final banner = tester.widget<InfoBanner>(find.byType(InfoBanner));
      expect(banner.kind, BannerKind.warning);
      expect(find.text('Ajan çevrimdışı'), findsOneWidget);
      expect(
        find.text(
          'Son bilinen durum gösteriliyor. Komutlar 5 dakika kuyrukta bekler.',
        ),
        findsOneWidget,
      );
      expect(find.text('Son bilinen durum'), findsOneWidget);
      expect(find.text('0/1 çalışıyor'), findsNothing);
      expect(app.path, AppRoutes.home);
    });

    testWidgets('pending has no sections and asks for none', (tester) async {
      final http = ServerHttp(
        servers: [server('s1', health: 'pending')],
        services: [serviceJson('v1')],
        commands: [commandJson('c1')],
      );
      final app = await startWith(tester, http);
      await tester.pump(const Duration(minutes: 6));
      await app.settle();
      expect(find.byType(SectionHeader), findsNothing);
      expect(find.byType(MetricCard), findsNothing);
      expect(find.byType(InfoBanner), findsNothing);
      expect(sectionRequests(http, 's1'), 0);
    });

    testWidgets('without services, points and commands', (tester) async {
      await startWith(
        tester,
        ServerHttp(
          servers: [server('s1')],
          services: [serviceJson('v1', status: 'missing')],
        )..metrics = metricsJson(const []),
      );
      expect(find.text(Strings.noServices), findsOneWidget);
      expect(find.text(Strings.noServicesText), findsOneWidget);
      expect(allOf(Strings.titleServices), findsOneWidget);
      expect(find.byType(MetricCard), findsNothing);
      expect(find.text(Strings.recentCommands), findsNothing);
    });

    for (final (part, title) in [
      ('services', 'Servisler yüklenemedi'),
      ('metrics', 'Metrikler yüklenemedi'),
      ('commands', 'İşlemler yüklenemedi'),
    ]) {
      for (final code in ['internal', 'not_found']) {
        testWidgets('$part may fail alone with $code', (tester) async {
          final call = 'GET /servers/s1/$part';
          final http =
              ServerHttp(
                  servers: [server('s1')],
                  services: [serviceJson('v1')],
                  commands: [commandJson('c1', status: 'succeeded')],
                )
                ..on[call] = (_) =>
                    errorAnswer(code == 'internal' ? 500 : 404, code);
          final app = await startWith(tester, http);
          void expectParts({required bool all}) {
            expect(find.text(title), all ? findsNothing : findsOneWidget);
            for (final (name, type) in [
              ('services', ServiceCompactRow),
              ('metrics', MetricCard),
              ('commands', CommandRow),
            ]) {
              expect(
                find.byType(type),
                all || name != part ? findsOneWidget : findsNothing,
              );
            }
          }

          expect(app.path, AppRoutes.home);
          expectParts(all: false);
          http.on.clear();
          await app.tap(Strings.retry);
          expectParts(all: true);
        });
      }
    }
  });

  group('services', () {
    testWidgets('are four, those that need attention first', (tester) async {
      final app = await startWith(
        tester,
        ServerHttp(
          servers: [server('s1')],
          services: [
            serviceJson('1', name: 'b-calisan'),
            serviceJson('2', name: 'a-calisan'),
            serviceJson('3', name: 'yeniden', status: 'restarting'),
            serviceJson('4', name: 'durdu', status: 'stopped'),
            serviceJson('5', name: 'sagliksiz', status: 'unhealthy'),
            serviceJson('6', name: 'yok', status: 'missing'),
          ],
        ),
      );
      expect(
        [
          for (final row in services(tester))
            (row.name, row.badge.label, row.action?.label),
        ],
        [
          ('sagliksiz', 'Sağlıksız', Strings.actionRestart),
          ('durdu', 'Durdu', Strings.actionStart),
          ('yeniden', 'Yeniden başlıyor', null),
          ('a-calisan', 'Çalışıyor', Strings.actionRestart),
        ],
      );
      // As on screen 8: an unhealthy one runs, a missing one does not count.
      expect(find.text('3/5 çalışıyor'), findsOneWidget);

      await app.tap('durdu');
      expect(app.path, AppRoutes.service('4'));
      await app.back();
      await tester.tap(allOf(Strings.titleServices));
      await app.settle();
      expect(app.path, AppRoutes.services('s1'));
    });

    testWidgets('are neither shown nor asked for without service.view', (
      tester,
    ) async {
      final http = ServerHttp(
        servers: [
          server('s1', capabilities: ['server.view']),
        ],
        services: [serviceJson('v1')],
      );
      final app = await startWith(tester, http);
      await tester.pump(AutoRefresh.usual);
      await app.settle();
      expect(find.text(Strings.titleServices), findsNothing);
      expect(http.count('GET /servers/s1/services'), 0);
      expect(find.byType(MetricCard), findsOneWidget);
    });

    testWidgets('have an arrow without a permission', (tester) async {
      await startWith(
        tester,
        ServerHttp(
          servers: [server('s1')],
          services: [
            serviceJson('v1', capabilities: ['service.stop', 'logs.read']),
          ],
        ),
      );
      expect(services(tester).single.action, isNull);
      expect(
        find.descendant(
          of: find.byType(ServiceCompactRow),
          matching: find.byType(RowCaret),
        ),
        findsOneWidget,
      );
    });
  });

  group('a command', () {
    const send = 'POST /services/v1/commands';

    ServerHttp serverWith(String status, {String health = 'ok'}) => ServerHttp(
      servers: [server('s1', health: health)],
      services: [serviceJson('v1', status: status)],
    );

    void accept(ServerHttp http, String action) => http.on[send] = (_) {
      http.commands = [commandJson('c1', action: action)];
      return jsonAnswer(202, http.commands.single);
    };

    Future<void> press(TestApp app, String label) async {
      await app.tester.tap(
        find.descendant(
          of: find.byType(ServiceCompactRow),
          matching: find.byWidgetPredicate(
            (widget) => widget is AppIconButton && widget.label == label,
          ),
        ),
      );
      await app.settle();
    }

    testWidgets('starts at once and tells how it ended', (tester) async {
      final http = serverWith('stopped');
      accept(http, 'start');
      final app = await startWith(tester, http);
      await press(app, Strings.actionStart);
      expect(http.bodies(send).single['action'], 'start');
      expect(find.text(Strings.commandAccepted), findsOneWidget);
      final row = services(tester).single;
      expect(row.statusText, 'Başlat · Kuyrukta');
      expect(row.action!.onPressed, isNull);
      // It appears in the last commands too.
      expect(commands(tester).single.title, 'minecraft · Başlat');

      http
        ..commands = [commandJson('c1', action: 'start', status: 'succeeded')]
        ..services = [serviceJson('v1')];
      await tester.pump(const Duration(seconds: 2));
      await app.settle();
      expect(find.text('minecraft başlatıldı'), findsOneWidget);
      expect(services(tester).single.badge.label, 'Çalışıyor');
      expect(services(tester).single.action!.onPressed, isNotNull);
      expect(commands(tester).single.badge.kind, StatusKind.success);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('keeps its row until it has ended', (tester) async {
      final http = ServerHttp(
        servers: [server('s1')],
        services: [
          for (var i = 1; i <= 4; i++)
            serviceJson('v$i', name: 'servis-$i', status: 'stopped'),
          serviceJson('v5', name: 'servis-5'),
        ],
      );
      accept(http, 'start');
      final app = await startWith(tester, http);
      await tester.tap(
        find
            .descendant(
              of: find.widgetWithText(ServiceCompactRow, 'servis-1'),
              matching: find.byType(AppIconButton),
            )
            .first,
      );
      await app.settle();
      // It runs now and four others need more attention.
      http.services = [
        serviceJson('v1', name: 'servis-1'),
        for (var i = 2; i <= 5; i++)
          serviceJson('v$i', name: 'servis-$i', status: 'stopped'),
      ];
      await tester.pump(AutoRefresh.usual);
      await app.settle();
      expect(
        [for (final row in services(tester)) row.name],
        ['servis-2', 'servis-3', 'servis-4', 'servis-1'],
      );
      http.commands = [commandJson('c1', action: 'start', status: 'succeeded')];
      await tester.pump(const Duration(seconds: 2));
      await app.settle();
      expect(find.text('servis-1 başlatıldı'), findsOneWidget);
      expect(
        [for (final row in services(tester)) row.name],
        ['servis-2', 'servis-3', 'servis-4', 'servis-5'],
      );
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('to restart has to be confirmed', (tester) async {
      final http = serverWith('running');
      accept(http, 'restart');
      final app = await startWith(tester, http);
      await press(app, Strings.actionRestart);
      expect(find.text('minecraft yeniden başlatılsın mı?'), findsOneWidget);
      await app.tap(Strings.cancel);
      expect(http.count(send), 0);

      await press(app, Strings.actionRestart);
      await app.tap(Strings.actionRestart);
      expect(http.bodies(send).single['action'], 'restart');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('of someone else closes the button', (tester) async {
      await startWith(
        tester,
        ServerHttp(
          servers: [server('s1')],
          services: [
            serviceJson(
              'v1',
              active: activeJson(
                commandJson('c9', action: 'restart', status: 'acked'),
              ),
            ),
          ],
        ),
      );
      final row = services(tester).single;
      expect(row.statusText, 'Yeniden başlat · Yürütülüyor');
      expect(row.action!.onPressed, isNull);
    });

    testWidgets('for an offline agent says that it waits', (tester) async {
      final http = serverWith('stopped', health: 'offline');
      accept(http, 'start');
      final app = await startWith(tester, http);
      await press(app, Strings.actionStart);
      expect(find.text(Strings.commandOffline), findsOneWidget);
      // The list has said it already.
      expect(http.count('GET /servers/s1'), 0);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('that is refused loads the services again', (tester) async {
      final http = serverWith('stopped')
        ..on[send] = (_) => errorAnswer(403, 'forbidden');
      final app = await startWith(tester, http);
      http.services = [
        serviceJson('v1', status: 'stopped', capabilities: const []),
      ];
      await press(app, Strings.actionStart);
      expect(find.text(Strings.denied), findsOneWidget);
      expect(find.byType(InfoBanner), findsNothing);
      expect(services(tester).single.action, isNull);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('that may not have arrived opens the button again', (
      tester,
    ) async {
      final http = serverWith('stopped')..on[send] = noConnection;
      final app = await startWith(tester, http);
      await press(app, Strings.actionStart);
      expect(find.text(Strings.errorNetwork), findsOneWidget);
      expect(services(tester).single.action!.onPressed, isNotNull);
      expect(http.count('GET /servers/s1/services'), 2);
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('the last 24 hours', () {
    testWidgets('show the highest value and open the metrics', (tester) async {
      final semantics = tester.ensureSemantics();
      final now = tester.binding.clock.now();
      final app = await startWith(
        tester,
        ServerHttp(servers: [server('s1')])
          ..metrics = metricsJson([
            pointJson(
              now.subtract(const Duration(minutes: 10)),
              cpu: 40,
              cpuMax: 68,
            ),
            pointJson(now.subtract(const Duration(minutes: 5)), cpu: 95),
          ]),
      );
      final card = tester.widget<MetricCard>(find.byType(MetricCard));
      expect((card.label, card.value), ('CPU, son 24 saat', 'En yüksek %95'));
      expect(card.chart.warning, isFalse);
      final spoken = find.bySemanticsLabel(
        'CPU, son 24 saat, şu an yüzde 95, en yüksek yüzde 95',
      );
      expect(
        tester.getSemantics(spoken),
        isSemantics(isButton: true, hasTapAction: true),
      );
      await tester.tap(spoken);
      await app.settle();
      expect(app.path, AppRoutes.metrics('s1'));
      semantics.dispose();
    });

    testWidgets('load every 5 minutes and when pulled', (tester) async {
      final http = ServerHttp(servers: [server('s1')]);
      final app = await startWith(tester, http);
      int loads() => http.count('GET /servers/s1/metrics');
      expect(loads(), 1);
      await tester.pump(const Duration(minutes: 4));
      await app.settle();
      expect(loads(), 1);
      expect(http.count('GET /servers/s1/commands'), greaterThan(5));
      await tester.pump(const Duration(minutes: 1));
      await app.settle();
      expect(loads(), 2);

      await tester.fling(find.text('s1'), const Offset(0, 400), 1000);
      await app.settle();
      expect(loads(), 3);
    });
  });

  group('the last commands', () {
    List<Map<String, Object?>> history(WidgetTester tester) {
      final now = tester.binding.clock.now();
      Map<String, Object?> command(
        String id,
        String action,
        String status,
        Duration age,
      ) => commandJson(
        id,
        action: action,
        status: status,
        values: {'created_at': now.subtract(age).toUtc().toIso8601String()},
      );
      return [
        command('1', 'logs_tail', 'succeeded', const Duration(minutes: 1)),
        command('2', 'start', 'succeeded', const Duration(hours: 2)),
        command('3', 'restart', 'failed', const Duration(hours: 3)),
        command('4', 'stop', 'timeout', const Duration(hours: 4)),
        command('5', 'stop', 'succeeded', const Duration(hours: 5)),
      ];
    }

    testWidgets('are three without the logs', (tester) async {
      final http = ServerHttp(
        servers: [server('s1')],
        commands: history(tester),
      );
      final app = await startWith(tester, http);
      expect(
        http.requests
            .firstWhere((it) => it.call == 'GET /servers/s1/commands')
            .uri
            .queryParameters,
        {'limit': '20'},
      );
      expect(
        [
          for (final row in commands(tester))
            (row.badge.kind, row.title, row.detail),
        ],
        [
          (StatusKind.success, 'minecraft · Başlat', 'Derya Aksoy, 2 sa önce'),
          (
            StatusKind.error,
            'minecraft · Yeniden başlat',
            'Başarısız, Derya Aksoy, 3 sa önce',
          ),
          (
            StatusKind.warning,
            'minecraft · Durdur',
            'Zaman aşımı, Derya Aksoy, 4 sa önce',
          ),
        ],
      );
      await tester.tap(allOf(Strings.recentCommands));
      await app.settle();
      expect(app.path, AppRoutes.audit('s1'));
    });

    testWidgets('lead nowhere without audit.read', (tester) async {
      await startWith(
        tester,
        ServerHttp(
          // Without command.history the backend sends only the own ones.
          servers: [
            server('s1', capabilities: ['server.view', 'service.view']),
          ],
          commands: history(tester),
        ),
      );
      expect(commands(tester), hasLength(3));
      expect(allOf(Strings.recentCommands), findsNothing);
    });
  });

  testWidgets('landscape: the chart below the cards, the rest beside them', (
    tester,
  ) async {
    final app = await startWith(
      tester,
      ServerHttp(
        servers: [server('s1', health: 'offline')],
        services: [serviceJson('v1')],
        commands: [commandJson('c1', status: 'succeeded')],
      ),
      size: landscape,
    );
    await app.settle();
    double left(Type type) => tester.getRect(find.byType(type)).left;
    expect(left(CardCarousel), 100);
    expect(left(MetricCard), 100);
    for (final type in [InfoBanner, ServiceCompactRow, CommandRow]) {
      expect(left(type), 450);
    }
  });
}
