import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/widgets/field_error.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/api_docs.dart';
import '../support/auth_steps.dart';
import '../support/fake_http.dart';
import '../support/server_http.dart';
import '../support/test_app.dart';

/// Something the user changes on screens 5 and 6, and the endpoint it calls.
class _Change {
  const _Change(
    this.endpoint, {
    required this.path,
    this.open,
    required this.send,
    this.button,
    this.field,
    this.below = const {},
    this.inline = false,
  });

  /// As in docs/11.
  final String endpoint;

  /// Page it starts from.
  final String path;
  final Future<void> Function(TestApp app)? open;

  /// Fills in valid values and sends them.
  final Future<void> Function(TestApp app) send;

  /// Label of the button that a 429 closes.
  final String? button;

  /// A field with this name in docs/11.
  final String? field;

  /// Codes that are shown below a field and not in a snackbar.
  final Set<String> below;

  /// Messages are below the field, because the sheet would cover a snackbar.
  final bool inline;

  /// The request it makes for the server `s1`.
  String get call => endpoint.replaceAll('{id}', 's1');

  /// Whether it changes a server that exists already.
  bool get needsPermission => endpoint.contains('{id}');
}

final _changes = [
  _Change(
    'POST /servers',
    path: AppRoutes.addServer,
    send: (app) async {
      await app.enter(Strings.serverName, 'Depo');
      await app.tap(Strings.continueAction);
    },
    button: Strings.continueAction,
    field: 'name',
  ),
  _Change(
    'POST /servers/{id}/pair',
    path: AppRoutes.pairServer('s1'),
    send: (app) async {
      await app.enter(Strings.pairingCode, 'K7F2-9QXM');
      await app.tap(Strings.pair);
    },
    button: Strings.pair,
    field: 'code',
    below: {'pairing_code_invalid'},
  ),
  _Change(
    'PATCH /servers/{id}',
    path: AppRoutes.server('s1'),
    open: (app) => app.tap(Strings.editServer),
    send: (app) async {
      await app.enter(Strings.serverName, 'Depo');
      await app.tap(Strings.save);
    },
    button: Strings.save,
    field: 'description',
    inline: true,
  ),
  _Change(
    'POST /servers/{id}/agent/revoke',
    path: AppRoutes.server('s1'),
    send: (app) async {
      await app.tester.tap(find.bySemanticsLabel(Strings.more));
      await app.settle();
      await app.tap(Strings.revokeAgent);
      await app.tap(Strings.revoke);
    },
  ),
  _Change(
    'DELETE /servers/{id}',
    path: AppRoutes.server('s1'),
    send: (app) async {
      await app.tap(Strings.deleteServer);
      await app.enter(Strings.serverName, 'Ev Sunucusu');
      await app.tap(Strings.delete);
    },
  ),
];

