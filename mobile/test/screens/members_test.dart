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

void main() {
  Future<TestApp> open(WidgetTester tester, {String userId = ownerId}) async {
    final app = await TestApp.start(
      tester,
      session: TestSession.verified,
      userId: userId,
    );
    await app.go(AppRoutes.server(homeServer));
    await app.push(AppRoutes.members(homeServer));
    return app;
  }

  String roleOf(WidgetTester tester, String name) => tester
      .widgetList<MemberRow>(find.byType(MemberRow))
      .singleWhere((row) => row.name == name)
      .role!;

  Object? storedRole(TestApp app, String userId) =>
      app.backend!.memberOf(homeServer, userId)?['role'];

  group('who may change whom', () {
    testWidgets('the owner may give every role but their own', (tester) async {
      final app = await open(tester);
      expect(find.byType(MemberRow), findsNWidgets(4));

      await app.tap(ownerName);
      expect(find.text(Strings.selectedMember(ownerName)), findsNothing);

      for (final name in [adminName, operatorName, viewerName]) {
        await app.tap(name);
        expect(find.text(Strings.selectedMember(name)), findsOneWidget);
        expect(app.chips, ['Yönetici', 'Operatör', 'İzleyici']);
        expect(app.selectedChip, roleOf(tester, name));
      }
    });

    testWidgets('an admin may not give or change the role of an admin', (
      tester,
    ) async {
      final app = await open(tester, userId: adminId);
      for (final name in [ownerName, adminName]) {
        await app.tap(name);
        expect(find.byType(AppFilterChip), findsNothing);
      }
      for (final name in [operatorName, viewerName]) {
        await app.tap(name);
        expect(app.chips, ['Operatör', 'İzleyici']);
      }
    });

    testWidgets('an operator is told that it is not allowed', (tester) async {
      final app = await TestApp.start(
        tester,
        session: TestSession.verified,
        userId: operatorId,
      );
      await app.go(AppRoutes.members(homeServer));
      expect(find.text(Strings.membersFailed), findsOneWidget);
      expect(
        find.text(documentedErrorMessages()['forbidden']!),
        findsOneWidget,
      );
      expect(find.byType(MemberRow), findsNothing);
    });
  });

  group('the role', () {
    testWidgets('changes at once when nothing is lost', (tester) async {
      final app = await open(tester);
      await app.tap(viewerName);
      expect(find.text(Strings.editPermissions), findsNothing);

      await app.tapChip(Strings.roleOperator);
      expect(find.byType(GlassDialog), findsNothing);
      expect(find.text(Strings.roleUpdated), findsOneWidget);
      expect(storedRole(app, viewerId), 'operator');
      expect(roleOf(tester, viewerName), Strings.roleOperator);
      expect(find.text(Strings.editPermissions), findsOneWidget);
      expect(find.text('0 servis'), findsOneWidget);
    });

    testWidgets('of an operator changes after a question', (tester) async {
      final app = await open(tester);
      await app.tap(operatorName);
      expect(find.text('2 servis'), findsOneWidget);

      await app.tapChip(Strings.roleViewer);
      expect(find.text(Strings.changeRoleTitle), findsOneWidget);
      expect(
        find.text('$operatorName için ayarlanmış servis izinleri silinir.'),
        findsOneWidget,
      );
      await app.tap(Strings.cancel);
      expect(storedRole(app, operatorId), 'operator');
      expect(app.selectedChip, Strings.roleOperator);

      await app.tapChip(Strings.roleViewer);
      await app.tap(Strings.change);
      expect(storedRole(app, operatorId), 'viewer');
      expect(app.selectedChip, Strings.roleViewer);
      expect(find.text(Strings.editPermissions), findsNothing);
    });

    testWidgets('of an admin warns about their invites', (tester) async {
      final app = await open(tester);
      await app.tap(adminName);
      await app.tapChip(Strings.roleOperator);
      expect(
        find.text(
          '$adminName tarafından oluşturulan etkin davetler iptal edilir.',
        ),
        findsOneWidget,
      );
      await app.tap(Strings.change);
      expect(storedRole(app, adminId), 'operator');
    });

    testWidgets('that a member has already is not sent', (tester) async {
      final http = ServerHttp(
        servers: [serverJson('s1')],
        members: [memberJson('m1')],
      );
      final app = await TestApp.start(
        tester,
        session: TestSession.verified,
        http: http,
      );
      await app.go(AppRoutes.members('s1'));
      await app.tap('Emre Tiryaki');
      await app.tapChip(Strings.roleOperator);
      expect(find.byType(GlassDialog), findsNothing);
      expect(http.calls.where((call) => call.startsWith('PATCH')), isEmpty);
    });
  });

  testWidgets('a member is removed after a question', (tester) async {
    final app = await open(tester);
    await app.tap(operatorName);
    await app.tap(Strings.removeMember);
    expect(find.text('$operatorName çıkarılsın mı?'), findsOneWidget);
    expect(find.text(Strings.removeMemberText), findsOneWidget);
    await app.tap(Strings.cancel);
    expect(storedRole(app, operatorId), 'operator');

    await app.tap(Strings.removeMember);
    await app.tap(Strings.remove);
    expect(storedRole(app, operatorId), isNull);
    expect(find.text(Strings.memberRemoved), findsOneWidget);
    expect(find.text(operatorName), findsNothing);
    expect(find.byType(AppFilterChip), findsNothing);
  });

  testWidgets('a removed member goes before the server is loaded again', (
    tester,
  ) async {
    final http = ServerHttp(
      servers: [serverJson('s1')],
      members: [memberJson('m1')],
    );
    final app = await TestApp.start(
      tester,
      session: TestSession.verified,
      http: http,
    );
    await app.go(AppRoutes.members('s1'));
    await app.tap('Emre Tiryaki');
    await app.tap(Strings.removeMember);
    http
      ..on['DELETE /servers/s1/members/m1'] = ((_) =>
          ResponseBody.fromString('', 204))
      ..on['GET /servers/s1'] = (_) => Completer<ResponseBody>().future;
    await tester.tap(find.text(Strings.remove));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(Strings.memberRemoved), findsOneWidget);
    expect(find.text('Emre Tiryaki'), findsNothing);
  });

  testWidgets('the section is scrolled into view', (tester) async {
    final app = await TestApp.start(
      tester,
      session: TestSession.verified,
      http: ServerHttp(
        servers: [serverJson('s1')],
        members: [
          for (var i = 0; i < 20; i++) memberJson('m$i', name: 'Üye $i'),
        ],
      ),
    );
    await app.go(AppRoutes.members('s1'));
    await app.tap('Üye 0');
    expect(app.chip(Strings.roleOperator).hitTestable(), findsOneWidget);
  });

  testWidgets('landscape keeps the invite button in the header row', (
    tester,
  ) async {
    final app = await TestApp.start(
      tester,
      session: TestSession.verified,
      size: landscape,
    );
    await app.go(AppRoutes.members(homeServer));
    expect(find.text(Strings.inviteMember).hitTestable(), findsOneWidget);
    await app.tap(Strings.inviteMember);
    expect(app.path, AppRoutes.createInvite(homeServer));
  });

  testWidgets('permissions saved on screen 13 are counted here', (
    tester,
  ) async {
    final app = await open(tester);
    await app.tap(operatorName);
    await app.tap(Strings.editPermissions);
    expect(app.path, AppRoutes.servicePermissions(homeServer, operatorId));
    await app.toggle('nextcloud', Strings.rightLogs);
    await app.tap(Strings.save);
    await app.back();
    expect(app.path, AppRoutes.members(homeServer));
    expect(find.text('3 servis'), findsOneWidget);
  });

  group('errors', () {
    final messages = documentedErrorMessages();
    final statuses = documentedErrorCodes();

    for (final (endpoint, send) in <(String, Future<void> Function(TestApp))>[
      (
        'PATCH /servers/{id}/members/{user_id}',
        (app) => app.tapChip(Strings.roleOperator),
      ),
      (
        'DELETE /servers/{id}/members/{user_id}',
        (app) async {
          await app.tap(Strings.removeMember);
          await app.tap(Strings.remove);
        },
      ),
    ]) {
      final call = endpoint
          .replaceAll('{id}', 's1')
          .replaceAll('{user_id}', 'm1');
      for (final code in {
        ...documentedErrorsOf(endpoint),
        'forbidden',
        'not_found',
        'internal',
        'rate_limited',
      }) {
        testWidgets('$endpoint, $code has its message', (tester) async {
          final http =
              ServerHttp(
                  servers: [serverJson('s1')],
                  members: [memberJson('m1', role: 'viewer')],
                )
                ..on[call] = (_) => errorAnswer(
                  statuses[code]!,
                  code,
                  message: messages[code]!,
                );
          final app = await TestApp.start(
            tester,
            session: TestSession.verified,
            http: http,
          );
          await app.go(AppRoutes.members('s1'));
          await app.tap('Emre Tiryaki');
          final loaded = http.count('GET /servers/s1/members');
          await send(app);

          expect(find.text(messages[code]!), findsOneWidget);
          expect(app.path, AppRoutes.members('s1'));
          expect(app.selectedChip, Strings.roleViewer);
          // The list was old when the backend refuses for one of these reasons.
          final isOld = const {
            'forbidden',
            'not_found',
            'role_ceiling',
            'owner_protected',
          }.contains(code);
          expect(
            http.count('GET /servers/s1/members'),
            isOld ? loaded + 1 : loaded,
          );
        });
      }
    }

    testWidgets('a lost membership leads to the list', (tester) async {
      final http = ServerHttp(
        servers: [serverJson('s1')],
        members: [memberJson('m1', role: 'viewer')],
      );
      http.on['PATCH /servers/s1/members/m1'] = (_) {
        http.on['GET /servers/s1'] = (_) => errorAnswer(404, 'not_found');
        http.on['GET /servers/s1/members'] = (_) =>
            errorAnswer(404, 'not_found');
        return errorAnswer(404, 'not_found');
      };
      final app = await TestApp.start(
        tester,
        session: TestSession.verified,
        http: http,
      );
      await app.go(AppRoutes.members('s1'));
      await app.tap('Emre Tiryaki');
      await app.tapChip(Strings.roleOperator);
      expect(app.path, AppRoutes.servers);
      expect(find.text(Strings.errorNoAccess), findsOneWidget);
    });
  });
}
