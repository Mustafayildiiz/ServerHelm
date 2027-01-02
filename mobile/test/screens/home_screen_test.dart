import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/api_docs.dart';
import '../support/app.dart';
import '../support/auth_steps.dart';
import '../support/fake_api.dart';
import '../support/fake_http.dart';
import '../support/server_http.dart';
import '../support/test_app.dart';

void main() {
  Future<TestApp> startWith(WidgetTester tester, ServerHttp http) =>
      TestApp.start(tester, session: TestSession.verified, http: http);

  /// The cards in the order of the row, also those that are not visible.
  List<ServerCard> cards(WidgetTester tester) => tester
      .widgetList<ServerCard>(find.byType(ServerCard, skipOffstage: false))
      .toList();

  Rect rectOf(WidgetTester tester, String name) => tester.getRect(
    find.ancestor(of: find.text(name), matching: find.byType(ServerCard)),
  );

  group('server cards', () {
    Map<String, Object?> values(
      num cpu, {
      num? temperature,
      int alerts = 0,
      List<String> capabilities = const ['server.view', 'service.view'],
      Map<String, Object?>? system,
    }) => {
      'latest_metrics': {
        'ts': '2026-12-08T10:15:00Z',
        'cpu_pct': cpu,
        'mem_pct': 85,
        'disk_pct': 72,
        'temp_c': temperature,
      },
      'open_alert_count': alerts,
      'capabilities': capabilities,
      'booted_at': null,
      'last_seen_at': null,
      'system': ?system,
    };

    final servers = [
      serverJson(
        's1',
        name: 'Bir',
        values: values(92, temperature: 54.4, alerts: 2),
      ),
      serverJson(
        's2',
        name: 'İki',
        health: 'warning',
        values: values(34, capabilities: ['server.view']),
      ),
      serverJson('s3', name: 'Üç', health: 'offline', values: values(95)),
      serverJson(
        's4',
        name: 'Dört',
        health: 'pending',
        values: values(10, temperature: 50, alerts: 1),
      ),
      serverJson(
        's5',
        name: 'Beş',
        values: {...values(1), 'latest_metrics': null},
      ),
    ];

    testWidgets(
      'show the values of one server each, in the order of the list',
      (tester) async {
        await startWith(tester, ServerHttp(servers: servers));
        expect(
          [
            for (final card in cards(tester))
              (card.name, card.status.kind, card.isOffline),
          ],
          [
            ('Bir', StatusKind.success, false),
            ('İki', StatusKind.warning, false),
            ('Üç', StatusKind.neutral, true),
            ('Dört', StatusKind.neutral, false),
            ('Beş', StatusKind.success, false),
          ],
        );
        expect(
          [
            for (final gauge in tester.widgetList<Gauge>(
              find.byType(Gauge, skipOffstage: false),
            ))
              (gauge.label, gauge.percent, gauge.level),
          ],
          [
            for (final (cpu, level) in [
              (92.0, null),
              (34.0, null),
              (95.0, MeterLevel.offline),
            ]) ...[
              ('CPU', cpu, level),
              ('RAM', 85.0, level),
              ('Disk', 72.0, level),
            ],
            // None for "Dört", which is not paired.
            ('CPU', null, null),
            ('RAM', null, null),
            ('Disk', null, null),
          ],
        );
        // Only what is known, allowed and worth a word.
        expect(
          [for (final card in cards(tester)) card.details],
          [
            [('Sıcaklık', '54 °C'), (null, '2 açık uyarı')],
            for (var i = 0; i < 4; i++) <Object>[],
          ],
        );
        // No second list of the same servers.
        expect(
          find.descendant(
            of: find.byType(AppPageColumns),
            matching: find.text(Strings.navServers),
          ),
          findsNothing,
        );
      },
    );

    testWidgets('show ping, and the battery only while it is in use', (
      tester,
    ) async {
      Map<String, Object?> system({required bool onBattery}) => {
        ...documentedExample('ServerSystem'),
        'power': {
          'on_battery': onBattery,
          'battery_pct': 64,
          'battery_health_pct': null,
        },
      };
      await TestApp.start(
        tester,
        session: TestSession.verified,
        http: ServerHttp(
          servers: [
            for (final (id, health, onBattery) in [
              ('s1', 'ok', false),
              ('s2', 'ok', true),
              ('s3', 'offline', true),
            ])
              serverJson(
                id,
                health: health,
                values: values(
                  10,
                  temperature: 63,
                  system: system(onBattery: onBattery),
                ),
              ),
          ],
        ),
      );
      expect(
        [for (final card in cards(tester)) card.details],
        [
          [('Sıcaklık', '63 °C'), ('Ping', '42 ms')],
          [('Sıcaklık', '63 °C'), ('Ping', '42 ms'), (null, 'Pilde, %64')],
          [('Sıcaklık', '63 °C')],
        ],
      );
    });

    testWidgets('are read as one sentence and open the server', (tester) async {
      final semantics = tester.ensureSemantics();
      final app = await startWith(tester, ServerHttp(servers: servers));
      for (final sentence in [
        'Bir, Çevrimiçi, CPU yüzde 92, RAM yüzde 85, Disk yüzde 72, '
            'Sıcaklık 54 °C, 2 açık uyarı',
        'İki, Uyarı, CPU yüzde 34, RAM yüzde 85, Disk yüzde 72',
        'Üç, Çevrimdışı, CPU yüzde 95, RAM yüzde 85, Disk yüzde 72',
        'Dört, Eşleşme bekliyor, ${Strings.pendingMemberNote}',
        'Beş, Çevrimiçi, CPU bilinmiyor, RAM bilinmiyor, Disk bilinmiyor',
      ]) {
        expect(
          find.bySemanticsLabel(sentence, skipOffstage: false),
          findsOneWidget,
          reason: sentence,
        );
      }
      final card = find.bySemanticsLabel(RegExp('^Bir, Çevrimiçi'));
      expect(
        tester.getSemantics(card),
        isSemantics(isButton: true, hasTapAction: true),
      );
      await tester.tap(card);
      await app.settle();
      expect(app.path, AppRoutes.server('s1'));
      semantics.dispose();
    });

    testWidgets('a pending or offline one is as high as a full one', (
      tester,
    ) async {
      await startWith(tester, ServerHttp(servers: servers));
      final heights = {
        for (final card
            in find.byType(ServerCard, skipOffstage: false).evaluate())
          card.size!.height,
      };
      expect(heights, hasLength(1));
    });

    testWidgets('one fills the width, of two the second peeks in', (
      tester,
    ) async {
      final http = ServerHttp(servers: servers.take(1).toList());
      await startWith(tester, http);
      expect(rectOf(tester, 'Bir').left, 16);
      expect(rectOf(tester, 'Bir').right, 344);
      await tester.pumpWidget(const SizedBox());

      http.servers = servers.take(2).toList();
      final app = await startWith(tester, http);
      expect(rectOf(tester, 'Bir').left, 16);
      expect(rectOf(tester, 'İki').left, 360 - 24);
      await app.swipeCards();
      expect(rectOf(tester, 'İki').right, 344);
    });

    testWidgets(
      'landscape: in the first column, or alone over the whole width',
      (tester) async {
        final http = ServerHttp(servers: servers, alerts: [alertJson('a1')]);
        await startWith(tester, http);
        setScreen(tester, landscape);
        await tester.pumpAndSettle();
        expect(rectOf(tester, 'Bir').left, 100);
        expect(rectOf(tester, 'Bir').right, 434);
        expect(tester.getRect(find.byType(AlertRow)).left, 450);
        await tester.pumpWidget(const SizedBox());

        // Without alerts the sections are in the second column.
        http.servers = [
          for (final server in [servers[3], servers[0]])
            {...server, 'open_alert_count': 0},
        ];
        final app = await startWith(tester, http);
        setScreen(tester, landscape);
        await tester.pumpAndSettle();
        // A pending server has none.
        expect(find.byType(AlertRow), findsNothing);
        expect(rectOf(tester, 'Dört').left, 100);
        expect(rectOf(tester, 'Bir').left, 800 - 24);
        await app.swipeCards();
        expect(rectOf(tester, 'Bir').left, 100);
        expect(rectOf(tester, 'Bir').right, 434);
      },
    );

    testWidgets('landscape: a whole card is visible without scrolling', (
      tester,
    ) async {
      final app = await TestApp.start(
        tester,
        session: TestSession.verified,
        size: landscape,
      );
      // The one that is offline has the most text.
      await app.swipeCards(times: 2);
      final card = rectOf(tester, 'Atölye NAS');
      expect(card.top, greaterThanOrEqualTo(56));
      expect(card.bottom, lessThanOrEqualTo(360 - 16));
      expect(
        tester.getRect(find.byType(CardCarousel)).bottom,
        lessThanOrEqualTo(360),
      );
    });

    testWidgets('turning the phone keeps the shown server', (tester) async {
      final app = await TestApp.start(tester, session: TestSession.verified);
      await app.swipeCards();
      expect(rectOf(tester, 'Atölye Mini PC').left, 16);
      for (final (size, left) in [(landscape, 100.0), (portrait, 16.0)]) {
        setScreen(tester, size);
        await tester.pump();
        expect(rectOf(tester, 'Atölye Mini PC').left, left);
      }
    });

    testWidgets('swiping works on a page that can be pulled and scrolled', (
      tester,
    ) async {
      final http = ServerHttp(
        servers: servers,
        alerts: [for (var i = 1; i <= 3; i++) alertJson('a$i')],
      );
      final app = await startWith(tester, http);
      setScreen(tester, const Size(360, 500));
      await tester.pumpAndSettle();
      final top = rectOf(tester, 'Bir').top;
      await app.swipeCards();
      expect(rectOf(tester, 'İki').topLeft, Offset(16, top));
      expect(http.count('GET /servers'), 1);

      // Up and down on a card moves the page and not the row.
      await tester.drag(find.text('İki'), const Offset(0, -80));
      await tester.pumpAndSettle();
      expect(rectOf(tester, 'İki').top, lessThan(top));
      expect(rectOf(tester, 'İki').left, 16);
      await tester.drag(find.text('İki'), const Offset(0, 80));
      await tester.pumpAndSettle();

      await tester.fling(find.text('İki'), const Offset(0, 300), 1000);
      await app.settle();
      expect(http.count('GET /servers'), 2);
      expect(rectOf(tester, 'İki').topLeft, Offset(16, top));
    });

    testWidgets('a refresh keeps the row where it is', (tester) async {
      final http = ServerHttp(servers: servers);
      final app = await startWith(tester, http);
      await app.swipeCards();
      expect(rectOf(tester, 'İki').left, 16);
      for (final next in [
        servers,
        [servers[2], servers[0], servers[1], servers[3]],
        [servers[1], servers[2]],
      ]) {
        http.servers = next;
        await tester.pump(const Duration(seconds: 30));
        await app.settle();
        expect(cards(tester), hasLength(next.length));
        expect(rectOf(tester, 'İki').left, 16);
      }
    });

    testWidgets('can be edited here, and the screen stays', (tester) async {
      final app = await TestApp.start(tester, session: TestSession.verified);
      Future<void> edit(String name) async {
        final pencil = find.bySemanticsLabel(Strings.editServerNamed(name));
        await tester.ensureVisible(pencil);
        await tester.tap(pencil);
        await app.settle();
      }

      await edit('Ev Sunucusu');
      expect(find.byType(GlassSheet), findsOneWidget);
      await app.enter(Strings.serverName, 'Salon');
      await app.tap(Strings.save);
      expect(app.path, AppRoutes.home);
      expect(find.text(Strings.serverUpdated), findsOneWidget);
      expect(find.text('Salon'), findsOneWidget);

      await edit('Salon');
      await app.tap(Strings.revokeAgent);
      await app.tap(Strings.revoke);
      expect(app.path, AppRoutes.home);
      expect(find.text(Strings.agentRevoked), findsOneWidget);

      await edit('Salon');
      await app.tap(Strings.deleteServer);
      await app.enter(Strings.serverName, 'Salon');
      await app.tap(Strings.delete);
      expect(app.path, AppRoutes.home);
      expect(find.text(Strings.serverDeleted), findsOneWidget);
      expect(find.text('Salon', skipOffstage: false), findsNothing);
    });

    testWidgets('have no pencil without the permission', (tester) async {
      await TestApp.start(
        tester,
        session: TestSession.verified,
        userId: operatorId,
      );
      expect(find.byType(ServerCard, skipOffstage: false), findsWidgets);
      expect(find.byIcon(AppIcons.pencil, skipOffstage: false), findsNothing);
    });
  });

  group('open alerts', () {
    final servers = [
      serverJson('s1', health: 'warning', values: {'open_alert_count': 3}),
      serverJson('s2', name: 'Atölye', values: {'open_alert_count': 2}),
    ];

    testWidgets('are one row with the newest and the most serious', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final http = ServerHttp(
        servers: servers,
        alerts: [
          for (var i = 1; i <= 5; i++)
            alertJson(
              'a$i',
              title: 'Uyarı $i',
              // The oldest one.
              values: {'severity': i == 5 ? 'critical' : 'warning'},
            ),
        ],
      );
      final app = await startWith(tester, http);
      final request = http.requests.firstWhere(
        (request) => request.call == 'GET /alerts',
      );
      expect(request.uri.queryParameters, {'status': 'open,acknowledged'});
      final row = tester.widget<AlertRow>(find.byType(AlertRow));
      expect(
        (row.kind, row.severity, row.title, row.subtitle),
        (
          StatusKind.error,
          Strings.severityCritical,
          '5 açık uyarı',
          'Son: Uyarı 1, Ev Sunucusu',
        ),
      );
      // Above the cards: they are about all of them.
      expect(
        tester.getRect(find.byType(AlertRow)).bottom,
        lessThan(tester.getRect(find.byType(CardCarousel)).top),
      );
      await app.tap('5 açık uyarı');
      expect(app.path, AppRoutes.alerts);
      semantics.dispose();
    });

    testWidgets('the only one is shown itself and opens', (tester) async {
      final app = await startWith(
        tester,
        ServerHttp(
          servers: [
            serverJson('s1', values: {'open_alert_count': 1}),
          ],
          alerts: [
            alertJson(
              'a1',
              values: {
                'opened_at': tester.binding.clock
                    .now()
                    .subtract(const Duration(minutes: 5))
                    .toUtc()
                    .toIso8601String(),
              },
            ),
          ],
        ),
      );
      final row = tester.widget<AlertRow>(find.byType(AlertRow));
      expect(
        (row.kind, row.title, row.subtitle),
        (StatusKind.warning, 'CPU %92', 'Ev Sunucusu, 5 dk önce'),
      );
      await app.tap('CPU %92');
      expect(app.path, AppRoutes.alert('a1'));
      await app.back();
      expect(app.path, AppRoutes.home);
    });

    testWidgets('are left out when there are none', (tester) async {
      await startWith(tester, ServerHttp(servers: [serverJson('s1')]));
      expect(find.textContaining('açık uyarı'), findsNothing);
      expect(find.byType(AlertRow), findsNothing);
    });

    testWidgets('may fail without hiding the servers', (tester) async {
      final http = ServerHttp(servers: servers)
        ..on['GET /alerts'] = (_) => errorAnswer(500, 'internal');
      final app = await startWith(tester, http);
      expect(find.byType(ServerCard), findsNWidgets(2));
      expect(find.text(Strings.alertsFailed), findsOneWidget);

      http.on.clear();
      http.alerts = [alertJson('a1')];
      await app.tap(Strings.retry);
      expect(find.text('5 açık uyarı'), findsOneWidget);
    });
  });

  group('states', () {
    testWidgets('empty offers to add a server', (tester) async {
      final app = await startWith(tester, ServerHttp());
      expect(find.text(Strings.noServers), findsOneWidget);
      expect(find.text(Strings.noServersText), findsOneWidget);
      expect(find.byType(CardCarousel), findsNothing);

      await app.tap(Strings.titleAddServer);
      expect(app.path, AppRoutes.addServer);
      await app.back();
      expect(app.path, AppRoutes.home);
    });

    testWidgets('loading, then an error with another try', (tester) async {
      final answer = Completer<void>();
      final http = ServerHttp(servers: [serverJson('s1')])
        ..on['GET /servers'] = (request) async {
          await answer.future;
          return noConnection(request);
        };
      final app = await startWith(tester, http);
      expect(find.text(Strings.loading), findsOneWidget);
      expect(find.text(Strings.navHome), findsWidgets);

      answer.complete();
      await app.settle();
      expect(find.text(Strings.serversFailed), findsOneWidget);
      expect(find.text(Strings.errorNetwork), findsOneWidget);

      http.on.clear();
      await app.tap(Strings.retry);
      expect(find.byType(ServerCard), findsOneWidget);
    });
  });

  group('refresh', () {
    testWidgets('every 30 seconds, not while another page covers it', (
      tester,
    ) async {
      final http = ServerHttp(servers: [serverJson('s1')]);
      final app = await startWith(tester, http);
      int loads() => http.count('GET /servers');
      expect(loads(), 1);
      expect(http.count('GET /alerts'), 1);
      expect(http.count('GET /notifications'), 1);

      await tester.pump(const Duration(seconds: 30));
      await app.settle();
      expect(loads(), 2);
      expect(http.count('GET /alerts'), 2);
      expect(http.count('GET /notifications'), 2);

      await app.push(AppRoutes.metrics('s1'));
      await tester.pump(const Duration(minutes: 2));
      expect(loads(), 2);

      // Made up for when it is visible again.
      await app.back();
      expect(loads(), 3);
    });

    testWidgets('keeps the data when it fails', (tester) async {
      final http = ServerHttp(servers: [serverJson('s1')]);
      final app = await startWith(tester, http);
      http.on['GET /servers'] = noConnection;
      await tester.pump(const Duration(seconds: 30));
      await app.settle();
      expect(http.count('GET /servers'), 2);
      expect(find.byType(ServerCard), findsOneWidget);
      expect(find.text(Strings.errorNetwork), findsNothing);
    });
  });

  group('top bar', () {
    testWidgets('shows a dot for unread notifications', (tester) async {
      final http = ServerHttp(servers: [serverJson('s1')]);
      final app = await startWith(tester, http);
      expect(find.bySemanticsLabel(Strings.notifications), findsOneWidget);

      http.unread = 2;
      await tester.pump(const Duration(seconds: 30));
      await app.settle();
      await tester.tap(find.bySemanticsLabel(Strings.notificationsUnread));
      await app.settle();
      expect(app.path, AppRoutes.alerts);
    });

    for (final from in [AppRoutes.home, AppRoutes.servers, AppRoutes.alerts]) {
      testWidgets('the search from $from opens the list ready to type', (
        tester,
      ) async {
        final app = await TestApp.start(tester, session: TestSession.verified);
        for (var i = 0; i < 2; i++) {
          await app.go(from);
          await tester.tap(find.bySemanticsLabel(Strings.search).last);
          await app.settle();
          expect(app.path, AppRoutes.servers);
          final field = tester.widget<TextField>(find.byType(TextField));
          expect(field.focusNode!.hasFocus, isTrue);
          expect(tester.testTextInput.isVisible, isTrue);

          // The system's back button closes the keyboard but keeps the focus.
          tester.testTextInput.hide();
        }
      });
    }
  });

  testWidgets('a server opens and back returns here', (tester) async {
    final app = await TestApp.start(tester, session: TestSession.verified);
    await app.tap('Atölye Mini PC');
    expect(app.path, AppRoutes.server(workshopServer));
    await app.back();
    expect(app.path, AppRoutes.home);
  });
}
