import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/alert_scenes.dart';
import '../support/app.dart';
import '../support/auth_steps.dart';
import '../support/fake_api.dart';
import '../support/fake_http.dart';
import '../support/marks.dart';
import '../support/server_http.dart';
import '../support/sharing_scenes.dart';
import '../support/test_app.dart';

/// 11. Alerts and notifications.
void main() {
  Finder button(String label) => find.widgetWithText(AppButton, label);
  Finder alert(String title) => find.widgetWithText(AlertRow, title);

  Future<(TestApp, ServerHttp)> openAlerts(
    WidgetTester tester, {
    List<Map<String, Object?>> alerts = const [],
    ServerHttp? http,
    Size size = portrait,
  }) async {
    http ??= ServerHttp(servers: [serverJson('s1')], alerts: alerts);
    return (await openWith(tester, size, http, AppRoutes.alerts), http);
  }

  Future<(TestApp, ServerHttp)> openNotifications(
    WidgetTester tester,
    List<Map<String, Object?>> notifications, {
    int unread = 0,
  }) async {
    final http = ServerHttp(
      servers: [serverJson('s1')],
      alerts: [alertJson('a1')],
    );
    http
      ..notifications = notifications
      ..unread = unread;
    final (app, _) = await openAlerts(tester, http: http);
    await app.openNotifications();
    return (app, http);
  }

  Future<void> scrollToEnd(TestApp app) async {
    final list = find
        .descendant(
          of: find.byType(AppPageList).last,
          matching: find.byType(Scrollable),
        )
        .first;
    for (var i = 0; i < 40; i++) {
      final position = app.tester.state<ScrollableState>(list).position;
      if (position.pixels >= position.maxScrollExtent) break;
      position.jumpTo(position.maxScrollExtent);
      await app.settle();
    }
  }

  group('actions', () {
    testWidgets('a viewer sees every alert and no button', (tester) async {
      final app = await openAs(
        tester,
        portrait,
        AppRoutes.alerts,
        userId: viewerId,
      );
      for (final filter in [
        Strings.filterOpen,
        Strings.filterAcknowledged,
        Strings.filterResolved,
      ]) {
        await app.tapChip(filter);
        expect(find.byType(AlertRow), findsWidgets, reason: filter);
        expect(button(Strings.acknowledge), findsNothing, reason: filter);
        expect(button(Strings.resolve), findsNothing, reason: filter);
      }
    });

    testWidgets('the buttons follow the status', (tester) async {
      final app = await openAs(
        tester,
        portrait,
        AppRoutes.alerts,
        userId: operatorId,
      );
      expect(button(Strings.acknowledge), findsWidgets);
      expect(button(Strings.resolve), findsWidgets);

      await app.tapChip(Strings.filterAcknowledged);
      expect(button(Strings.acknowledge), findsNothing);
      expect(button(Strings.resolve), findsOneWidget);

      // The permission stays, but nothing is left to do.
      await app.tapChip(Strings.filterResolved);
      expect(find.byType(AlertRow), findsWidgets);
      expect(button(Strings.resolve), findsNothing);
    });

    testWidgets('an acknowledged alert moves to the next filter', (
      tester,
    ) async {
      final app = await openAs(tester, portrait, AppRoutes.alerts);
      await app.tapCentered(
        find.descendant(
          of: alert('CPU %92'),
          matching: button(Strings.acknowledge),
        ),
      );
      expect(find.text(Strings.alertAcknowledged), findsOneWidget);
      expect(alert('CPU %92'), findsNothing);
      expect(alert('Ajan çevrimdışı'), findsOneWidget);

      await app.tapChip(Strings.filterAcknowledged);
      expect(alert('CPU %92'), findsOneWidget);
      await app.tapCentered(
        find.descendant(
          of: alert('CPU %92'),
          matching: button(Strings.resolve),
        ),
      );
      expect(find.text(Strings.alertResolvedNow), findsOneWidget);
      await app.tapChip(Strings.filterResolved);
      expect(alert('CPU %92'), findsOneWidget);
    });

    testWidgets('only the tapped button is busy, and nothing is sent twice', (
      tester,
    ) async {
      final (app, http) = await openAlerts(
        tester,
        alerts: [
          alertJson('a1'),
          alertJson('a2', title: 'RAM %88'),
        ],
      );
      final answer = Completer<ResponseBody>();
      http.on['POST /alerts/a1/ack'] = (_) => answer.future;
      final first = find.descendant(
        of: alert('CPU %92'),
        matching: button(Strings.acknowledge),
      );
      const moment = Duration(milliseconds: 100);
      await tester.tap(first);
      await tester.pump(moment);
      await tester.tap(first, warnIfMissed: false);
      await tester.pump(moment);
      expect(http.count('POST /alerts/a1/ack'), 1);
      expect(tester.widget<AppButton>(first).busy, isTrue);
      final resolve = tester.widget<AppButton>(
        find.descendant(
          of: alert('CPU %92'),
          matching: button(Strings.resolve),
        ),
      );
      expect((resolve.busy, resolve.onPressed), (false, null));
      final other = tester.widget<AppButton>(
        find.descendant(
          of: alert('RAM %88'),
          matching: button(Strings.acknowledge),
        ),
      );
      expect(other.onPressed, isNotNull);

      answer.complete(
        jsonAnswer(200, alertJson('a1', values: {'status': 'acknowledged'})),
      );
      await app.settle();
      expect(alert('CPU %92'), findsNothing);
    });

    testWidgets('an alert that is resolved already says so and goes', (
      tester,
    ) async {
      final (app, http) = await openAlerts(tester, alerts: [alertJson('a1')]);
      http.on['POST /alerts/a1/ack'] = (_) {
        http.alerts = [
          alertJson('a1', values: {'status': 'resolved'}),
        ];
        return errorAnswer(
          409,
          'alert_already_resolved',
          message: 'Bu uyarı zaten çözülmüş.',
        );
      };
      await app.tapButton(Strings.acknowledge);
      expect(find.text('Bu uyarı zaten çözülmüş.'), findsOneWidget);
      expect(alert('CPU %92'), findsNothing);
      expect(find.text(Strings.noOpenAlerts), findsOneWidget);
    });

    testWidgets('without a connection the alert stays', (tester) async {
      final (app, http) = await openAlerts(tester, alerts: [alertJson('a1')]);
      http.on['POST /alerts/a1/resolve'] = noConnection;
      await app.tapButton(Strings.resolve);
      expect(find.text(Strings.errorNetwork), findsOneWidget);
      expect(alert('CPU %92'), findsOneWidget);
      http.on.clear();
      expect(
        tester.widget<AppButton>(button(Strings.resolve)).onPressed,
        isNotNull,
      );
    });
  });

  group('the list', () {
    testWidgets('asks for one status at a time', (tester) async {
      final (app, http) = await openAlerts(tester);
      List<String?> asked() => [
        for (final request in http.requests)
          if (request.call == 'GET /alerts')
            request.uri.queryParameters['status'],
      ];
      expect(asked().last, 'open');
      expect(find.text(Strings.noOpenAlerts), findsOneWidget);
      expect(find.text(Strings.noOpenAlertsText), findsOneWidget);
      await app.tapChip(Strings.filterAcknowledged);
      expect(asked().last, 'acknowledged');
      expect(find.text(Strings.noAcknowledgedAlerts), findsOneWidget);
      await app.tapChip(Strings.filterResolved);
      expect(asked().last, 'resolved');
      expect(find.text(Strings.noResolvedAlerts), findsOneWidget);
    });

    testWidgets('loads the next page at the end, and says when it cannot', (
      tester,
    ) async {
      final http = ServerHttp(
        servers: [serverJson('s1')],
        alerts: [
          for (var i = 0; i < 25; i++) alertJson('a$i', title: 'Uyarı $i'),
        ],
      )..pageSize = 10;
      final (app, _) = await openAlerts(tester, http: http);
      Iterable<String?> cursors() => http.requests
          .where((it) => it.call == 'GET /alerts')
          .map((it) => it.uri.queryParameters['cursor'])
          .where((it) => it != null);
      expect(cursors(), isEmpty);

      http.on['GET /alerts'] = noConnection;
      await scrollToEnd(app);
      expect(find.text(Strings.alertsFailed), findsOneWidget);
      expect(cursors(), ['10']);

      http.on.clear();
      await app.tap(Strings.retry);
      await scrollToEnd(app);
      expect(cursors(), ['10', '10', '20']);
      expect(alert('Uyarı 24'), findsOneWidget);
    });

    testWidgets('refreshes by itself without losing the loaded pages', (
      tester,
    ) async {
      final http = ServerHttp(
        servers: [serverJson('s1')],
        alerts: [
          for (var i = 0; i < 15; i++) alertJson('a$i', title: 'Uyarı $i'),
        ],
      )..pageSize = 10;
      final (app, _) = await openAlerts(tester, http: http);
      await scrollToEnd(app);
      expect(alert('Uyarı 14'), findsOneWidget);

      http.alerts = [alertJson('new', title: 'Yeni'), ...http.alerts];
      await tester.pump(const Duration(seconds: 31));
      await app.settle();
      await scrollToEnd(app);
      expect(alert('Uyarı 14'), findsOneWidget);
      await tester.drag(find.byType(AppPageList).last, const Offset(0, 6000));
      await app.settle();
      expect(alert('Yeni'), findsOneWidget);
    });

    testWidgets('an error has another try', (tester) async {
      final http = ServerHttp(
        servers: [serverJson('s1')],
        alerts: [alertJson('a1')],
      )..on['GET /alerts'] = noConnection;
      final (app, _) = await openAlerts(tester, http: http);
      expect(find.text(Strings.alertsFailed), findsOneWidget);
      expect(find.text(Strings.errorNetwork), findsOneWidget);
      http.on.clear();
      await app.tap(Strings.retry);
      expect(alert('CPU %92'), findsOneWidget);
    });

    testWidgets('an alert opens its detail', (tester) async {
      final app = await openAs(tester, portrait, AppRoutes.alerts);
      await app.tapCentered(find.text('CPU %92'));
      expect(app.path, AppRoutes.alert(cpuAlert));
      await app.back();
      expect(app.path, AppRoutes.alerts);
    });

    for (final size in [portrait, landscape]) {
      testWidgets('only who manages rules can open them, $size', (
        tester,
      ) async {
        final app = await openAs(tester, size, AppRoutes.alerts);
        await app.tapCentered(find.text(Strings.titleAlertRules));
        expect(app.path, AppRoutes.alertRules);

        await app.signOut();
        await app.signIn(id: operatorId);
        await app.go(AppRoutes.alerts);
        expect(find.byType(AlertRow), findsWidgets);
        expect(find.text(Strings.titleAlertRules), findsNothing);
      });
    }
  });

  group('notifications', () {
    testWidgets('one is read and opens its alert', (tester) async {
      final (app, http) = await openNotifications(tester, [
        notificationJson('n1'),
        notificationJson('n2', title: 'RAM %88'),
      ], unread: 2);
      expect(find.text(Strings.notificationsWith(2)), findsOneWidget);
      http.on['POST /notifications/n1/read'] = (_) => jsonAnswer(204, null);
      await app.tapCentered(find.text('CPU %92'));
      expect(app.path, AppRoutes.alert('a1'));
      expect(http.count('POST /notifications/n1/read'), 1);

      http
        ..unread = 1
        ..notifications = [
          notificationJson('n1', values: {'read_at': '2026-01-31T14:32:00Z'}),
          notificationJson('n2', title: 'RAM %88'),
        ];
      await app.back();
      expect(find.text(Strings.notificationsWith(1)), findsOneWidget);
      NotificationRow row(String title) =>
          tester.widget(find.widgetWithText(NotificationRow, title));
      expect(row('CPU %92').isUnread, isFalse);
      expect(row('RAM %88').isUnread, isTrue);

      // It is not reported twice.
      await app.tapCentered(find.text('CPU %92'));
      expect(app.path, AppRoutes.alert('a1'));
      expect(http.count('POST /notifications/n1/read'), 1);
    });

    testWidgets('one without an alert is only read', (tester) async {
      final (app, http) = await openNotifications(tester, [
        notificationJson('n1', values: {'alert_id': null}),
      ], unread: 1);
      http.on['POST /notifications/n1/read'] = noConnection;
      await app.tapCentered(find.text('CPU %92'));
      expect(app.path, AppRoutes.alerts);
      // Nobody was told, so it is still unread.
      expect(find.text(Strings.errorNetwork), findsOneWidget);
      expect(find.text(Strings.notificationsWith(1)), findsOneWidget);

      http.on['POST /notifications/n1/read'] = (_) => jsonAnswer(204, null);
      await app.tapCentered(find.text('CPU %92'));
      expect(find.text(Strings.notificationsWith(0)), findsWidgets);
      expect(
        tester.widget<NotificationRow>(find.byType(NotificationRow)).onTap,
        isNull,
      );
    });

    testWidgets('all are read at once', (tester) async {
      final (app, http) = await openNotifications(tester, [
        notificationJson('n1'),
        notificationJson('n2'),
      ], unread: 7);
      http.on['POST /notifications/read-all'] = (_) => jsonAnswer(204, null);
      await app.tap(Strings.readAll);
      expect(http.count('POST /notifications/read-all'), 1);
      expect(find.text(Strings.readAll), findsNothing);
      expect(find.text(Strings.notificationsWith(7)), findsNothing);
      for (final row in tester.widgetList<NotificationRow>(
        find.byType(NotificationRow),
      )) {
        expect(row.isUnread, isFalse);
      }
      // The dot of the bell.
      expect(find.bySemanticsLabel(Strings.notificationsUnread), findsNothing);
    });

    testWidgets('an error keeps them unread', (tester) async {
      final (app, http) = await openNotifications(tester, [
        notificationJson('n1'),
      ], unread: 1);
      http.on['POST /notifications/read-all'] = noConnection;
      await app.tap(Strings.readAll);
      expect(find.text(Strings.errorNetwork), findsOneWidget);
      expect(find.text(Strings.readAll), findsOneWidget);
      expect(find.text(Strings.notificationsWith(1)), findsOneWidget);
    });

    for (final size in [portrait, landscape]) {
      testWidgets('the pill slides from one list to the other, $size', (
        tester,
      ) async {
        final app = await openAs(tester, size, AppRoutes.alerts);
        final segment = find.bySubtype<Segment<Object?>>();
        expect(markIn(tester, segment), (start: 0.0, end: 0.0));
        await tester.tap(
          find.descendant(
            of: segment,
            matching: find.textContaining(Strings.notifications),
          ),
        );
        await tester.pump();
        expect(markIn(tester, segment), (start: 0.0, end: 0.0));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        final moving = markIn(tester, segment);
        expect(moving.end, inExclusiveRange(moving.start, 1));
        await app.settle();
        expect(markIn(tester, segment), (start: 1.0, end: 1.0));
      });
    }

    testWidgets('the bell opens them every time', (tester) async {
      final app = await openAs(tester, portrait, AppRoutes.home);
      Future<void> tapBell() async {
        await tester.tap(find.bySemanticsLabel(Strings.notificationsUnread));
        await app.settle();
      }

      await tapBell();
      expect(app.path, AppRoutes.alerts);
      expect(find.byType(NotificationRow), findsWidgets);

      // The screen stays alive behind the other tabs.
      await app.tapCentered(
        find.descendant(
          of: find.bySubtype<Segment<Object?>>(),
          matching: find.text(Strings.alerts),
        ),
      );
      expect(find.byType(AlertRow), findsWidgets);
      await app.openTab(AppDestination.home);
      await tapBell();
      expect(find.byType(NotificationRow), findsWidgets);
    });

    testWidgets('an error has another try', (tester) async {
      final http = ServerHttp(servers: [serverJson('s1')]);
      final (app, _) = await openAlerts(tester, http: http);
      http.on['GET /notifications'] = noConnection;
      await app.openNotifications();
      expect(find.text(Strings.notificationsFailed), findsOneWidget);
      http.on.clear();
      await app.tap(Strings.retry);
      expect(find.text(Strings.noNotifications), findsOneWidget);
    });
  });

  testWidgets('the next user starts with nothing of the last one', (
    tester,
  ) async {
    final app = await openAs(tester, portrait, AppRoutes.alerts);
    await app.tapChip(Strings.filterResolved);
    await app.push(AppRoutes.alert(ramAlert));
    await app.signOut();
    expect(app.path, AppRoutes.login);

    await app.signIn(id: viewerId);
    expect(app.path, AppRoutes.home);
    await app.openTab(AppDestination.alerts);
    expect(app.path, AppRoutes.alerts);
    expect(app.selectedChip, Strings.filterOpen);
    expect(button(Strings.acknowledge), findsNothing);
  });
}
