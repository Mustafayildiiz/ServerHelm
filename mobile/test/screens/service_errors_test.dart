import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';

import '../support/api_docs.dart';
import '../support/auth_steps.dart';
import '../support/fake_http.dart';
import '../support/server_http.dart';
import '../support/test_app.dart';

/// Every error of docs/11 on screens 7 to 9.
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

  /// What the answers about the session itself lead to, on every screen.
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
    final http = ServerHttp(
      servers: [serverJson('s1')],
      services: [serviceJson('v1', status: 'stopped')],
    )..on[call] = answer;
    final app = await TestApp.start(
      tester,
      session: TestSession.verified,
      http: http,
    );
    await app.go(path);
    return (app, http);
  }

  for (final (endpoint, path, title) in [
    (
      'GET /servers/{id}/metrics',
      AppRoutes.metrics('s1'),
      'Metrikler yüklenemedi',
    ),
    (
      'GET /servers/{id}/services',
      AppRoutes.services('s1'),
      'Servisler yüklenemedi',
    ),
    ('GET /services/{id}', AppRoutes.service('v1'), 'Servis yüklenemedi'),
  ]) {
    final id = endpoint.startsWith('GET /services') ? 'v1' : 's1';
    final call = endpoint.replaceAll('{id}', id);

    group(endpoint, () {
      for (final code in {
        ...documentedErrorsOf(endpoint),
        ...general,
        'forbidden',
      }) {
        testWidgets('$code has its message and another try', (tester) async {
          final (app, http) = await startAt(
            tester,
            path,
            call: call,
            answer: error(code),
          );
          expect(find.text(title), findsOneWidget);
          expect(find.text(messages[code]!), findsOneWidget);
          http.on.clear();
          await app.tap(Strings.retry);
          expect(find.text(title), findsNothing);
        });
      }

      testWidgets('not_found leads to the servers', (tester) async {
        final (app, _) = await startAt(
          tester,
          path,
          call: call,
          answer: error('not_found'),
        );
        expect(app.path, AppRoutes.servers);
        expect(find.text(Strings.errorNoAccess), findsOneWidget);
      });

      for (final (code, target) in sessionEnds) {
        testWidgets('$code leads to $target', (tester) async {
          final (app, _) = await startAt(
            tester,
            path,
            call: call,
            answer: error(code),
          );
          expect(app.path, target);
        });
      }
    });
  }

  for (final (endpoint, label) in [
    ('POST /services/{id}/commands', Strings.actionStart),
    ('POST /services/{id}/logs', Strings.actionLog),
  ]) {
    final call = endpoint.replaceAll('{id}', 'v1');

    for (final path in [AppRoutes.services('s1'), AppRoutes.service('v1')]) {
      // The log button of the list opens the detail.
      if (label == Strings.actionLog && path != AppRoutes.service('v1')) {
        continue;
      }

      group('$endpoint on $path', () {
        Future<(TestApp, ServerHttp)> send(
          WidgetTester tester,
          Answer answer,
        ) async {
          final (app, http) = await startAt(
            tester,
            path,
            call: call,
            answer: answer,
          );
          await tester.tap(find.bySemanticsLabel(label));
          await app.settle();
          return (app, http);
        }

        for (final code in {...documentedErrorsOf(endpoint), ...general}) {
          testWidgets('$code has its message', (tester) async {
            final (app, http) = await send(tester, error(code));
            expect(find.text(messages[code]!), findsOneWidget);
            expect(app.path, path);
            expect(http.count(call), 1);
          });
        }

        testWidgets('forbidden has the text of docs/17', (tester) async {
          final (app, _) = await send(tester, error('forbidden'));
          expect(find.text(Strings.denied), findsOneWidget);
          expect(app.path, path);
        });

        testWidgets('not_found leads to the servers', (tester) async {
          final (app, _) = await send(tester, error('not_found'));
          expect(app.path, AppRoutes.servers);
          expect(find.text(Strings.errorNoAccess), findsOneWidget);
        });

        testWidgets('a broken answer has a message', (tester) async {
          final (_, http) = await send(tester, (_) => htmlAnswer(502));
          expect(find.text(Strings.errorInternal), findsOneWidget);
          expect(http.count(call), 1);
        });

        for (final (code, target) in sessionEnds) {
          testWidgets('$code leads to $target', (tester) async {
            final (app, _) = await send(tester, error(code));
            expect(app.path, target);
          });
        }
      });
    }
  }
}
