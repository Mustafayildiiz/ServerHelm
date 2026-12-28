import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/api_docs.dart';
import '../support/app.dart';
import '../support/auth_steps.dart';
import '../support/fake_api.dart';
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

  MemberRow row(WidgetTester tester, String name) => tester
      .widgetList<MemberRow>(find.byType(MemberRow))
      .singleWhere((row) => row.name == name);

  testWidgets('each member has a preset and a summary', (tester) async {
    await open(tester);
    expect(
      {
        for (final row in tester.widgetList<MemberRow>(find.byType(MemberRow)))
          row.name: (row.role, row.detail, row.isSelf, row.opens),
      },
      {
        ownerName: ('Sahip', 'Tüm yetkiler', true, false),
        adminName: ('Yönetici', 'Servisler ve üyeler', false, true),
        operatorName: ('Operatör', 'Özelleştirilmiş', false, true),
        viewerName: ('İzleyici', 'Yalnızca görür', false, true),
      },
    );
    expect(find.text('$ownerName (sen)'), findsOneWidget);
    expect(find.text(Strings.membersNote), findsOneWidget);
  });

  testWidgets('an operator with exactly the preset has no own summary', (
    tester,
  ) async {
    final app = await TestApp.start(
      tester,
      session: TestSession.verified,
      http: ServerHttp(
        servers: [serverJson('s1')],
        members: [
          memberJson('m1', values: {'customized': false}),
        ],
      ),
    );
    await app.go(AppRoutes.members('s1'));
    expect(row(tester, 'Emre Tiryaki').detail, 'Tüm servisler');
  });

  group('a tap', () {
    testWidgets('opens what the member may do', (tester) async {
      final app = await open(tester);
      for (final (name, id) in [
        (adminName, adminId),
        (operatorName, operatorId),
        (viewerName, viewerId),
      ]) {
        await app.tap(name);
        expect(app.path, AppRoutes.memberPermissions(homeServer, id));
        await app.back();
        expect(app.path, AppRoutes.members(homeServer));
      }
    });

    testWidgets('on oneself or the owner says why not', (tester) async {
      final app = await open(tester, userId: adminId);
      await app.tap(Strings.self(adminName));
      expect(find.text(Strings.notYourself), findsOneWidget);
      await app.tap(ownerName);
      expect(find.text(Strings.notTheOwner), findsOneWidget);
      expect(app.path, AppRoutes.members(homeServer));
    });

    testWidgets('on somebody with more permissions says why not', (
      tester,
    ) async {
      final app = await TestApp.start(
        tester,
        session: TestSession.verified,
        http: ServerHttp(
          servers: [serverJson('s1')],
          members: [
            memberJson('m1', role: 'admin', values: {'can_edit': false}),
          ],
        ),
      );
      await app.go(AppRoutes.members('s1'));
      expect(row(tester, 'Emre Tiryaki').opens, isFalse);
      await app.tap('Emre Tiryaki');
      expect(find.text(Strings.notThisMember), findsOneWidget);
      expect(app.path, AppRoutes.members('s1'));
    });
  });

  testWidgets('an operator is told that it is not allowed', (tester) async {
    final app = await TestApp.start(
      tester,
      session: TestSession.verified,
      userId: operatorId,
    );
    await app.go(AppRoutes.members(homeServer));
    expect(find.text(Strings.membersFailed), findsOneWidget);
    expect(find.text(documentedErrorMessages()['forbidden']!), findsOneWidget);
    expect(find.byType(MemberRow), findsNothing);
  });

  testWidgets('what is saved on screen 13 shows here', (tester) async {
    final app = await open(tester);
    await app.tap(viewerName);
    await app.pick(Strings.roleOperator);
    await app.tap(Strings.save);
    await app.back();
    expect(app.path, AppRoutes.members(homeServer));
    expect(row(tester, viewerName).role, 'Operatör');
    expect(row(tester, viewerName).detail, 'Tüm servisler');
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
}
