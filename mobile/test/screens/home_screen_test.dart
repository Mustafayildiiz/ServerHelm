import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/auth_steps.dart';
import '../support/fake_api.dart';
import '../support/fake_http.dart';
import '../support/server_http.dart';
import '../support/test_app.dart';

void main() {
  /// Text of the health row that starts with [label].
  Finder healthRow(String label) => find.ancestor(
    of: find.descendant(
      of: find.byType(StatusBadge),
      matching: find.text(label),
    ),
    matching: find.byType(TappableSurface),
  );

  Finder countOf(String label, int count) => find.descendant(
    of: healthRow(label).first,
    matching: find.text('$count'),
  );

  Future<TestApp> startWith(WidgetTester tester, ServerHttp http) =>
      TestApp.start(tester, session: TestSession.verified, http: http);

  group('health', () {
    testWidgets('counts every state of the servers', (tester) async {
      await startWith(
        tester,
        ServerHttp(
          servers: [
            serverJson('s1', name: 'Bir'),
            serverJson('s2', name: 'İki'),
            serverJson('s3', name: 'Üç', health: 'warning'),
          ],
        ),
      );
      expect(countOf(Strings.healthOk, 2), findsOneWidget);
      expect(countOf(Strings.healthWarning, 1), findsOneWidget);
      expect(countOf(Strings.healthOffline, 0), findsOneWidget);
      // Only when there is one.
      expect(find.text(Strings.healthPending), findsNothing);
    });

    testWidgets('has a fourth row for servers without an agent', (
      tester,
    ) async {
      await startWith(
        tester,
        ServerHttp(servers: [serverJson('s1', health: 'pending')]),
      );
      expect(countOf(Strings.healthPending, 1), findsOneWidget);
      expect(countOf(Strings.healthOk, 0), findsOneWidget);
    });

    testWidgets('a row opens the list with its filter, again and again', (
      tester,
    ) async {
      final app = await TestApp.start(tester, session: TestSession.verified);
      Future<void> open(String label) async {
        await app.go(AppRoutes.home);
        await tester.tap(healthRow(label).first);
        await app.settle();
        expect(app.path, AppRoutes.servers);
      }

      List<String> shown() => [
        for (final card in tester.widgetList<ServerCard>(
          find.byType(ServerCard),
        ))
          card.name,
      ];

      await open(Strings.healthWarning);
      expect(shown(), ['Atölye Mini PC']);
      await open(Strings.healthOffline);
      expect(shown(), ['Atölye NAS']);

      // The filter was changed on the list in the meantime, and a search is left.
      await app.tap(Strings.all);
      await tester.enterText(find.byType(TextField), 'ev');
      await tester.pump(const Duration(milliseconds: 300));
      await app.settle();
      expect(shown(), ['Ev Sunucusu']);
      await open(Strings.healthOffline);
      expect(shown(), ['Atölye NAS']);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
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
      expect(find.text('AÇIK UYARILAR (5)'), findsOneWidget);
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
      expect(find.text('AÇIK UYARILAR (3)'), findsOneWidget);
      expect(find.byType(AlertRow), findsNWidgets(3));
      expect(find.text(Strings.all), findsNothing);
    });

    testWidgets('say how serious they are, where and since when', (
      tester,
    ) async {
      final app = await TestApp.start(tester, session: TestSession.verified);
      final rows = tester.widgetList<AlertRow>(find.byType(AlertRow)).toList();
      expect(
        [for (final row in rows) (row.kind, row.title, row.subtitle)],
        [
          (StatusKind.warning, 'CPU %92', 'Uyarı · Atölye Mini PC · 5 dk önce'),
          (
            StatusKind.error,
            'Ajan çevrimdışı',
            'Hata · Atölye NAS · 2 sa önce',
          ),
          (StatusKind.error, 'Disk %91', 'Hata · Atölye Mini PC · 6 sa önce'),
        ],
      );
      await app.tap('CPU %92');
      expect(app.path, startsWith('${AppRoutes.alerts}/'));
      await app.back();
      expect(app.path, AppRoutes.home);
    });

    testWidgets('are left out when there are none', (tester) async {
      await startWith(tester, ServerHttp(servers: [serverJson('s1')]));
      expect(find.textContaining('UYARILAR'), findsNothing);
      expect(find.byType(FeedbackState), findsNothing);
    });

    testWidgets('may fail without hiding the servers', (tester) async {
      final http = ServerHttp(servers: servers)
        ..on['GET /alerts'] = (_) => errorAnswer(500, 'internal');
      final app = await startWith(tester, http);
      expect(find.byType(ServerCard), findsNWidgets(2));
      expect(find.text('AÇIK UYARILAR (5)'), findsOneWidget);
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
      expect(find.text('SUNUCU SAĞLIĞI'), findsNothing);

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
