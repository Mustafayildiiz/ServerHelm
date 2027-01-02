import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/models/models.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/api_docs.dart';
import '../support/app.dart';
import '../support/auth_steps.dart';
import '../support/fake_api.dart';
import '../support/fake_http.dart';
import '../support/server_http.dart';
import '../support/sharing_scenes.dart';
import '../support/test_app.dart';

const _get = 'GET /servers/s1/members/m1/permissions';
const _put = 'PUT /servers/s1/members/m1/permissions';
const _delete = 'DELETE /servers/s1/members/m1';

void main() {
  final path = AppRoutes.memberPermissions(homeServer, operatorId);

  Future<TestApp> open(WidgetTester tester, {Size size = portrait}) async {
    final app = await TestApp.start(
      tester,
      session: TestSession.verified,
      size: size,
    );
    await app.go(path);
    return app;
  }

  /// An operator who may start one service, stop all and close alerts.
  ServerHttp http({
    Map<String, Object> grants = const {
      'service.start': ['v1'],
      'service.stop': true,
      'alert.ack': true,
    },
    Map<String, Object>? grantable,
    Set<String> assignable = const {'admin', 'operator', 'viewer'},
    Map<String, Object?> member = const {},
    Map<String, Object?>? terminal,
  }) => ServerHttp(
    servers: [serverJson('s1')],
    members: [memberJson('m1', values: member)],
    permissions: {
      ...permissionsJson(
        memberJson('m1', values: member),
        grants: grants,
        grantable: grantable,
        assignable: assignable,
      ),
      'terminal': ?terminal,
    },
  );

  Future<TestApp> openWith(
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
    await app.go(AppRoutes.memberPermissions('s1', 'm1'));
    return app;
  }

  /// Answers a PUT with what it sent.
  void echo(ServerHttp api) => api.on[_put] = (request) {
    final sent = request.data as Map;
    final member = {
      ...api.permissions!['member']! as Map<String, Object?>,
      'role': sent['role'],
    };
    api
      ..members = [member]
      ..permissions = {
        ...api.permissions!,
        'member': member,
        'grants': sent['grants'],
        if (sent['terminal'] case final bool allowed)
          'terminal': {'allowed': allowed, 'can_change': true},
      };
    return jsonAnswer(200, api.permissions);
  };

  /// What the last PUT gave, by code, without what is off.
  Map<String, Object> sentGrants(ServerHttp api) => {
    for (final grant
        in (api.bodies(_put).last['grants']! as List)
            .cast<Map<String, Object?>>())
      if (grant['scope'] == 'all')
        grant['code']! as String: true
      else if (grant['scope'] == 'services')
        grant['code']! as String: grant['service_ids']!,
  };

  bool showsSaveBar(WidgetTester tester) =>
      find.byType(SaveBar).hitTestable().evaluate().isNotEmpty;

  Role selected(WidgetTester tester) =>
      tester.widget<Segment<Role>>(find.byType(Segment<Role>)).selected;

  testWidgets('shows the member and every permission', (tester) async {
    final app = await openWith(tester, http());
    expect(find.text('Emre Tiryaki'), findsOneWidget);
    expect(find.text('m1@serverhelm.test'), findsOneWidget);
    expect(selected(tester), Role.operator);
    expect(app.scopeOf(Strings.actionStart), '1 servis');
    expect(app.scopeOf(Strings.actionStop), 'Tümü');
    expect(app.scopeOf(Strings.actionRestart), 'Kapalı');
    expect(app.scopeOf(Strings.readLogs), 'Kapalı');
    expect(
      {
        for (final row in tester.widgetList<ToggleRow>(find.byType(ToggleRow)))
          row.label: row.value,
      },
      {
        Strings.acknowledgeAlerts: true,
        Strings.manageRules: false,
        Strings.allCommands: false,
        Strings.titleReports: false,
        Strings.titleAudit: false,
        Strings.manageMembers: false,
      },
    );
    expect(showsSaveBar(tester), isFalse);
    // The save bar takes the place of the menu.
    expect(menuTab(AppDestination.home), findsNothing);
  });

  group('a preset', () {
    testWidgets('fills in every permission', (tester) async {
      final api = http();
      echo(api);
      final app = await openWith(tester, api);
      expect(find.text('Operatör, özelleştirilmiş'), findsOneWidget);

      await app.pick(Strings.roleAdmin);
      expect(find.text(Strings.presetAdminText), findsOneWidget);
      expect(find.text(Strings.backToPreset), findsNothing);
      expect(app.scopeOf(Strings.actionStart), 'Tümü');
      expect(app.isOn(Strings.manageMembers), isTrue);

      await app.tap(Strings.save);
      expect(api.bodies(_put).single['role'], 'admin');
      expect(sentGrants(api), {for (final code in permissionCodes) code: true});
      expect(find.text(Strings.permissionsSaved), findsOneWidget);
      expect(showsSaveBar(tester), isFalse);
    });

    testWidgets('comes back with one tap', (tester) async {
      final app = await openWith(tester, http());
      await app.tap(Strings.backToPreset);
      expect(find.text(Strings.presetOperatorText), findsOneWidget);
      expect(find.text(Strings.backToPreset), findsNothing);
      // Start from one service to all, restart and logs from none to all.
      expect(find.text('3 değişiklik'), findsOneWidget);
    });

    testWidgets('that is chosen already changes nothing', (tester) async {
      final app = await openWith(tester, http());
      await app.pick(Strings.roleOperator);
      expect(app.scopeOf(Strings.actionStart), '1 servis');
      expect(showsSaveBar(tester), isFalse);
    });

    testWidgets('alone counts as one change', (tester) async {
      final api = http(grants: const {});
      echo(api);
      final app = await openWith(tester, api);
      await app.pick(Strings.roleViewer);
      expect(find.text('1 değişiklik'), findsOneWidget);
      await app.tap(Strings.save);
      expect(api.bodies(_put).single['role'], 'viewer');
    });
  });

  group('the services of a permission', () {
    testWidgets('are chosen on a sheet', (tester) async {
      final api = http();
      echo(api);
      final app = await openWith(tester, api);
      await app.tap(Strings.actionStop);
      expect(find.text('Emre hangi servisleri durdurabilsin?'), findsOneWidget);
      expect(find.text(Strings.scopeAllNote), findsOneWidget);
      expect(find.text('jellyfin'), findsNothing);

      await app.pick(Strings.scopeSome);
      expect(find.text(Strings.scopeAllNote), findsNothing);
      await app.flip('jellyfin');
      await app.tap(Strings.done);
      expect(app.scopeOf(Strings.actionStop), '1 servis');
      expect(api.count(_put), 0);

      await app.tap(Strings.save);
      expect(sentGrants(api), {
        'service.start': ['v1'],
        'service.stop': ['v2'],
        'alert.ack': true,
      });
    });

    testWidgets('are kept while another part is chosen', (tester) async {
      final app = await openWith(tester, http());
      await app.tap(Strings.actionStart);
      await app.pick(Strings.scopeAll);
      await app.pick(Strings.scopeNone);
      await app.pick(Strings.scopeSome);
      expect(app.isOn('minecraft'), isTrue);
      expect(app.isOn('jellyfin'), isFalse);
      await app.tap(Strings.done);
      expect(showsSaveBar(tester), isFalse);
    });

    testWidgets('without one the permission is off', (tester) async {
      final app = await openWith(tester, http());
      await app.tap(Strings.actionStart);
      await app.flip('minecraft');
      await app.tap(Strings.done);
      expect(app.scopeOf(Strings.actionStart), 'Kapalı');
    });

    testWidgets('all of them by hand is not the same as "Tümü"', (
      tester,
    ) async {
      final app = await openWith(tester, http());
      await app.tap(Strings.actionStart);
      await app.flip('jellyfin');
      await app.tap(Strings.done);
      expect(app.scopeOf(Strings.actionStart), '2 servis');
    });

    testWidgets('can be missing', (tester) async {
      final api = http();
      api.permissions = {...api.permissions!, 'services': <Object?>[]};
      final app = await openWith(tester, api);
      await app.tap(Strings.actionRestart);
      await app.pick(Strings.scopeSome);
      expect(find.text(Strings.noServices), findsOneWidget);
      expect(find.text(Strings.noServicesToChoose), findsOneWidget);
    });
  });

  group('an admin with limits', () {
    ServerHttp limited() => http(
      grants: const {
        'service.start': ['v1'],
        'alert.ack': true,
      },
      grantable: const {
        'service.start': ['v1'],
        'service.restart': true,
        'logs.read': true,
        'alert.ack': true,
        'report.view': true,
      },
      assignable: const {'viewer'},
    );

    testWidgets('sees locks where nothing can be given', (tester) async {
      final app = await openWith(tester, limited());
      expect(app.scopeOf(Strings.actionStop), Strings.notYours);
      expect(app.canFlip(Strings.titleAudit), isFalse);
      expect(find.text(Strings.onlyOwnerGives), findsOneWidget);
      expect(find.text(Strings.adminPresetNote), findsOneWidget);
      expect(app.canFlip(Strings.titleReports), isTrue);

      await app.tap(Strings.actionStop);
      expect(find.text(Strings.done), findsNothing);
    });

    testWidgets('cannot choose a preset with more', (tester) async {
      final app = await openWith(tester, limited());
      expect(find.text(Strings.backToPreset), findsNothing);
      for (final label in [Strings.roleAdmin, Strings.roleOperator]) {
        await app.pick(label);
        expect(selected(tester), Role.operator);
      }
      expect(showsSaveBar(tester), isFalse);
      await app.pick(Strings.roleViewer);
      expect(selected(tester), Role.viewer);
    });

    testWidgets('cannot drag to a preset with more', (tester) async {
      final app = await openWith(tester, limited());
      await app.pick(Strings.roleViewer);
      await tester.drag(find.byType(Segment<Role>), const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(selected(tester), Role.viewer);
    });

    testWidgets('gives only the services they have', (tester) async {
      final app = await openWith(tester, limited());
      await app.tap(Strings.actionStart);
      expect(find.text(Strings.scopeAllLocked), findsOneWidget);
      expect(app.canFlip('minecraft'), isTrue);
      expect(app.canFlip('jellyfin'), isFalse);
      await app.pick(Strings.scopeAll);
      expect(find.text(Strings.scopeAllNote), findsNothing);
      await app.tap(Strings.done);
      expect(app.scopeOf(Strings.actionStart), '1 servis');
    });

    testWidgets('may not change somebody with more', (tester) async {
      final app = await openWith(
        tester,
        http(grantable: const {}, member: const {'can_edit': false}),
      );
      // The real values, but nothing moves.
      expect(app.isOn(Strings.acknowledgeAlerts), isTrue);
      expect(app.canFlip(Strings.acknowledgeAlerts), isFalse);
      expect(app.scopeOf(Strings.actionStop), 'Tümü');
      expect(find.byType(RowLock), findsNothing);
      await app.pick(Strings.roleViewer);
      expect(selected(tester), Role.operator);
      expect(app.button(Strings.removeMember).onPressed, isNull);
    });
  });

  group('the terminal', () {
    const manager = {'member.manage': true};
    Map<String, Object?> terminal({bool allowed = false, bool owner = true}) =>
        {'allowed': allowed, 'can_change': owner};

    testWidgets('is given by the owner after a question', (tester) async {
      final api = http(grants: manager, terminal: terminal());
      echo(api);
      final app = await openWith(tester, api);

      await app.flip(Strings.titleTerminal);
      expect(find.text(Strings.giveTerminalText), findsOneWidget);
      await app.tap(Strings.cancel);
      expect(app.isOn(Strings.titleTerminal), isFalse);
      expect(showsSaveBar(tester), isFalse);

      await app.flip(Strings.titleTerminal);
      await app.tap(Strings.giveTerminal);
      expect(find.text('1 değişiklik'), findsOneWidget);
      await app.tap(Strings.save);
      expect(api.bodies(_put).single['terminal'], isTrue);
      expect(app.isOn(Strings.titleTerminal), isTrue);

      // Taking it back needs no question.
      await app.flip(Strings.titleTerminal);
      await app.tap(Strings.save);
      expect(api.bodies(_put).last['terminal'], isFalse);
    });

    testWidgets('goes with managing members and does not come back', (
      tester,
    ) async {
      final api = http(grants: manager, terminal: terminal(allowed: true));
      echo(api);
      final app = await openWith(tester, api);

      await app.flip(Strings.manageMembers);
      expect(app.isOn(Strings.titleTerminal), isFalse);
      expect(app.canFlip(Strings.titleTerminal), isFalse);
      await app.flip(Strings.manageMembers);
      expect(app.isOn(Strings.titleTerminal), isFalse);
      expect(app.canFlip(Strings.titleTerminal), isTrue);
      expect(find.text('1 değişiklik'), findsOneWidget);
    });

    testWidgets('no preset has it', (tester) async {
      final api = http(grants: manager, terminal: terminal(allowed: true));
      echo(api);
      final app = await openWith(tester, api);
      await app.pick(Strings.roleAdmin);
      expect(app.isOn(Strings.titleTerminal), isFalse);
      await app.tap(Strings.save);
      expect(api.bodies(_put).single['terminal'], isFalse);
    });

    testWidgets('is locked for everybody else', (tester) async {
      final api = http(terminal: terminal(owner: false));
      echo(api);
      final app = await openWith(tester, api);
      expect(app.canFlip(Strings.titleTerminal), isFalse);
      expect(find.text(Strings.onlyOwnerGives), findsOneWidget);

      await app.flip(Strings.titleReports);
      await app.tap(Strings.save);
      expect(api.bodies(_put).single, isNot(contains('terminal')));
    });

    testWidgets('is not shown by an older backend', (tester) async {
      await openWith(tester, http());
      expect(
        find.text(Strings.titleTerminal, skipOffstage: false),
        findsNothing,
      );
    });
  });

  group('saving', () {
    testWidgets('sends every code and stays on the page', (tester) async {
      final api = http();
      echo(api);
      final app = await openWith(tester, api);
      await app.flip(Strings.titleReports);
      expect(find.text('1 değişiklik'), findsOneWidget);
      await app.tap(Strings.save);

      final body = api.bodies(_put).single;
      expect(body['role'], 'operator');
      expect([
        for (final grant in body['grants']! as List)
          (grant as Map<String, Object?>)['code'],
      ], permissionCodes);
      expect(sentGrants(api)['report.view'], isTrue);
      expect(app.path, AppRoutes.memberPermissions('s1', 'm1'));
      expect(app.isOn(Strings.titleReports), isTrue);
      expect(showsSaveBar(tester), isFalse);
      await app.back();
      expect(app.path, AppRoutes.members('s1'));
    });

    testWidgets('sends a code it does not know as it came', (tester) async {
      final api = http();
      final grants = api.permissions!['grants']! as List<Object?>;
      const newer = {
        'code': 'service.console',
        'scope': 'services',
        'service_ids': ['v1'],
      };
      api.permissions = {
        ...api.permissions!,
        'grants': [...grants, newer],
      };
      echo(api);
      final app = await openWith(tester, api);
      await app.flip(Strings.titleReports);
      await app.tap(Strings.save);
      expect((api.bodies(_put).single['grants']! as List).last, newer);
    });

    testWidgets('closes again when a change is taken back', (tester) async {
      final app = await open(tester);
      await app.flip(Strings.manageRules);
      expect(showsSaveBar(tester), isTrue);
      await app.flip(Strings.manageRules);
      expect(showsSaveBar(tester), isFalse);
      await app.back();
      expect(app.path, AppRoutes.members(homeServer));
    });

    testWidgets('"Vazgeç" brings the stored permissions back', (tester) async {
      final app = await openWith(tester, http());
      await app.pick(Strings.roleAdmin);
      await app.tap(Strings.cancel);
      expect(selected(tester), Role.operator);
      expect(app.scopeOf(Strings.actionStart), '1 servis');
      expect(showsSaveBar(tester), isFalse);
      expect(find.byType(GlassDialog), findsNothing);
    });

    testWidgets('the bar keeps its number while it slides out', (tester) async {
      final app = await openWith(tester, http());
      await app.flip(Strings.manageRules);
      await tester.tap(find.text(Strings.cancel));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('1 değişiklik'), findsOneWidget);
      expect(find.text('0 değişiklik'), findsNothing);
      await tester.pumpAndSettle();
      expect(showsSaveBar(tester), isFalse);
    });

    testWidgets('the bar comes and goes without animations', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final app = await openWith(tester, http());
      for (var i = 0; i < 2; i++) {
        await app.flip(Strings.manageRules);
        expect(showsSaveBar(tester), isTrue);
        await app.flip(Strings.manageRules);
        expect(showsSaveBar(tester), isFalse);
      }
      // The menu slides in the same way.
      await app.back();
      expect(menuTab(AppDestination.home).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a refresh keeps the changes', (tester) async {
      final api = http();
      final app = await openWith(tester, api);
      await app.flip(Strings.manageRules);
      final loaded = api.count(_get);
      await app.sleep(const Duration(minutes: 5));
      await app.settle();
      expect(api.count(_get), greaterThan(loaded));
      expect(app.isOn(Strings.manageRules), isTrue);
      expect(showsSaveBar(tester), isTrue);
    });

    testWidgets('leaves out what may not be given any more', (tester) async {
      final api = http();
      final app = await openWith(tester, api);
      await app.flip(Strings.manageRules);
      await app.flip(Strings.titleReports);
      expect(find.text('2 değişiklik'), findsOneWidget);
      api.permissions = {
        ...api.permissions!,
        'grantable': grantsJson({
          for (final code in permissionCodes)
            if (code != 'report.view') code: true,
        }),
      };
      await app.sleep(const Duration(minutes: 5));
      await app.settle();
      expect(find.text('1 değişiklik'), findsOneWidget);
    });

    testWidgets('the content can be scrolled above the bar', (tester) async {
      final app = await open(tester);
      await app.flip(Strings.manageRules);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(
        tester.getBottomLeft(find.text(Strings.removeMember)).dy,
        lessThan(tester.getTopLeft(find.byType(SaveBar)).dy),
      );
    });

    testWidgets('the button stays in the header row in landscape', (
      tester,
    ) async {
      final app = await open(tester, size: landscape);
      expect(find.byType(SaveBar), findsNothing);
      await app.flip(Strings.manageRules);
      expect(find.text(Strings.save).hitTestable(), findsOneWidget);
      await app.tap(Strings.save);
      expect(find.text(Strings.permissionsSaved), findsOneWidget);
    });
  });

  group('unsaved changes', () {
    Future<TestApp> change(WidgetTester tester, {Size size = portrait}) async {
      final app = await open(tester, size: size);
      await app.flip(Strings.manageRules);
      return app;
    }

    for (final (name, size, leave, target)
        in <(String, Size, Future<void> Function(TestApp), String)>[
          (
            'the arrow',
            portrait,
            (app) async {
              await app.tester.tap(find.bySemanticsLabel(Strings.back));
              await app.settle();
            },
            AppRoutes.members(homeServer),
          ),
          (
            'the system back button',
            portrait,
            (app) => app.back(),
            AppRoutes.members(homeServer),
          ),
          (
            // Portrait has no menu here.
            'a tap on the open destination',
            landscape,
            (app) => app.openTab(AppDestination.servers),
            AppRoutes.servers,
          ),
        ]) {
      testWidgets('$name asks first', (tester) async {
        final app = await change(tester, size: size);
        // Twice, because the question must come again after "Kal".
        for (var i = 0; i < 2; i++) {
          await leave(app);
          expect(find.text(Strings.leaveTitle), findsOneWidget);
          expect(
            find.text('Emre için yaptığın 1 değişiklik silinir.'),
            findsOneWidget,
          );
          await app.tap(Strings.stay);
          expect(app.path, path);
          expect(app.isOn(Strings.manageRules), isTrue);
        }
        await leave(app);
        await app.tap(Strings.leaveWithoutSaving);
        expect(app.path, target);

        await app.go(path);
        expect(app.isOn(Strings.manageRules), isFalse);
      });
    }

    testWidgets('another destination keeps them without a question', (
      tester,
    ) async {
      final app = await change(tester, size: landscape);
      await app.openTab(AppDestination.settings);
      expect(app.path, AppRoutes.settings);
      // A page behind the open destination does not hold that one up.
      await app.openTab(AppDestination.settings);
      expect(find.byType(GlassDialog), findsNothing);

      await app.openTab(AppDestination.servers);
      expect(app.path, path);
      expect(app.isOn(Strings.manageRules), isTrue);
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
      await app.back();
      expect(app.path, AppRoutes.members(homeServer));
    });
  });

  group('removing the member', () {
    testWidgets('asks and goes back to the list', (tester) async {
      final app = await open(tester);
      await app.press(Strings.removeMember);
      expect(find.text('$operatorName çıkarılsın mı?'), findsOneWidget);
      expect(find.text(Strings.removeMemberText), findsOneWidget);
      await app.tap(Strings.cancel);
      expect(app.backend!.memberOf(homeServer, operatorId), isNotNull);

      await app.press(Strings.removeMember);
      await app.tap(Strings.remove);
      expect(app.backend!.memberOf(homeServer, operatorId), isNull);
      expect(app.path, AppRoutes.members(homeServer));
      expect(find.text(Strings.memberRemoved), findsOneWidget);
      expect(find.text(operatorName), findsNothing);
    });

    testWidgets('does not ask about unsaved changes too', (tester) async {
      final app = await open(tester);
      await app.flip(Strings.manageRules);
      await app.press(Strings.removeMember);
      await app.tap(Strings.remove);
      expect(app.path, AppRoutes.members(homeServer));
      expect(find.byType(GlassDialog), findsNothing);
    });

    testWidgets('does not wait for the server to load again', (tester) async {
      final api = http();
      final app = await openWith(tester, api);
      await app.press(Strings.removeMember);
      api
        ..on[_delete] = ((_) => ResponseBody.fromString('', 204))
        ..on['GET /servers/s1'] = ((_) => Completer<ResponseBody>().future);
      await tester.tap(find.text(Strings.remove));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text(Strings.memberRemoved), findsOneWidget);
      expect(find.text('Emre Tiryaki'), findsNothing);
    });
  });

  group('errors', () {
    final messages = documentedErrorMessages();
    final statuses = documentedErrorCodes();

    for (final (endpoint, call, send)
        in <(String, String, Future<void> Function(TestApp))>[
          (
            'PUT /servers/{id}/members/{user_id}/permissions',
            _put,
            (app) => app.tap(Strings.save),
          ),
          (
            'DELETE /servers/{id}/members/{user_id}',
            _delete,
            (app) async {
              await app.press(Strings.removeMember);
              await app.tap(Strings.remove);
            },
          ),
        ]) {
      for (final code in {
        ...documentedErrorsOf(endpoint),
        'forbidden',
        'not_found',
        'internal',
        'rate_limited',
      }) {
        testWidgets('$endpoint, $code has its message and keeps the changes', (
          tester,
        ) async {
          final api = http()
            ..on[call] = (_) =>
                errorAnswer(statuses[code]!, code, message: messages[code]!);
          final app = await openWith(tester, api);
          await app.flip(Strings.manageRules);
          final loaded = api.count(_get);
          await send(app);
          expect(find.text(messages[code]!), findsOneWidget);
          expect(app.path, AppRoutes.memberPermissions('s1', 'm1'));
          expect(app.isOn(Strings.manageRules), isTrue);
          // What was shown is old when the backend refuses for one of these reasons.
          final isOld = const {
            'forbidden',
            'not_found',
            'role_ceiling',
            'permission_ceiling',
            'owner_protected',
          }.contains(code);
          expect(api.count(_get), isOld ? loaded + 1 : loaded);
        });
      }
    }

    testWidgets('without a connection the changes stay', (tester) async {
      final api = http()..on[_put] = noConnection;
      final app = await openWith(tester, api);
      await app.flip(Strings.manageRules);
      await app.tap(Strings.save);
      expect(find.text(Strings.permissionsSaved), findsNothing);
      expect(find.byType(GlassSnackbar), findsOneWidget);
      expect(app.isOn(Strings.manageRules), isTrue);
      expect(showsSaveBar(tester), isTrue);
    });

    testWidgets('two taps save once', (tester) async {
      final api = http();
      final answer = Completer<ResponseBody>();
      api.on[_put] = (_) => answer.future;
      final app = await openWith(tester, api);
      await app.flip(Strings.manageRules);
      await tester.tap(find.text(Strings.save));
      await tester.tap(find.text(Strings.save));
      await tester.pump(const Duration(milliseconds: 300));
      expect(api.count(_put), 1);
      // Nothing can be changed while it is sent.
      expect(app.canFlip(Strings.manageRules), isFalse);
      answer.complete(jsonAnswer(200, api.permissions));
      await app.settle();
      expect(api.count(_put), 1);
    });

    testWidgets('a member who may not be changed any more has no changes', (
      tester,
    ) async {
      final api = http();
      api.on[_put] = (_) {
        api.permissions = {
          ...api.permissions!,
          'member': memberJson('m1', values: {'can_edit': false}),
        };
        return errorAnswer(403, 'permission_ceiling');
      };
      final app = await openWith(tester, api);
      await app.flip(Strings.manageRules);
      await app.tap(Strings.save);
      expect(showsSaveBar(tester), isFalse);
      // Nothing is left that could be saved, so nothing to ask about.
      await app.back();
      expect(app.path, AppRoutes.members('s1'));
    });

    testWidgets('a 429 closes the button for Retry-After', (tester) async {
      final api = http()
        ..on[_put] = (_) =>
            errorAnswer(429, 'rate_limited', headers: {'retry-after': '125'});
      final app = await openWith(tester, api);
      await app.flip(Strings.manageRules);
      await app.tap(Strings.save);
      expect(find.textContaining('${Strings.save} · 02:0'), findsOneWidget);
    });

    testWidgets('a member who is gone leads to the list', (tester) async {
      final app = await openWith(tester, http()..permissions = null);
      expect(app.path, AppRoutes.servers);
      expect(find.text(Strings.errorNoAccess), findsOneWidget);
    });
  });
}
