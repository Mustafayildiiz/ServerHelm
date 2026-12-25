import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/app.dart';
import '../support/auth_steps.dart';
import '../support/fake_http.dart';
import '../support/server_http.dart';
import '../support/test_app.dart';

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
    await app.go(AppRoutes.servers);
    http.requests.clear();
    return app;
  }

  List<String> shown(WidgetTester tester) => [
    for (final card in tester.widgetList<ServerCard>(find.byType(ServerCard)))
      card.name,
  ];

  Finder chip(String label) => find.widgetWithText(AppFilterChip, label);

  final servers = [
    serverJson('s1'),
    serverJson('s2', name: 'Atölye', health: 'warning'),
    serverJson('s3', name: 'Depo', health: 'offline'),
  ];

  group('search', () {
    testWidgets('waits until the user stops typing', (tester) async {
      final http = ServerHttp(servers: servers);
      final app = await startWith(tester, http);
      for (final text in ['d', 'de', 'dep']) {
        await tester.enterText(find.byType(TextField), text);
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(http.searches, isEmpty);

      await tester.pump(const Duration(milliseconds: 100));
      await app.settle();
      expect(http.searches, ['dep']);
      expect(shown(tester), ['Depo']);

      await tester.enterText(find.byType(TextField), ' ');
      await tester.pump(const Duration(milliseconds: 300));
      await app.settle();
      expect(shown(tester), hasLength(3));
    });

    testWidgets('starts at once with the key of the keyboard', (tester) async {
      final http = ServerHttp(servers: servers);
      final app = await startWith(tester, http);
      await tester.enterText(find.byType(TextField), 'at');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await app.settle();
      await tester.pump(const Duration(seconds: 1));
      expect(http.searches, ['at']);
      expect(shown(tester), ['Atölye']);
    });

    testWidgets('an old answer never replaces a newer one', (tester) async {
      final http = ServerHttp(servers: servers);
      final app = await startWith(tester, http);
      final slow = Completer<void>();
      http.on['GET /servers'] = (request) async {
        if (request.uri.queryParameters['q'] == 'at') await slow.future;
        return http.listAnswer(request);
      };
      await tester.enterText(find.byType(TextField), 'at');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.enterText(find.byType(TextField), 'depo');
      await tester.pump(const Duration(milliseconds: 300));
      await app.settle();
      expect(http.searches, ['at', 'depo']);
      expect(shown(tester), ['Depo']);

      slow.complete();
      await app.settle();
      expect(shown(tester), ['Depo']);
    });

    testWidgets('keeps the field while results come and go', (tester) async {
      final http = ServerHttp(servers: servers);
      // The columns change with the number of results.
      final app = await startWith(tester, http, size: landscape);
      await tester.showKeyboard(find.byType(TextField));
      for (final text in ['depo', 'yok', '']) {
        tester.testTextInput.enterText(text);
        await tester.pump(const Duration(milliseconds: 300));
        await app.settle();
        final field = tester.widget<TextField>(find.byType(TextField));
        expect(field.focusNode!.hasFocus, isTrue, reason: text);
        expect(field.controller!.text, text);
      }
      expect(shown(tester), hasLength(3));
    });

    testWidgets('without a result can be changed', (tester) async {
      final app = await startWith(tester, ServerHttp(servers: servers));
      await tester.enterText(find.byType(TextField), 'yok');
      await tester.pump(const Duration(milliseconds: 300));
      await app.settle();
      expect(find.text(Strings.noResults), findsOneWidget);
      expect(find.text(Strings.noResultsText), findsOneWidget);
      expect(find.text(Strings.noServers), findsNothing);
      expect(chip(Strings.all), findsOneWidget);
    });
  });

  group('filters', () {
    testWidgets('show the servers with that health', (tester) async {
      final app = await startWith(tester, ServerHttp(servers: servers));
      expect(shown(tester), ['Ev Sunucusu', 'Atölye', 'Depo']);
      for (final (label, names) in [
        (Strings.healthOk, ['Ev Sunucusu']),
        (Strings.healthWarning, ['Atölye']),
        (Strings.healthOffline, ['Depo']),
        (Strings.all, ['Ev Sunucusu', 'Atölye', 'Depo']),
      ]) {
        await tester.tap(chip(label));
        await app.settle();
        expect(shown(tester), names);
        expect(
          [
            for (final chip in tester.widgetList<AppFilterChip>(
              find.byType(AppFilterChip),
            ))
              if (chip.selected) chip.label,
          ],
          [label],
        );
      }
    });

    testWidgets('have "Bekleyen" only for servers without an agent', (
      tester,
    ) async {
      final http = ServerHttp(servers: servers);
      final app = await startWith(tester, http);
      expect(chip(Strings.filterPending), findsNothing);

      http.servers = [...servers, serverJson('s4', health: 'pending')];
      await tester.pump(const Duration(seconds: 30));
      await app.settle();
      await tester.tap(chip(Strings.filterPending));
      await app.settle();
      expect(find.byType(ServerCard), findsOneWidget);

      // Other results do not take the chip away, and neither does the last pairing.
      await tester.enterText(find.byType(TextField), 'depo');
      await tester.pump(const Duration(milliseconds: 300));
      await app.settle();
      expect(find.text(Strings.noResults), findsOneWidget);
      expect(chip(Strings.filterPending), findsOneWidget);
    });

    testWidgets('have no funnel button', (tester) async {
      await startWith(tester, ServerHttp(servers: servers));
      expect(find.bySemanticsLabel(Strings.filter), findsNothing);
    });
  });

  group('states', () {
    testWidgets('empty', (tester) async {
      await startWith(tester, ServerHttp());
      expect(find.text(Strings.noServers), findsOneWidget);
      expect(find.text(Strings.noServersText), findsOneWidget);
      expect(find.byType(AppFilterChip), findsNothing);
      expect(find.byType(AppButton), findsNothing);
    });

    testWidgets('loading, then an error with another try', (tester) async {
      final answer = Completer<void>();
      final http = ServerHttp(servers: servers)
        ..on['GET /servers'] = (request) async {
          await answer.future;
          return errorAnswer(500, 'internal', message: Strings.errorInternal);
        };
      final app = await startWith(tester, http);
      expect(find.text(Strings.loading), findsNWidgets(3));
      expect(find.byType(AppSearchBar), findsOneWidget);
      expect(find.byType(AppFilterChip), findsNothing);

      answer.complete();
      await app.settle();
      expect(find.text(Strings.serversFailed), findsOneWidget);
      expect(find.text(Strings.errorInternal), findsOneWidget);

      http.on.clear();
      await app.tap(Strings.retry);
      expect(shown(tester), hasLength(3));
    });
  });

  testWidgets('shows what the home screen has loaded, and loads it again', (
    tester,
  ) async {
    final http = ServerHttp(servers: servers);
    final app = await TestApp.start(
      tester,
      session: TestSession.verified,
      http: http,
    );
    http.requests.clear();
    http.servers = [serverJson('s1', name: 'Yeni ad')];
    app.router.go(AppRoutes.servers);
    await tester.pump();
    expect(find.text(Strings.loading), findsNothing);
    await app.settle();
    expect(http.count('GET /servers'), 1);
    expect(shown(tester), ['Yeni ad']);
  });

  group('"+" menu', () {
    for (final (label, icon, route) in [
      (Strings.titleAddServer, AppIcons.hardDrives, AppRoutes.addServer),
      (Strings.joinWithCode, AppIcons.userPlus, AppRoutes.acceptInvite),
    ]) {
      testWidgets('leads to "$label"', (tester) async {
        final app = await startWith(tester, ServerHttp());
        await tester.tap(find.byType(GlassFab));
        await app.settle();
        final menu = find.byType(GlassContextMenu<String>);
        expect(
          find.descendant(of: menu, matching: find.byType(Icon)),
          findsNWidgets(2),
        );
        expect(
          find.descendant(of: menu, matching: find.byIcon(icon)),
          findsOneWidget,
        );
        await app.tap(label);
        expect(app.path, route);
        await app.back();
        expect(app.path, AppRoutes.servers);
      });
    }

    testWidgets('closes without going anywhere', (tester) async {
      final app = await startWith(tester, ServerHttp());
      await tester.tap(find.byType(GlassFab));
      await app.settle();
      await app.back();
      expect(find.byType(GlassContextMenu<String>), findsNothing);
      expect(app.path, AppRoutes.servers);
    });
  });

  testWidgets('a card is edited, revoked and deleted without leaving', (
    tester,
  ) async {
    final app = await TestApp.start(tester, session: TestSession.verified);
    await app.go(AppRoutes.servers);
    Future<void> edit(String name) async {
      await tester.tap(find.bySemanticsLabel(Strings.editServerNamed(name)));
      await app.settle();
      expect(find.byType(GlassSheet), findsOneWidget);
    }

    await edit('Ev Sunucusu');
    await app.enter(Strings.serverName, 'Salon');
    await app.tap(Strings.save);
    expect(app.path, AppRoutes.servers);
    expect(find.text(Strings.serverUpdated), findsOneWidget);
    expect(shown(tester), contains('Salon'));

    await edit('Salon');
    await app.tap(Strings.revokeAgent);
    await app.tap(Strings.revoke);
    expect(find.text(Strings.agentRevoked), findsOneWidget);
    expect(find.text(Strings.pendingNote), findsOneWidget);

    await edit('Salon');
    // The key is gone, so there is nothing to revoke.
    expect(find.text(Strings.revokeAgent), findsNothing);
    await app.tap(Strings.deleteServer);
    await app.enter(Strings.serverName, 'Salon');
    await app.tap(Strings.delete);
    expect(app.path, AppRoutes.servers);
    expect(find.text(Strings.serverDeleted), findsOneWidget);
    expect(shown(tester), isNot(contains('Salon')));
  });

  testWidgets('turning the phone moves the search and keeps it', (
    tester,
  ) async {
    final app = await startWith(tester, ServerHttp(servers: servers));
    final field = find.byType(TextField);
    await tester.showKeyboard(field);
    tester.testTextInput.enterText('dep');
    await tester.pump(const Duration(milliseconds: 300));
    await app.settle();
    final below = tester.getRect(field).top;
    expect(below, greaterThan(56));

    setScreen(tester, landscape);
    await tester.pumpAndSettle();
    expect(tester.getRect(field).bottom, lessThan(56));
    expect(tester.widget<TextField>(field).controller!.text, 'dep');
    expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
    expect(shown(tester), ['Depo']);

    setScreen(tester, portrait);
    await tester.pumpAndSettle();
    expect(tester.getRect(field).top, below);
    expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
  });

  testWidgets('a refresh builds only the cards that changed', (tester) async {
    final http = ServerHttp(servers: servers);
    final app = await startWith(tester, http);
    Map<String, ServerCard> cards() => {
      for (final card in tester.widgetList<ServerCard>(find.byType(ServerCard)))
        card.name: card,
    };
    final before = cards();
    // New samples with the same values, and one server that has another state.
    http.servers = [
      serverJson('s1'),
      serverJson('s2', name: 'Atölye', health: 'ok'),
      serverJson('s3', name: 'Depo', health: 'offline'),
    ];
    await tester.pump(const Duration(seconds: 30));
    await app.settle();
    expect(http.count('GET /servers'), 1);
    final after = cards();
    // The same widget was not built again.
    expect(after['Ev Sunucusu'], same(before['Ev Sunucusu']));
    expect(after['Depo'], same(before['Depo']));
    expect(after['Atölye'], isNot(same(before['Atölye'])));
  });

  group('card', () {
    Future<ServerCard> card(
      WidgetTester tester,
      String health, {
      Map<String, Object?> values = const {},
    }) async {
      await startWith(
        tester,
        ServerHttp(
          servers: [serverJson('s1', health: health, values: values)],
        ),
      );
      return tester.widget<ServerCard>(find.byType(ServerCard));
    }

    String before(WidgetTester tester, Duration time) =>
        tester.binding.clock.now().toUtc().subtract(time).toIso8601String();

    testWidgets('online: uptime and the last values', (tester) async {
      final server = await card(
        tester,
        'ok',
        values: {
          'booted_at': before(tester, const Duration(days: 12, hours: 2)),
          'latest_metrics': {
            'ts': before(tester, Duration.zero),
            'cpu_pct': 34.4,
            'mem_pct': 61.2,
            'disk_pct': 72,
            'temp_c': null,
          },
        },
      );
      expect(server.subtitle, '12 gün çalışıyor');
      expect(server.note, isNull);
      expect(find.text('%34'), findsOneWidget);
      expect(find.text('%61'), findsOneWidget);
    });

    testWidgets('online without a sample: dashes', (tester) async {
      final server = await card(
        tester,
        'ok',
        values: {'latest_metrics': null, 'booted_at': null},
      );
      expect(server.subtitle, '-');
      expect(find.text('%0'), findsNothing);
      // Uptime, CPU, RAM and disk.
      expect(find.text('-'), findsNWidgets(4));
    });

    testWidgets('offline: when it was seen, and what happens to commands', (
      tester,
    ) async {
      final server = await card(
        tester,
        'offline',
        values: {
          'last_seen_at': before(tester, const Duration(hours: 3, minutes: 1)),
        },
      );
      expect(server.subtitle, '3 sa önce görüldü');
      expect(find.text(Strings.offlineNote), findsOneWidget);
      // The last known values, without the colour of a warning.
      expect(
        [
          for (final meter in tester.widgetList<Meter>(find.byType(Meter)))
            meter.level,
        ],
        [MeterLevel.offline, MeterLevel.offline, MeterLevel.offline],
      );
    });

    testWidgets('pending: only its owner is asked to pair', (tester) async {
      final own = await card(tester, 'pending', values: {'last_seen_at': null});
      expect(own.subtitle, isNull);
      expect(find.text(Strings.pendingNote), findsOneWidget);
      expect(find.byType(Meter), findsNothing);
    });

    testWidgets('pending: a member waits for the owner', (tester) async {
      await card(
        tester,
        'pending',
        values: {
          'last_seen_at': null,
          // The role alone changes nothing.
          'my_role': 'owner',
          'capabilities': ['server.view'],
        },
      );
      expect(find.text(Strings.pendingMemberNote), findsOneWidget);
      expect(find.text(Strings.pendingNote), findsNothing);
    });

    for (final capabilities in [
      ['server.view'],
      ['server.view', 'server.manage'],
    ]) {
      testWidgets(
        'paired, but the agent did not report: ${capabilities.last}',
        (tester) async {
          await card(
            tester,
            'pending',
            values: {'agent_paired': true, 'capabilities': capabilities},
          );
          expect(find.text('Eşleştirildi. Ajan bağlanıyor…'), findsOneWidget);
        },
      );
    }

    testWidgets('a health of a later version is not guessed', (tester) async {
      final server = await card(tester, 'sleeping');
      expect(server.status.label, '-');
      expect(server.status.kind, StatusKind.neutral);
    });

    for (final (percent, level) in [
      (79.9, MeterLevel.normal),
      (80.0, MeterLevel.warning),
      (90.0, MeterLevel.warning),
      (90.1, MeterLevel.error),
    ]) {
      testWidgets('$percent % is ${level.name}', (tester) async {
        await card(
          tester,
          'ok',
          values: {
            'latest_metrics': {
              'ts': before(tester, Duration.zero),
              'cpu_pct': percent,
              'mem_pct': 10,
              'disk_pct': 10,
              'temp_c': null,
            },
          },
        );
        final bar = find.descendant(
          of: find.byType(Meter).first,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is DecoratedBox &&
                (widget.decoration as BoxDecoration).color ==
                    level.color(
                      tester.element(find.byType(Meter).first).colors,
                    ),
          ),
        );
        expect(bar, findsOneWidget);
      });
    }
  });
}
