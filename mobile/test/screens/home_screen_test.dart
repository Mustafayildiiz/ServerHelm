import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/app.dart';
import '../support/auth_steps.dart';
import '../support/fake_api.dart';
import '../support/fake_http.dart';
import '../support/server_http.dart';
import '../support/test_app.dart';

void main() {
  Future<TestApp> startWith(WidgetTester tester, ServerHttp http) =>
      TestApp.start(tester, session: TestSession.verified, http: http);

  group('gauges', () {
    Map<String, Object?> load(num cpu) => {
      'latest_metrics': {
        'ts': '2026-12-08T10:15:00Z',
        'cpu_pct': cpu,
        'mem_pct': 61,
        'disk_pct': 72,
        'temp_c': null,
      },
    };

    List<Gauge> gauges(WidgetTester tester) =>
        tester.widgetList<Gauge>(find.byType(Gauge)).toList();

    testWidgets('show the load in the colour of the health', (tester) async {
      await startWith(
        tester,
        ServerHttp(
          servers: [
            serverJson('s1', name: 'Bir', values: load(92)),
            serverJson('s2', name: 'İki', health: 'warning', values: load(34)),
            serverJson('s3', name: 'Üç', health: 'offline', values: load(12)),
            serverJson('s4', name: 'Dört', health: 'pending'),
            serverJson(
              's5',
              name: 'Beş',
              values: const {'latest_metrics': null},
            ),
          ],
        ),
      );
      // In the order of the list. The last known load of a server that is offline is
      // not shown.
      expect(
        [
          for (final gauge in gauges(tester))
            (gauge.name, gauge.value, gauge.percent, gauge.status.kind),
        ],
        [
          ('Bir', '%92', 92, StatusKind.success),
          ('İki', '%34', 34, StatusKind.warning),
          ('Üç', 'Yok', null, StatusKind.neutral),
          ('Dört', 'Yok', null, StatusKind.neutral),
          ('Beş', '-', null, StatusKind.success),
        ],
      );
      expect(
        [for (final gauge in gauges(tester)) gauge.semanticLabel],
        [
          'Bir, Çevrimiçi, işlemci yüzde 92',
          'İki, Uyarı, işlemci yüzde 34',
          'Üç, Çevrimdışı',
          'Dört, Eşleşme bekliyor',
          'Beş, Çevrimiçi',
        ],
      );
      expect(find.text(Strings.gaugeNote), findsOneWidget);
    });

    testWidgets('are read as one sentence and open the server', (tester) async {
      final semantics = tester.ensureSemantics();
      final app = await TestApp.start(tester, session: TestSession.verified);
      final gauge = find.bySemanticsLabel(
        RegExp('^Ev Sunucusu, Çevrimiçi, işlemci yüzde'),
      );
      expect(
        tester.getSemantics(gauge),
        isSemantics(isButton: true, hasTapAction: true),
      );
      await tester.tap(gauge);
      await app.settle();
      expect(app.path, AppRoutes.server(homeServer));
      semantics.dispose();
    });

    testWidgets('share the width up to three, then scroll', (tester) async {
      final http = ServerHttp();
      for (final (count, scrolls) in [
        (1, false),
        (2, false),
        (3, false),
        (4, true),
      ]) {
        http.servers = [
          for (var i = 1; i <= count; i++) serverJson('s$i', name: 'S$i'),
        ];
        await startWith(tester, http);
        final card = tester.getRect(find.byType(GaugeCard));
        final rects = [
          for (var i = 0; i < count; i++)
            tester.getRect(find.byType(Gauge).at(i)),
        ];
        expect(
          find.descendant(
            of: find.byType(GaugeCard),
            matching: find.byType(Scrollable),
          ),
          scrolls ? findsOneWidget : findsNothing,
        );
        if (scrolls) {
          expect(rects[1].left - rects[0].right, 12);
          // The next one peeks in.
          expect(rects[2].right, greaterThan(card.right));
          expect(rects[2].left, lessThan(card.right - 16));
        } else {
          expect(
            rects.first.left - card.left,
            moreOrLessEquals(card.right - rects.last.right),
          );
        }
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('have their note in the header row in landscape', (
      tester,
    ) async {
      await startWith(tester, ServerHttp(servers: [serverJson('s1')]));
      setScreen(tester, landscape);
      await tester.pumpAndSettle();
      expect(tester.getRect(find.text(Strings.gaugeNote)).bottom, lessThan(56));
      // Too narrow for the whole sentence.
      setScreen(tester, const Size(500, 360));
      await tester.pumpAndSettle();
      expect(find.text(Strings.gaugeNote), findsNothing);
    });
  });

  group('server cards', () {
    testWidgets('leave the load to the gauges', (tester) async {
      await TestApp.start(tester, session: TestSession.verified);
      for (final card in tester.widgetList<ServerCard>(
        find.byType(ServerCard, skipOffstage: false),
      )) {
        expect(
          [for (final (label, _) in card.meters) label],
          [Strings.ram, Strings.disk],
        );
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
      // On the gauge and on the card.
      expect(find.text('Salon', skipOffstage: false), findsNWidgets(2));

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

    testWidgets('are the three newest, with the number of all', (tester) async {
      final http = ServerHttp(
        servers: servers,
        alerts: [
          for (var i = 1; i <= 5; i++) alertJson('a$i', title: 'Uyarı $i'),
        ],
      );
      final app = await startWith(tester, http);
      final request = http.requests.firstWhere(
        (request) => request.call == 'GET /alerts',
      );
      expect(request.uri.queryParameters, {
        'status': 'open,acknowledged',
        'limit': '3',
      });
      expect(find.text('5 açık uyarı'), findsOneWidget);
      // In the order of the backend: newest first.
      expect(
        [
          for (final row in tester.widgetList<AlertRow>(find.byType(AlertRow)))
            row.title,
        ],
        ['Uyarı 1', 'Uyarı 2', 'Uyarı 3'],
      );

      await app.tap(Strings.all);
      expect(app.path, AppRoutes.alerts);
    });

    testWidgets('need no "Tümü" when all of them are visible', (tester) async {
      await TestApp.start(tester, session: TestSession.verified);
      expect(find.text('3 açık uyarı'), findsOneWidget);
      expect(find.byType(AlertRow), findsNWidgets(3));
      expect(find.text(Strings.all), findsNothing);
    });

    testWidgets('say how serious they are, where and since when', (
      tester,
    ) async {
      final app = await TestApp.start(tester, session: TestSession.verified);
      final rows = tester.widgetList<AlertRow>(find.byType(AlertRow)).toList();
      expect(
        [
          for (final row in rows)
            (row.kind, row.severity, row.title, row.subtitle),
        ],
        [
          (StatusKind.warning, 'Uyarı', 'CPU %92', 'Atölye Mini PC, 5 dk önce'),
          (
            StatusKind.error,
            'Hata',
            'Ajan çevrimdışı',
            'Atölye NAS, 2 sa önce',
          ),
          (StatusKind.error, 'Hata', 'Disk %91', 'Atölye Mini PC, 6 sa önce'),
        ],
      );
      await app.tap('CPU %92');
      expect(app.path, startsWith('${AppRoutes.alerts}/'));
      await app.back();
      expect(app.path, AppRoutes.home);
    });

    testWidgets('are left out when there are none', (tester) async {
      await startWith(tester, ServerHttp(servers: [serverJson('s1')]));
      expect(find.textContaining('açık uyarı'), findsNothing);
      expect(find.byType(FeedbackState), findsNothing);
    });

    testWidgets('may fail without hiding the servers', (tester) async {
      final http = ServerHttp(servers: servers)
        ..on['GET /alerts'] = (_) => errorAnswer(500, 'internal');
      final app = await startWith(tester, http);
      expect(find.byType(ServerCard), findsNWidgets(2));
      expect(find.text('5 açık uyarı'), findsOneWidget);
      expect(find.text(Strings.alertsFailed), findsOneWidget);

      http.on.clear();
      http.alerts = [alertJson('a1')];
      await app.tap(Strings.retry);
      expect(find.text('CPU %92'), findsOneWidget);
    });
  });

  group('states', () {
    testWidgets('empty offers to add a server', (tester) async {
      final app = await startWith(tester, ServerHttp());
      expect(find.text(Strings.noServers), findsOneWidget);
      expect(find.text(Strings.noServersText), findsOneWidget);
      expect(find.byType(GaugeCard), findsNothing);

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
