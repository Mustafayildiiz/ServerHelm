import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/alert_scenes.dart';
import '../support/api_docs.dart';
import '../support/app.dart';
import '../support/auth_steps.dart';
import '../support/fake_http.dart';
import '../support/server_http.dart';
import '../support/settings_scenes.dart';
import '../support/test_app.dart';

/// Every error of docs/11 on screens 10, 11, 17 and 24.
void main() {
  final messages = documentedErrorMessages();
  final statuses = documentedErrorCodes();

  Answer error(String code) =>
      (_) => errorAnswer(
        statuses[code]!,
        code,
        message: messages[code]!,
        headers: {if (code == 'rate_limited') 'retry-after': '125'},
      );

  /// Any endpoint can answer these.
  const general = {
    'bad_request',
    'validation_failed',
    'internal',
    'rate_limited',
  };

  const sessionEnds = [
    ('unauthorized', AppRoutes.login),
    ('refresh_invalid', AppRoutes.login),
    ('account_disabled', AppRoutes.login),
    ('email_not_verified', AppRoutes.verifyEmail),
  ];

  Future<(TestApp, ServerHttp)> startAt(
    WidgetTester tester,
    String path, {
    required String call,
    required Answer answer,
  }) async {
    final http =
        ServerHttp(
            servers: [managedServerJson('s1')],
            alerts: [alertJson('a1')],
          )
          ..notifications = [notificationJson('n1')]
          ..rules = [ruleJson('r1')]
          ..unread = 1
          ..on[call] = answer;
    return (await openWith(tester, portrait, http, path), http);
  }

  for (final (endpoint, path, title, prepare) in [
    ('GET /alerts', AppRoutes.alerts, Strings.alertsFailed, null),
    (
      'GET /notifications',
      AppRoutes.alerts,
      Strings.notificationsFailed,
      (TestApp app) => app.openNotifications(),
    ),
    ('GET /alerts/{id}', AppRoutes.alert('a1'), Strings.alertFailed, null),
    (
      'GET /servers/{id}/alert-rules',
      AppRoutes.alertRules,
      Strings.rulesFailed,
      null,
    ),
    (
      'GET /me/notification-preferences',
      AppRoutes.settings,
      Strings.preferencesFailed,
      null,
    ),
  ]) {
    final call = endpoint.replaceAll(
      '{id}',
      endpoint.startsWith('GET /alerts') ? 'a1' : 's1',
    );

    group(endpoint, () {
      for (final code in {
        ...documentedErrorsOf(endpoint),
        ...general,
        'forbidden',
        // It leads away from the detail, see alert_detail_test.
        if (call != 'GET /alerts/a1') 'not_found',
      }) {
        testWidgets('$code has its message and another try', (tester) async {
          final (app, http) = await startAt(
            tester,
            path,
            call: call,
            answer: error(code),
          );
          await prepare?.call(app);
          expect(find.text(title), findsOneWidget);
          expect(find.text(messages[code]!), findsOneWidget);
          http.on.clear();
          await app.tap(Strings.retry);
          expect(find.text(title), findsNothing);
          expect(app.path, path);
        });
      }

      for (final (code, target) in sessionEnds) {
        testWidgets('$code leads to $target', (tester) async {
          final (app, _) = await startAt(
            tester,
            path,
            call: call,
            answer: error(code),
          );
          if (app.path == path) await prepare?.call(app);
          expect(app.path, target);
        });
      }
    });
  }

  for (final (endpoint, call, path, act) in [
    (
      'POST /alerts/{id}/ack',
      'POST /alerts/a1/ack',
      AppRoutes.alerts,
      (TestApp app) => app.tapButton(Strings.acknowledge),
    ),
    (
      'POST /alerts/{id}/resolve',
      'POST /alerts/a1/resolve',
      AppRoutes.alert('a1'),
      (TestApp app) => app.tapButton(Strings.resolve),
    ),
    (
      'POST /notifications/read-all',
      'POST /notifications/read-all',
      AppRoutes.alerts,
      (TestApp app) async {
        await app.openNotifications();
        await app.tap(Strings.readAll);
      },
    ),
    (
      'POST /servers/{id}/alert-rules',
      'POST /servers/s1/alert-rules',
      AppRoutes.alertRules,
      (TestApp app) async {
        await app.addRule();
        await app.tapButton(Strings.save);
      },
    ),
    (
      'PUT /me/notification-preferences',
      'PUT /me/notification-preferences',
      AppRoutes.settings,
      (TestApp app) => app.tapToggle(Strings.pushAlerts),
    ),
    (
      'POST /me/password',
      'POST /me/password',
      AppRoutes.settings,
      (TestApp app) async {
        await app.tapCentered(find.text(Strings.changePassword));
        await app.changePassword(
          current: 'test-password-1',
          fresh: 'test-password-2',
        );
      },
    ),
  ]) {
    group(endpoint, () {
      for (final code in {
        ...documentedErrorsOf(endpoint),
        ...general,
        'forbidden',
        'not_found',
      }) {
        testWidgets('$code has its message', (tester) async {
          final (app, http) = await startAt(
            tester,
            path,
            call: call,
            answer: error(code),
          );
          await act(app);
          expect(find.text(messages[code]!), findsOneWidget);
          expect(app.path, path);
          expect(http.count(call), 1);
        });
      }

      testWidgets('a broken answer has a message', (tester) async {
        final (app, _) = await startAt(
          tester,
          path,
          call: call,
          answer: (_) => htmlAnswer(502),
        );
        await act(app);
        expect(find.text(Strings.errorInternal), findsOneWidget);
      });

      for (final (code, target) in sessionEnds) {
        testWidgets('$code leads to $target', (tester) async {
          final (app, _) = await startAt(
            tester,
            path,
            call: call,
            answer: error(code),
          );
          await act(app);
          expect(app.path, target);
          // A sheet does not stay over the other page.
          expect(find.byType(GlassSheet), findsNothing);
        });
      }
    });
  }
}
