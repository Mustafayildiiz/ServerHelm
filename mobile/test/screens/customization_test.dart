import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/customization.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/providers/customization_provider.dart';
import 'package:serverhelm/screens/servers/server_summary_card.dart';
import 'package:serverhelm/widgets/widgets.dart';
import 'package:xterm2/xterm.dart' show TerminalView;

import '../support/app.dart';
import '../support/auth_steps.dart';
import '../support/customization_scenes.dart';
import '../support/fake_http.dart';
import '../support/alert_scenes.dart';
import '../support/server_http.dart';
import '../support/terminal_scenes.dart';
import '../support/test_app.dart';

/// 32 to 35, and what they change on the screens 3, 4 and 31.
void main() {
  const every = ['server.view', 'service.view', 'command.history'];

  Map<String, Object?> server(
    String id, {
    String? name,
    List<String> capabilities = every,
  }) => serverJson(
    id,
    name: name ?? id,
    values: {'capabilities': capabilities, 'open_alert_count': 0},
  );

  Future<TestApp> startWith(
    WidgetTester tester,
    ServerHttp http, {
    Map<String, Object> preferences = const {},
    Size size = const Size(360, 1600),
  }) => TestApp.start(
    tester,
    session: TestSession.verified,
    http: http,
    size: size,
    preferences: preferences,
  );

  Customization customOf(TestApp app) =>
      app.container.read(customizationProvider);

  List<String> names(WidgetTester tester) => [
    for (final row in tester.widgetList<ServiceCompactRow>(
      find.byType(ServiceCompactRow),
    ))
      row.name,
  ];

  ServerHttp oneServer() => ServerHttp(
    servers: [server('s1')],
    services: [
      for (final (name, status) in [
        ('a', 'running'),
        ('b', 'running'),
        ('c', 'running'),
        ('d', 'running'),
        ('e', 'stopped'),
        ('f', 'running'),
      ])
        serviceJson(name, name: name, status: status),
    ],
    commands: [commandJson('k1', status: 'succeeded')],
  );

  int calls(ServerHttp http, String part) =>
      http.calls.where((call) => call == 'GET /servers/s1/$part').length;

  group('sections', () {
    testWidgets('are in the order of the user', (tester) async {
      final app = await startWith(tester, oneServer());
      double top(Type type) => tester.getTopLeft(find.byType(type).first).dy;
      expect(top(ServiceCompactRow), lessThan(top(MetricCard)));
      expect(top(MetricCard), lessThan(top(CommandRow)));

      await app.push(AppRoutes.homeSettings);
      await app.dragRow(Strings.titleServices, 1);
      expect(customOf(app).sections, [
        HomeSection.chart,
        HomeSection.services,
        HomeSection.commands,
      ]);
      await app.dragRow(Strings.recentCommands, -2);
      expect(customOf(app).sections, [
        HomeSection.commands,
        HomeSection.chart,
        HomeSection.services,
      ]);
      await app.back();
      expect(top(CommandRow), lessThan(top(MetricCard)));
      expect(top(MetricCard), lessThan(top(ServiceCompactRow)));
    });

    testWidgets('that are hidden are never loaded', (tester) async {
      final http = oneServer();
      final app = await startWith(
        tester,
        http,
        preferences: {'custom.hidden': '["services","chart","commands"]'},
      );
      await tester.pump(const Duration(minutes: 6));
      await app.settle();
      for (final part in ['services', 'metrics', 'commands']) {
        expect(calls(http, part), 0, reason: part);
      }
      expect(find.byType(ServerCard), findsOneWidget);

      await app.tap(Strings.editHome);
      expect(app.path, AppRoutes.homeSettings);
      await app.tapCentered(find.widgetWithText(ToggleRow, Strings.cpuLastDay));
      final before = calls(http, 'metrics');
      await app.back();
      // Loaded when it appears, and not before.
      expect(before, 0);
      expect(find.byType(MetricCard), findsOneWidget);
      expect(find.byType(ServiceCompactRow), findsNothing);
      expect(find.text(Strings.editHome), findsNothing);
      expect(calls(http, 'metrics'), isPositive);
      expect(calls(http, 'services'), 0);
    });

    testWidgets('keep the chart below the card in two columns', (tester) async {
      await startWith(
        tester,
        oneServer(),
        size: landscape,
        preferences: {'custom.sections': '["commands","services","chart"]'},
      );
      Offset at(Type type) => tester.getTopLeft(find.byType(type).first);
      expect(at(MetricCard).dx, at(ServerCard).dx);
      expect(at(CommandRow).dy, lessThan(at(ServiceCompactRow).dy));
    });
  });

  testWidgets('the look of the card changes at once', (tester) async {
    final app = await startWith(tester, oneServer());
    expect(find.byType(Gauge), findsNWidgets(3));
    await app.push(AppRoutes.homeSettings);
    await app.tap(Strings.lookBar);
    expect(find.byType(Gauge), findsNothing);
    await app.back();
    expect(find.byType(Gauge), findsNothing);
    expect(
      find.descendant(
        of: find.byType(ServerCard),
        matching: find.byType(Meter),
      ),
      findsNWidgets(3),
    );
  });

  for (final look in ['bar', 'number']) {
    testWidgets('$look: unknown and last known values', (tester) async {
      Map<String, Object?> serverWith(
        String id,
        String health,
        Object? metrics,
      ) => serverJson(
        id,
        name: id,
        health: health,
        values: {
          'capabilities': every,
          'open_alert_count': 0,
          'latest_metrics': metrics,
        },
      );
      final metrics = {
        ...serverJson('x')['latest_metrics']! as Map<String, Object?>,
        'cpu_pct': 95.0,
      };
      final preferences = {'custom.cardLook': look};
      await startWith(
        tester,
        ServerHttp(servers: [serverWith('a', 'ok', null)]),
        preferences: preferences,
      );
      Finder inCard(Finder target) =>
          find.descendant(of: find.byType(ServerCard), matching: target);
      expect(inCard(find.text('-')), findsNWidgets(3));

      await tester.pumpWidget(const SizedBox());
      await startWith(
        tester,
        ServerHttp(servers: [serverWith('a', 'offline', metrics)]),
        preferences: preferences,
      );
      if (look == 'bar') {
        expect(
          tester
              .widgetList<Meter>(inCard(find.byType(Meter)))
              .map((meter) => meter.level),
          everyElement(MeterLevel.offline),
        );
      } else {
        final value = tester.widget<Text>(inCard(find.text('%95')));
        expect(value.style?.color, AppColors.light.neutral);
      }
    });
  }

  group('pinned services', () {
    testWidgets('are first, in the chosen order', (tester) async {
      final http = oneServer();
      final app = await startWith(tester, http);
      expect(names(tester), ['e', 'a', 'b', 'c']);

      await app.push(AppRoutes.homeSettings);
      expect(find.text(Strings.automatic), findsOneWidget);
      await app.tap(Strings.automatic);
      expect(app.path, AppRoutes.pinnedServices('s1'));
      await app.tapCentered(find.widgetWithText(ToggleRow, 'f'));
      await app.tapCentered(find.widgetWithText(ToggleRow, 'c'));
      expect(customOf(app).pins, {
        's1': ['f', 'c'],
      });
      await app.dragRow('f', 1);
      expect(customOf(app).pins, {
        's1': ['c', 'f'],
      });
      await app.back();
      expect(find.text(Strings.serviceCount(2)), findsOneWidget);
      await app.back();
      // The places that are left go to those that need attention.
      expect(names(tester), ['c', 'f', 'e', 'a']);
    });

    testWidgets('are four at most', (tester) async {
      final app = await startWith(
        tester,
        oneServer(),
        preferences: {'custom.pins': '{"s1":["a","b","c"]}'},
      );
      await app.push(AppRoutes.pinnedServices('s1'));
      expect(find.text('3/4'), findsOneWidget);
      await app.tapCentered(find.widgetWithText(ToggleRow, 'd'));
      expect(find.text('4/4'), findsOneWidget);
      expect(find.text(Strings.mostServicesReached), findsOneWidget);
      await app.tapCentered(find.widgetWithText(ToggleRow, 'f'));
      expect(customOf(app).pins['s1'], ['a', 'b', 'c', 'd']);
      await app.tapCentered(find.widgetWithText(ToggleRow, 'a'));
      expect(customOf(app).pins['s1'], ['b', 'c', 'd']);
    });

    testWidgets('stay behind what is unhealthy, and a deleted one takes no '
        'place', (tester) async {
      final http = oneServer();
      http.services = [
        ...http.services,
        serviceJson('z', name: 'z', status: 'unhealthy'),
      ];
      await startWith(
        tester,
        http,
        preferences: {'custom.pins': '{"s1":["gone","f","b","c"]}'},
      );
      expect(names(tester), ['z', 'f', 'b', 'c']);
    });

    testWidgets('never push out what is unhealthy', (tester) async {
      final http = oneServer();
      http.services = [
        ...http.services,
        serviceJson('z', name: 'z', status: 'unhealthy'),
      ];
      await startWith(
        tester,
        http,
        preferences: {'custom.pins': '{"s1":["f","b","c","d"]}'},
      );
      expect(names(tester), ['z', 'f', 'b', 'c', 'd']);
    });

    testWidgets('leave a stopped one out when they are four', (tester) async {
      final http = oneServer();
      await startWith(
        tester,
        http,
        preferences: {'custom.pins': '{"s1":["f","b","c","d"]}'},
      );
      expect(names(tester), ['f', 'b', 'c', 'd']);
      expect(find.text('5/6 çalışıyor'), findsOneWidget);
    });

    testWidgets('are not offered for servers without the permission', (
      tester,
    ) async {
      final app = await startWith(
        tester,
        ServerHttp(
          servers: [
            server('s1', capabilities: ['server.view']),
          ],
        ),
      );
      await app.push(AppRoutes.homeSettings);
      expect(find.text(Strings.sections), findsOneWidget);
      expect(find.text(Strings.pinnedServices), findsNothing);
    });
  });

  group('servers', () {
    ServerHttp three() =>
        ServerHttp(
            servers: [
              server('1', name: 'Şato'),
              server('2', name: 'Çatı'),
              server('3', name: 'İstasyon'),
            ],
          )
          ..on.addAll({
            for (final id in ['1', '2', '3'])
              'GET /servers/$id/services': (_) => jsonAnswer(200, {
                'items': [serviceJson('v$id', name: 'servis-$id')],
              }),
          });

    List<String> cards(WidgetTester tester) => [
      for (final card in tester.widgetList<ServerSummaryCard>(
        find.byType(ServerSummaryCard),
      ))
        card.server.name,
    ];

    testWidgets('have the same order on both screens', (tester) async {
      final app = await startWith(tester, three());
      await app.push(AppRoutes.serverOrder);
      await app.dragRow('Şato', 1);
      expect(customOf(app).serverOrder, ['2', '1', '3']);
      await app.go(AppRoutes.servers);
      expect(cards(tester), ['Çatı', 'Şato', 'İstasyon']);

      await app.go(AppRoutes.serverOrder);
      await app.tap(Strings.sortByName);
      expect(customOf(app).serverOrder, ['2', '3', '1']);
      await app.go(AppRoutes.servers);
      expect(cards(tester), ['Çatı', 'İstasyon', 'Şato']);
    });

    testWidgets('a new order keeps the shown server', (tester) async {
      final app = await startWith(tester, three());
      await app.swipeCards();
      expect(find.text('servis-2'), findsOneWidget);
      await app.push(AppRoutes.serverOrder);
      await app.dragRow('Çatı', 1);
      await app.back();
      expect(find.text('servis-2'), findsOneWidget);
      final card = find.ancestor(
        of: find.text('Çatı'),
        matching: find.byType(ServerCard),
      );
      expect(
        tester.getRect(card).left,
        closeTo(tester.getRect(find.byType(CardCarousel)).left, 21),
      );
    });

    testWidgets('a screen reader can move them', (tester) async {
      final semantics = tester.ensureSemantics();
      await (await startWith(tester, three())).push(AppRoutes.serverOrder);
      expect(
        find.semantics.byPredicate(
          (node) =>
              node
                  .getSemanticsData()
                  .customSemanticsActionIds
                  ?.map(CustomSemanticsAction.getAction)
                  .any((action) => action?.label == 'Aşağı taşı') ??
              false,
        ),
        findsNWidgets(2),
      );
      semantics.dispose();
    });

    testWidgets('a screen reader still reads the status next to an icon', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final app = await startWith(
        tester,
        three(),
        preferences: {'custom.looks': '{"1":["laptop","teal"]}'},
      );
      expect(
        find.bySemanticsLabel(RegExp('^Şato, ${Strings.healthOk}')),
        findsOneWidget,
      );
      await app.go(AppRoutes.servers);
      expect(
        find.bySemanticsLabel(RegExp('${Strings.healthOk}[^]*Şato')),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('get an icon, also without the right to manage them', (
      tester,
    ) async {
      final app = await startWith(tester, three());
      await app.push(AppRoutes.serverOrder);
      expect(find.text(Strings.noIcon), findsNWidgets(3));
      await app.tap('Çatı');
      expect(find.text(Strings.removeIcon), findsNothing);
      await tester.tap(find.bySemanticsLabel(Strings.iconGameController));
      await tester.tap(find.bySemanticsLabel(Strings.accentPink));
      await tester.pump();
      await app.tapButton(Strings.save);
      expect(customOf(app).looks, {
        '2': (icon: ServerIcon.gameController, tint: AppAccent.pink),
      });
      expect(find.text('Oyun kolu, pembe'), findsOneWidget);

      await app.go(AppRoutes.servers);
      expect(find.byType(ServerMark), findsOneWidget);
      expect(find.byType(StatusIcon), findsNWidgets(2));

      await app.go(AppRoutes.serverOrder);
      await app.tap('Çatı');
      await app.tapButton(Strings.removeIcon);
      expect(customOf(app).looks, isEmpty);
    });
  });

  testWidgets('the terminal opens with the chosen size and colours', (
    tester,
  ) async {
    final app = await TestApp.start(
      tester,
      session: TestSession.verified,
      size: const Size(360, 1200),
    );
    await app.go(AppRoutes.terminalSettings);
    await app.tap(Strings.sizeLarge);
    await app.tap(Strings.terminalColorsPaper);
    await app.connectTerminal();
    final view = tester.widget<TerminalView>(find.byType(TerminalView));
    expect(view.textStyle.fontSize, 15);
    expect(view.theme.background, const Color(0xFFF6EFDF));
  });

  testWidgets('what the user arranged is there after a restart', (
    tester,
  ) async {
    final app = await startWith(tester, oneServer());
    await app.push(AppRoutes.homeSettings);
    await app.dragRow(Strings.titleServices, 1);
    await app.tapCentered(find.widgetWithText(ToggleRow, Strings.cpuLastDay));
    await app.tap(Strings.lookBar);
    await app.push(AppRoutes.pinnedServices('s1'));
    await app.tapCentered(find.widgetWithText(ToggleRow, 'f'));
    await app.go(AppRoutes.serverOrder);
    await app.tap(Strings.sortByName);
    await app.tap('s1');
    await tester.tap(find.bySemanticsLabel(Strings.iconRobot));
    await tester.pump();
    await app.tapButton(Strings.save);
    await app.go(AppRoutes.terminalSettings);
    await app.tap(Strings.sizeSmall);
    await app.tap(Strings.terminalColorsGreen);

    await tester.pumpWidget(const SizedBox());
    final again = await TestApp.start(
      tester,
      session: TestSession.verified,
      http: oneServer(),
      // What is stored stays.
      preferences: null,
    );
    final custom = customOf(again);
    expect(custom.sections.first, HomeSection.chart);
    expect(custom.hidden, {HomeSection.chart});
    expect(custom.cardLook, CardLook.bar);
    expect(custom.pins, {
      's1': ['f'],
    });
    expect(custom.serverOrder, ['s1']);
    expect(custom.looks['s1']?.icon, ServerIcon.robot);
    expect(custom.terminalSize, TerminalSize.small);
    expect(custom.terminalColors, TerminalColors.green);
  });

  testWidgets('everything survives a sign-out', (tester) async {
    final app = await startWith(
      tester,
      oneServer(),
      preferences: {'custom.cardLook': 'bar', 'custom.pins': '{"s1":["f"]}'},
    );
    await app.signOut();
    expect(customOf(app).cardLook, CardLook.bar);
    expect(customOf(app).pins, isNotEmpty);
  });
}
