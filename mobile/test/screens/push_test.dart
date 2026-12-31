import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/providers/push_provider.dart';
import 'package:serverhelm/services/push_service.dart';
import 'package:serverhelm/services/session.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/alert_scenes.dart';
import '../support/auth_steps.dart';
import '../support/fake_api.dart';
import '../support/fake_http.dart';
import '../support/fake_push.dart';
import '../support/server_http.dart';
import '../support/test_app.dart';

/// Push messages, from the token of the device to the open alert.
void main() {
  ServerHttp backend() =>
      ServerHttp(servers: [serverJson('s1')], alerts: [alertJson('a1')])
        ..on['POST /auth/logout'] = (_) => jsonAnswer(204, null);

  /// The tokens that the backend got, in order.
  List<Object?> registered(ServerHttp http) => [
    for (final body in http.bodies('POST /devices')) body['fcm_token'],
  ];

  Future<TestApp> start(
    WidgetTester tester, {
    TestSession session = TestSession.verified,
    ServerHttp? http,
    required FakePush push,
    FakePermission? permission,
  }) => TestApp.start(
    tester,
    session: session,
    http: http,
    push: push,
    permission: permission,
  );

  group('the token', () {
    testWidgets('is registered at the start of the app', (tester) async {
      final http = backend();
      await start(tester, http: http, push: FakePush());
      expect(http.bodies('POST /devices'), [
        {'fcm_token': 'test-device-1', 'platform': 'android'},
      ]);
    });

    testWidgets('is registered after signing in, for the new user', (
      tester,
    ) async {
      final http = backend();
      final push = FakePush();
      final app = await start(
        tester,
        session: TestSession.signedOut,
        http: http,
        push: push,
      );
      expect(http.count('POST /devices'), 0);
      expect(push.calls, isNot(contains('token')));

      await app.signIn();
      expect(registered(http), ['test-device-1']);
      await app.signOut();
      await app.signIn(id: viewerId);
      expect(registered(http), ['test-device-1', 'test-device-2']);
    });

    testWidgets('waits until the address is verified', (tester) async {
      final push = FakePush();
      final permission = FakePermission(allowed: false);
      final app = await start(
        tester,
        session: TestSession.signedOut,
        push: push,
        permission: permission,
      );
      await app.tap(Strings.toRegister);
      await app.register();
      expect(app.path, AppRoutes.verifyEmail);
      expect(app.backend!.devices, isEmpty);
      expect(permission.questions, 0);
      await app.enterCode('123456');
      expect(app.path, isNot(AppRoutes.verifyEmail));
      expect(app.backend!.devices.keys, ['test-device-1']);
      expect(permission.questions, 1);
    });

    testWidgets('is registered again when it changes', (tester) async {
      final http = backend();
      final push = FakePush();
      final app = await start(tester, http: http, push: push);
      push.renew('test-device-new');
      await app.settle();
      expect(registered(http), ['test-device-1', 'test-device-new']);

      // Signing out names the last one.
      await app.go(AppRoutes.settings);
      await app.tapButton(Strings.signOut);
      await app.tapButton(Strings.signOut);
      expect(
        http.bodies('POST /auth/logout').single['fcm_token'],
        'test-device-new',
      );
      // Nobody is signed in: nothing to register.
      push.renew('test-device-later');
      await app.settle();
      expect(http.count('POST /devices'), 2);
    });

    testWidgets('is deleted when the session ends in any way', (tester) async {
      final push = FakePush();
      final app = await start(tester, push: push);
      await app.signOut(SessionEndReason.expired);
      expect(push.current, isNull);
      expect(push.calls.last, 'deleteToken');
    });

    testWidgets('is tried again when the app comes back', (tester) async {
      final http = backend()..on['POST /devices'] = noConnection;
      final app = await start(tester, http: http, push: FakePush());
      expect(http.count('POST /devices'), 1);
      // Nobody is told.
      expect(find.byType(GlassSnackbar), findsNothing);
      http.on.remove('POST /devices');
      await app.sleep(const Duration(minutes: 1));
      await app.settle();
      expect(http.count('POST /devices'), 2);
      // Once is enough.
      await app.sleep(const Duration(minutes: 1));
      await app.settle();
      expect(http.count('POST /devices'), 2);
    });

    testWidgets('that has changed is tried again too', (tester) async {
      final http = backend();
      final push = FakePush();
      final app = await start(tester, http: http, push: push);
      http.on['POST /devices'] = noConnection;
      push.renew('test-device-new');
      await app.settle();
      http.on.remove('POST /devices');
      await app.sleep(const Duration(minutes: 1));
      await app.settle();
      expect(registered(http), [
        'test-device-1',
        'test-device-new',
        'test-device-new',
      ]);
    });

    testWidgets('that Google does not give is no error', (tester) async {
      final push = FakePush()..onToken = () async => throw Exception('test');
      final app = await start(tester, push: push);
      expect(tester.takeException(), isNull);
      expect(app.path, AppRoutes.home);
      push.onToken = null;
      await app.sleep(const Duration(minutes: 1));
      await app.settle();
      expect(app.backend!.devices, hasLength(1));
    });

    testWidgets('of a quick change of users belongs to the second one', (
      tester,
    ) async {
      final http = backend();
      final push = FakePush();
      final slow = Completer<ResponseBody>();
      http.on['POST /devices'] = (_) => slow.future;
      final app = await start(tester, http: http, push: push);
      http.on.remove('POST /devices');
      await app.signOut();
      await app.signIn(id: viewerId);
      slow.complete(jsonAnswer(204, null));
      await app.settle();
      expect(push.current, isNotNull);
      expect(registered(http).last, push.current);
      expect(
        http.requests.lastWhere((it) => it.call == 'POST /devices').token,
        'Bearer test-access-$viewerId',
      );
    });
  });

  testWidgets('a build without Firebase is silent', (tester) async {
    final push = FakePush(available: false);
    final permission = FakePermission(allowed: false);
    final http = backend();
    final app = await start(
      tester,
      http: http,
      push: push,
      permission: permission,
    );
    await app.sleep(const Duration(minutes: 1));
    await app.go(AppRoutes.settings);
    expect(app.container.read(pushProvider), isFalse);
    expect(find.text(Strings.notificationsOff), findsNothing);
    await app.tapButton(Strings.signOut);
    await app.tapButton(Strings.signOut);
    expect(push.calls, ['start']);
    expect(permission.questions, 0);
    expect(http.count('POST /devices'), 0);
    expect(
      http.bodies('POST /auth/logout').single,
      isNot(contains('fcm_token')),
    );
  });

  group('the permission', () {
    testWidgets('is asked for once per sign-in', (tester) async {
      final permission = FakePermission(allowed: false, grants: false);
      final app = await start(tester, push: FakePush(), permission: permission);
      expect(permission.questions, 1);
      await app.sleep(const Duration(minutes: 1));
      await app.settle();
      expect(permission.questions, 1);
      // Without it the token is registered all the same.
      expect(app.backend!.devices, hasLength(1));
    });

    testWidgets('is not asked for when it is there', (tester) async {
      final permission = FakePermission();
      await start(tester, push: FakePush(), permission: permission);
      expect(permission.questions, 0);
    });
  });

  group('a message', () {
    testWidgets('that arrives in the open app is shown there', (tester) async {
      final http = backend();
      final push = FakePush();
      final app = await start(tester, http: http, push: push);
      await app.go(AppRoutes.alerts);
      http.alerts = [alertJson('a1'), alertJson('a2', title: 'RAM %88')];
      push.receive(cpuPush);
      await app.settle();
      expect(find.text('${cpuPush.title}\n${cpuPush.body}'), findsOneWidget);
      expect(app.path, AppRoutes.alerts);
      // The list does not wait for its next refresh.
      expect(find.text('RAM %88'), findsOneWidget);
    });

    testWidgets('that is tapped opens its alert over the page', (tester) async {
      final push = FakePush();
      final app = await start(tester, push: push);
      await app.go(AppRoutes.settings);
      push.open(cpuPush);
      await app.settle();
      expect(app.path, AppRoutes.alert(cpuAlert));
      // The same one again does not open it twice.
      push.open(cpuPush);
      await app.settle();
      await app.back();
      expect(app.path, AppRoutes.settings);
    });

    testWidgets('closes a dialog, but asks before changes are lost', (
      tester,
    ) async {
      final push = FakePush();
      final app = await start(tester, push: push);
      await app.go(AppRoutes.settings);
      await app.tapButton(Strings.signOut);
      push.open(cpuPush);
      await app.settle();
      expect(find.text(Strings.signOutText), findsNothing);
      expect(app.path, AppRoutes.alert(cpuAlert));
      await app.back();

      await app.tapCentered(find.text(Strings.editProfile));
      await app.enter(Strings.displayName, 'Yeni Ad');
      push.open(cpuPush);
      await app.settle();
      expect(find.text(Strings.discardTitle), findsOneWidget);
    });

    testWidgets('that starts the app leads to its alert', (tester) async {
      final app = await start(tester, push: FakePush(launch: cpuPush));
      expect(app.path, AppRoutes.alert(cpuAlert));
      await tester.tap(find.bySemanticsLabel(Strings.back));
      await app.settle();
      expect(app.path, AppRoutes.alerts);
    });

    testWidgets('waits for the sign-in', (tester) async {
      final app = await start(
        tester,
        session: TestSession.signedOut,
        push: FakePush(launch: cpuPush),
      );
      expect(app.path, AppRoutes.login);
      await app.logIn();
      expect(app.path, AppRoutes.alert(cpuAlert));

      // Only once.
      await app.signOut();
      await app.signIn(id: viewerId);
      expect(app.path, AppRoutes.home);
    });

    testWidgets('of the last user is not shown to the next one', (
      tester,
    ) async {
      final push = FakePush();
      final app = await start(tester, push: push);
      await app.signOut();
      push.receive(cpuPush);
      await app.settle();
      expect(find.byType(GlassSnackbar), findsNothing);
      expect(app.path, AppRoutes.login);
    });
  });

  group('the content of a message', () {
    const id = '80000000-0000-0000-0000-000000000001';

    PushMessage? parse(Map<String, Object?> data) =>
        parsePush(title: 'CPU %92', body: 'Ev Sunucusu', data: data);

    test('names an alert', () {
      final message = parse({'type': 'alert', 'alert_id': id})! as AlertPush;
      expect(message.alertId, id);
      expect((message.title, message.body), ('CPU %92', 'Ev Sunucusu'));
      final empty =
          parsePush(
                title: null,
                body: null,
                data: {'type': 'alert', 'alert_id': id},
              )!
              as AlertPush;
      expect((empty.title, empty.body), ('', ''));
    });

    test('of another kind is left out', () {
      expect(parse({}), isNull);
      expect(parse({'type': 'alert'}), isNull);
      expect(parse({'type': 'news', 'alert_id': id}), isNull);
      expect(parse({'type': 'alert', 'alert_id': '../settings'}), isNull);
      expect(parse({'type': 'alert', 'alert_id': '$id/x'}), isNull);
      expect(parse({'type': 'alert', 'alert_id': 5}), isNull);
    });
  });
}
