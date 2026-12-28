import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/api_docs.dart';
import '../support/app.dart';
import '../support/auth_steps.dart';
import '../support/fake_api.dart';
import '../support/fake_http.dart';
import '../support/server_http.dart';
import '../support/sharing_scenes.dart';
import '../support/test_app.dart';

const _put = 'PUT /servers/s1/members/m1/service-permissions';
const _get = 'GET /servers/s1/members/m1/service-permissions';

void main() {
  final path = AppRoutes.servicePermissions(homeServer, operatorId);

  Future<TestApp> open(WidgetTester tester) async {
    final app = await TestApp.start(tester, session: TestSession.verified);
    await app.go(path);
    return app;
  }

  ServerHttp http({String role = 'operator'}) => ServerHttp(
    servers: [serverJson('s1')],
    members: [memberJson('m1', role: role)],
    permissions: [
      permissionJson('v1', values: {'can_start': true}),
      permissionJson('v2', name: 'jellyfin', values: {'can_logs': true}),
    ],
  );

  Future<TestApp> openWith(WidgetTester tester, ServerHttp http) async {
    final app = await TestApp.start(
      tester,
      session: TestSession.verified,
      http: http,
    );
    await app.go(AppRoutes.servicePermissions('s1', 'm1'));
    return app;
  }

  bool canSave(TestApp app) => app.button(Strings.save).onPressed != null;

  group('saving', () {
    testWidgets('sends every service and stays on the page', (tester) async {
      final api = http();
      api.on[_put] = (request) {
        final sent = (request.data as Map)['items'] as List;
        api.permissions = [
          for (final (index, name) in ['minecraft', 'jellyfin'].indexed)
            {...sent[index] as Map<String, Object?>, 'service_name': name},
        ];
        return jsonAnswer(200, {'items': api.permissions});
      };
      final app = await openWith(tester, api);
      expect(app.isAllowed('minecraft', Strings.actionStart), isTrue);
      expect(app.isAllowed('minecraft', Strings.actionStop), isFalse);
      expect(canSave(app), isFalse);

      await app.toggle('minecraft', Strings.actionStop);
      expect(app.isAllowed('minecraft', Strings.actionStop), isTrue);
      expect(canSave(app), isTrue);
      await app.tap(Strings.save);

      expect(api.bodies(_put).single['items'], [
        {
          'service_id': 'v1',
          'can_start': true,
          'can_stop': true,
          'can_restart': false,
          'can_logs': false,
        },
        {
          'service_id': 'v2',
          'can_start': false,
          'can_stop': false,
          'can_restart': false,
          'can_logs': true,
        },
      ]);
      expect(find.text(Strings.permissionsSaved), findsOneWidget);
      expect(app.path, AppRoutes.servicePermissions('s1', 'm1'));
      expect(app.isAllowed('minecraft', Strings.actionStop), isTrue);
      expect(canSave(app), isFalse);
      expect(await app.back(), isTrue);
      expect(app.path, AppRoutes.members('s1'));
    });

    /// Answers a PUT with what it sent.
    void echo(ServerHttp api) => api.on[_put] = (request) {
      final sent = (request.data as Map)['items'] as List;
      api.permissions = [
        for (final item in sent.cast<Map<String, Object?>>())
          {
            ...item,
            'service_name': item['service_id'] == 'v1'
                ? 'minecraft'
                : 'jellyfin',
          },
      ];
      return jsonAnswer(200, {'items': api.permissions});
    };

    testWidgets('shows what is saved before the members are loaded again', (
      tester,
    ) async {
      final api = http();
      echo(api);
      final app = await openWith(tester, api);
      await app.toggle('minecraft', Strings.actionStart);
      api.on['GET /servers/s1/members'] = (_) =>
          Completer<ResponseBody>().future;
      await tester.tap(find.text(Strings.save));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text(Strings.permissionsSaved), findsOneWidget);
      expect(app.isAllowed('minecraft', Strings.actionStart), isFalse);
      expect(canSave(app), isFalse);
    });

    testWidgets('a second time keeps the first change', (tester) async {
      final api = http();
      echo(api);
      final app = await openWith(tester, api);
      api.on['GET /servers/s1/members'] = noConnection;
      await app.toggle('minecraft', Strings.actionStart);
      await app.tap(Strings.save);
      await app.toggle('jellyfin', Strings.actionStop);
      await app.tap(Strings.save);

      final [first as Map, second as Map] =
          api.bodies(_put).last['items']! as List;
      expect(first['can_start'], isFalse);
      expect(second['can_stop'], isTrue);
    });

    testWidgets('is closed again when a change is taken back', (tester) async {
      final app = await open(tester);
      await app.toggle('minecraft', Strings.actionRestart);
      expect(canSave(app), isTrue);
      await app.toggle('minecraft', Strings.actionRestart);
      expect(canSave(app), isFalse);
      await app.back();
      expect(app.path, AppRoutes.members(homeServer));
    });

    testWidgets('a refresh keeps the changes', (tester) async {
      final api = http();
      final app = await openWith(tester, api);
      await app.toggle('minecraft', Strings.actionStop);
      final loaded = api.count(_get);
      await app.sleep(const Duration(minutes: 5));
      await app.settle();
      expect(api.count(_get), greaterThan(loaded));
      expect(app.isAllowed('minecraft', Strings.actionStop), isTrue);
      expect(canSave(app), isTrue);
    });

    testWidgets('the button stays in the header row in landscape', (
      tester,
    ) async {
      final app = await TestApp.start(
        tester,
        session: TestSession.verified,
        size: landscape,
      );
      await app.go(path);
      await app.toggle('nextcloud', Strings.rightLogs);
      expect(find.text(Strings.save).hitTestable(), findsOneWidget);
      await app.tap(Strings.save);
      expect(find.text(Strings.permissionsSaved), findsOneWidget);
    });
  });

  group('unsaved changes', () {
    Future<TestApp> change(WidgetTester tester) async {
      final app = await open(tester);
      await app.toggle('minecraft', Strings.actionRestart);
      return app;
    }

    for (final (name, leave, target)
        in <(String, Future<void> Function(TestApp), String)>[
          (
            'the arrow',
            (app) async {
              await app.tester.tap(find.bySemanticsLabel(Strings.back));
              await app.settle();
            },
            AppRoutes.members(homeServer),
          ),
          (
            'the system back button',
            (app) => app.back(),
            AppRoutes.members(homeServer),
          ),
          (
            'a tap on the open destination',
            (app) => app.openTab(AppDestination.servers),
            AppRoutes.servers,
          ),
        ]) {
      testWidgets('$name asks first', (tester) async {
        final app = await change(tester);
        // Twice, because the question must come again after "Vazgeç".
        for (var i = 0; i < 2; i++) {
          await leave(app);
          expect(find.text(Strings.discardTitle), findsOneWidget);
          await app.tap(Strings.cancel);
          expect(app.path, path);
          expect(app.isAllowed('minecraft', Strings.actionRestart), isTrue);
        }
        await leave(app);
        await app.tap(Strings.delete);
        expect(app.path, target);

        await app.go(path);
        expect(app.isAllowed('minecraft', Strings.actionRestart), isFalse);
      });
    }

    testWidgets('another destination keeps them without a question', (
      tester,
    ) async {
      final app = await change(tester);
      await app.openTab(AppDestination.settings);
      expect(app.path, AppRoutes.settings);
      // A page behind the open destination does not hold that one up.
      await app.openTab(AppDestination.settings);
      expect(find.byType(GlassDialog), findsNothing);

      await app.openTab(AppDestination.servers);
      expect(app.path, path);
      expect(app.isAllowed('minecraft', Strings.actionRestart), isTrue);
    });

    testWidgets('the end of the session does not wait for an answer', (
      tester,
    ) async {
      final app = await change(tester);
      await app.signOut();
      expect(app.path, AppRoutes.login);
      expect(find.byType(GlassDialog), findsNothing);
    });

    testWidgets('no change, no question', (tester) async {
      final app = await open(tester);
      await app.openTab(AppDestination.servers);
      expect(app.path, AppRoutes.servers);
    });
  });

  testWidgets('only an operator has switches that move', (tester) async {
    final app = await openWith(tester, http(role: 'viewer'));
    for (final row in tester.widgetList<PermissionRow>(
      find.byType(PermissionRow),
    )) {
      expect(row.onChanged, isNull);
    }
    expect(canSave(app), isFalse);
  });

  testWidgets('without services there is nothing to allow', (tester) async {
    final app = await openWith(tester, http()..permissions = []);
    expect(find.text(Strings.noServices), findsOneWidget);
    expect(find.text(Strings.noPermissionsText), findsOneWidget);
    expect(canSave(app), isFalse);
  });

  group('errors', () {
    final messages = documentedErrorMessages();
    final statuses = documentedErrorCodes();

    for (final code in {
      ...documentedErrorsOf(
        'PUT /servers/{id}/members/{user_id}/service-permissions',
      ),
      'forbidden',
      'not_found',
      'role_ceiling',
      'internal',
    }) {
      testWidgets('$code has its message and keeps the changes', (
        tester,
      ) async {
        final api = http()
          ..on[_put] = (_) =>
              errorAnswer(statuses[code]!, code, message: messages[code]!);
        final app = await openWith(tester, api);
        await app.toggle('minecraft', Strings.actionStop);
        await app.tap(Strings.save);
        expect(find.text(messages[code]!), findsOneWidget);
        expect(app.isAllowed('minecraft', Strings.actionStop), isTrue);
      });
    }

    testWidgets('a member who is no operator any more loses the switches', (
      tester,
    ) async {
      final api = http();
      api.on[_put] = (_) {
        api.members = [memberJson('m1', role: 'viewer')];
        return errorAnswer(409, 'not_operator');
      };
      final app = await openWith(tester, api);
      await app.toggle('minecraft', Strings.actionStop);
      await app.tap(Strings.save);
      expect(canSave(app), isFalse);
      // Nothing is left that could be saved, so nothing to ask about.
      await app.back();
      expect(app.path, AppRoutes.members('s1'));
    });

    testWidgets('a 429 closes the button for Retry-After', (tester) async {
      final api = http()
        ..on[_put] = (_) =>
            errorAnswer(429, 'rate_limited', headers: {'retry-after': '125'});
      final app = await openWith(tester, api);
      await app.toggle('minecraft', Strings.actionStop);
      await app.tap(Strings.save);
      expect(find.textContaining('${Strings.save} · 02:0'), findsOneWidget);
    });

    testWidgets('a member who is gone leads to the list', (tester) async {
      final app = await openWith(tester, http()..members = []);
      expect(app.path, AppRoutes.servers);
      expect(find.text(Strings.errorNoAccess), findsOneWidget);
    });
  });
}