void main() {
  final messages = documentedErrorMessages();
  final statuses = documentedErrorCodes();

  Answer error(String code, {Map<String, String>? fields}) =>
      (_) => errorAnswer(
        statuses[code]!,
        code,
        message: messages[code]!,
        fields: fields,
        headers: {if (code == 'rate_limited') 'retry-after': '125'},
      );

  Future<TestApp> startAt(
    WidgetTester tester,
    String path,
    ServerHttp http,
  ) async {
    final app = await TestApp.start(
      tester,
      session: TestSession.verified,
      http: http,
    );
    await app.go(path);
    return app;
  }

  void expectMessage(String text, {required bool below}) {
    expect(find.text(text), findsOneWidget);
    expect(
      find.ancestor(of: find.text(text), matching: find.byType(FieldError)),
      below ? findsOneWidget : findsNothing,
    );
  }

  /// What the answers about the session itself lead to, on every screen.
  final sessionEnds = [
    ('unauthorized', AppRoutes.login, Strings.sessionExpired),
    ('refresh_invalid', AppRoutes.login, Strings.sessionExpired),
    ('account_disabled', AppRoutes.login, Strings.accountDisabled),
    ('email_not_verified', AppRoutes.verifyEmail, null),
  ];

  for (final change in _changes) {
    group(change.endpoint, () {
      Future<(TestApp, ServerHttp)> send(
        WidgetTester tester,
        Answer answer,
      ) async {
        final http = ServerHttp(servers: [serverJson('s1')])
          ..on[change.call] = answer;
        final app = await startAt(tester, change.path, http);
        await change.open?.call(app);
        await change.send(app);
        return (app, http);
      }

      for (final code in {
        ...documentedErrorsOf(change.endpoint),
        // Any endpoint can answer these.
        'bad_request',
        'validation_failed',
        'internal',
        'rate_limited',
      }) {
        testWidgets('$code has its message', (tester) async {
          final (app, _) = await send(tester, error(code));
          expectMessage(
            messages[code]!,
            below: change.inline || change.below.contains(code),
          );
          expect(app.path, change.path);
        });
      }

      if (change.needsPermission) {
        testWidgets('forbidden says so and asks again what is allowed', (
          tester,
        ) async {
          final http = ServerHttp(servers: [serverJson('s1')]);
          http.on[change.call] = (request) {
            http.servers = [
              serverJson(
                's1',
                values: {
                  'capabilities': ['server.view'],
                },
              ),
            ];
            return error('forbidden')(request);
          };
          final app = await startAt(tester, change.path, http);
          await change.open?.call(app);
          await change.send(app);
          expectMessage(messages['forbidden']!, below: false);
          expect(find.byType(GlassSheet), findsNothing);
          if (change.path == AppRoutes.server('s1')) {
            expect(find.text(Strings.deleteServer), findsNothing);
            expect(find.bySemanticsLabel(Strings.more), findsNothing);
          }
        });

        testWidgets('not_found leads to the list', (tester) async {
          final (app, _) = await send(tester, error('not_found'));
          expect(app.path, AppRoutes.servers);
          expectMessage(Strings.errorNoAccess, below: false);
          expect(find.byType(GlassSheet), findsNothing);
        });
      }

      if (change.button case final button?) {
        testWidgets('rate_limited closes the button for Retry-After', (
          tester,
        ) async {
          final (_, http) = await send(tester, error('rate_limited'));
          final closed = find.textContaining('$button · 02:0');
          expect(closed, findsOneWidget);
          await tester.tap(closed, warnIfMissed: false);
          await tester.pump();
          expect(http.count(change.call), 1);

          await tester.pump(const Duration(seconds: 125));
          expect(closed, findsNothing);
          expect(find.text(button), findsWidgets);
        });
      }

      testWidgets('no connection and a broken answer have a message', (
        tester,
      ) async {
        final (app, http) = await send(tester, noConnection);
        expectMessage(Strings.errorNetwork, below: change.inline);

        // It can be sent again. The message floats above the button for a while.
        await tester.pump(AppMotion.snackbar);
        await app.settle();
        http.on[change.call] = (_) => htmlAnswer(502);
        await change.send(app);
        expectMessage(Strings.errorInternal, below: change.inline);
        expect(http.count(change.call), 2);
      });

      if (change.field case final field?) {
        testWidgets('fields are shown at their field', (tester) async {
          await send(
            tester,
            error('validation_failed', fields: {field: 'Geçersiz değer.'}),
          );
          expectMessage('Geçersiz değer.', below: true);
          expect(find.text(messages['validation_failed']!), findsNothing);
        });
      }

      for (final (code, path, text) in sessionEnds) {
        testWidgets('$code leads to $path', (tester) async {
          final (app, _) = await send(tester, error(code));
          expect(app.path, path);
          if (text != null) expect(find.text(text), findsOneWidget);
          expect(find.byType(GlassSheet), findsNothing);
        });
      }
    });
  }

  for (final (endpoint, path, title) in [
    ('GET /servers', AppRoutes.home, 'Sunucular yüklenemedi'),
    ('GET /servers', AppRoutes.servers, 'Sunucular yüklenemedi'),
    ('GET /servers/{id}', AppRoutes.server('s1'), 'Sunucu yüklenemedi'),
  ]) {
    final call = endpoint.replaceAll('{id}', 's1');

    group('$endpoint on $path', () {
      for (final code in {
        ...documentedErrorsOf(endpoint),
        'bad_request',
        'validation_failed',
        'internal',
        'rate_limited',
        'forbidden',
      }) {
        testWidgets('$code has its message and another try', (tester) async {
          final http = ServerHttp(servers: [serverJson('s1')])
            ..on[call] = error(code);
          final app = await startAt(tester, path, http);
          expect(find.text(title), findsOneWidget);
          expectMessage(messages[code]!, below: false);
          expect(find.byType(ServerCard), findsNothing);

          http.on.clear();
          await app.tap(Strings.retry);
          expect(find.byType(ServerCard), findsOneWidget);
          expect(find.text(title), findsNothing);
        });
      }

      testWidgets('a broken answer has a message', (tester) async {
        await startAt(
          tester,
          path,
          ServerHttp()..on[call] = (_) => htmlAnswer(502),
        );
        expect(find.text(title), findsOneWidget);
        expectMessage(Strings.errorInternal, below: false);
      });

      for (final (code, target, text) in sessionEnds) {
        testWidgets('$code leads to $target', (tester) async {
          final app = await startAt(
            tester,
            path,
            ServerHttp(servers: [serverJson('s1')])..on[call] = error(code),
          );
          expect(app.path, target);
          if (text != null) expect(find.text(text), findsOneWidget);
        });
      }
    });
  }

  // The parts around the servers. Their errors do not replace the page. docs/11 has no
  // 404 for them; one from `GET /alerts` would lead to the list, as everywhere.
  for (final (call, path) in [
    ('GET /alerts', AppRoutes.home),
    ('GET /notifications', AppRoutes.home),
    ('GET /notifications', AppRoutes.servers),
    ('GET /servers/s1/commands', AppRoutes.server('s1')),
  ]) {
    group('$call on $path', () {
      for (final code in ['internal', 'rate_limited']) {
        testWidgets('$code leaves the servers visible', (tester) async {
          final http = ServerHttp(
            servers: [
              serverJson(
                's1',
                health: 'offline',
                values: {'open_alert_count': 1},
              ),
            ],
          )..on[call] = error(code);
          final app = await startAt(tester, path, http);
          expect(http.count(call), isPositive);
          expect(app.path, path);
          expect(find.byType(ServerCard), findsOneWidget);
          expect(find.byType(GlassSnackbar), findsNothing);
        });
      }
    });
  }
}
