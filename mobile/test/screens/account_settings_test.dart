import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/config.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/services/session.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/alert_scenes.dart';
import '../support/app.dart';
import '../support/auth_steps.dart';
import '../support/fake_api.dart';
import '../support/fake_http.dart';
import '../support/fake_push.dart';
import '../support/server_http.dart';
import '../support/settings_scenes.dart';
import '../support/sharing_scenes.dart';
import '../support/test_app.dart';

const _general = 'PUT /me/notification-preferences';
const _server = 'PUT /me/notification-preferences/servers/s1';
const _reset = 'DELETE /me/notification-preferences/servers/s1';
const _password = 'POST /me/password';
const _delete = 'POST /me/delete';

/// 17. "Bildirimler", "Hesap" and signing out.
void main() {
  Future<(TestApp, ServerHttp)> open(
    WidgetTester tester, {
    Map<String, Object?>? general,
    Map<String, Object?>? own,
    Map<String, Answer> on = const {},
    FakePush? push,
  }) async {
    final http = ServerHttp(servers: [serverJson('s1')])
      ..preferences = {
        'general': general ?? preferenceJson(),
        'servers': [
          if (own != null)
            {'server_id': 's1', 'server_name': 'Ev Sunucusu', ...own},
        ],
      };
    http.on.addAll({
      _general: (request) => jsonAnswer(200, request.data),
      _server: (request) => jsonAnswer(200, request.data),
      _reset: (_) => jsonAnswer(204, null),
      ...on,
    });
    final app = await openWith(
      tester,
      portrait,
      http,
      AppRoutes.settings,
      push: push,
    );
    return (app, http);
  }

  group('the switches', () {
    testWidgets('send the whole preference with its time zone', (tester) async {
      final (app, http) = await open(tester);
      await app.tapToggle(Strings.pushAlerts);
      await app.tapToggle(Strings.quietHours);
      expect(http.bodies(_general), [
        preferenceJson(push: false),
        preferenceJson(push: false, start: '23:00', end: '07:00'),
      ]);
      expect(app.toggleRow(Strings.pushAlerts).value, isFalse);
      expect(app.toggleRow(Strings.quietHours).value, isTrue);
    });

    testWidgets('own quiet hours come back after they were off', (
      tester,
    ) async {
      final (app, http) = await open(
        tester,
        general: preferenceJson(start: '22:15', end: '06:30'),
      );
      expect(app.toggleRow(Strings.quietHours).description, '22:15-06:30');
      await app.tapToggle(Strings.quietHours);
      expect(app.toggleRow(Strings.quietHours).description, '22:15-06:30');
      await app.tapToggle(Strings.quietHours);
      expect(http.bodies(_general), [
        preferenceJson(),
        preferenceJson(start: '22:15', end: '06:30'),
      ]);
    });

    testWidgets('wait for each other', (tester) async {
      final answer = Completer<ResponseBody>();
      final (app, http) = await open(
        tester,
        on: {_general: (_) => answer.future},
      );
      await app.tapToggle(Strings.pushAlerts);
      expect(app.toggleRow(Strings.pushAlerts).value, isFalse);
      expect(app.toggleRow(Strings.quietHours).onChanged, isNull);
      await app.tapToggle(Strings.quietHours);
      expect(http.count(_general), 1);
      answer.complete(jsonAnswer(200, preferenceJson(push: false)));
      await app.settle();
      expect(app.toggleRow(Strings.quietHours).onChanged, isNotNull);
    });

    testWidgets('go back after an error', (tester) async {
      final (app, _) = await open(tester, on: {_general: noConnection});
      await app.tapToggle(Strings.pushAlerts);
      expect(find.text(Strings.errorNetwork), findsOneWidget);
      expect(app.toggleRow(Strings.pushAlerts).value, isTrue);
    });

    testWidgets('an error of the section has another try', (tester) async {
      final (app, http) = await open(
        tester,
        on: {'GET /me/notification-preferences': noConnection},
      );
      expect(find.text(Strings.preferencesFailed), findsOneWidget);
      // The rest of the page still works.
      expect(find.text(Strings.editProfile), findsOneWidget);
      http.on.remove('GET /me/notification-preferences');
      await app.tap(Strings.retry);
      expect(app.toggleRow(Strings.pushAlerts).value, isTrue);
    });
  });

  group('the sheet of the preferences', () {
    Future<void> openSheet(TestApp app) =>
        app.tapCentered(find.text(Strings.notificationPreferences));

    bool isOpen() => find.byType(GlassSheet).evaluate().isNotEmpty;

    testWidgets('changes the kinds of the general preference', (tester) async {
      final (app, http) = await open(tester);
      await openSheet(app);
      expect(app.selectedChip, Strings.preferenceGeneral);
      expect(find.text(Strings.serverPreference), findsNothing);
      await app.tapToggle('RAM');
      await app.tapToggle('Servis durdu');
      await app.tapButton(Strings.save);
      expect(isOpen(), isFalse);
      expect(find.text(Strings.preferencesSaved), findsOneWidget);
      final sent = http.bodies(_general).single;
      expect(
        sent['alert_kinds'],
        unorderedEquals(['cpu', 'disk', 'service_down']),
      );
      expect(sent['timezone'], 'Europe/Berlin');

      await openSheet(app);
      expect(app.toggleRow('RAM').value, isFalse);
      expect(app.toggleRow('Servis durdu').value, isTrue);
    });

    testWidgets('gives a server its own preference and takes it back', (
      tester,
    ) async {
      final (app, http) = await open(tester);
      await openSheet(app);
      await app.tapChip('Ev Sunucusu');
      expect(app.toggleRow(Strings.serverPreference).value, isFalse);
      // It follows the general one, so there is nothing to choose.
      expect(find.widgetWithText(ToggleRow, 'CPU'), findsNothing);
      await app.tapToggle(Strings.serverPreference);
      expect(app.toggleRow('CPU').value, isTrue);
      await app.tapToggle('CPU');
      await app.tapButton(Strings.save);
      expect(http.bodies(_server), [
        preferenceJson(kinds: ['mem', 'disk']),
      ]);
      expect(http.count(_general), 0);

      await openSheet(app);
      await app.tapChip('Ev Sunucusu');
      expect(app.toggleRow('CPU').value, isFalse);
      await app.tapToggle(Strings.serverPreference);
      await app.tapButton(Strings.save);
      expect(http.count(_reset), 1);
      await openSheet(app);
      await app.tapChip('Ev Sunucusu');
      expect(app.toggleRow(Strings.serverPreference).value, isFalse);
    });

    testWidgets('sends nothing without a change', (tester) async {
      final (app, http) = await open(tester);
      await openSheet(app);
      await app.tapChip('Ev Sunucusu');
      // On and off again: there is nothing to delete.
      await app.tapToggle(Strings.serverPreference);
      await app.tapToggle(Strings.serverPreference);
      await app.tapButton(Strings.save);
      expect(isOpen(), isFalse);
      expect(find.text(Strings.preferencesSaved), findsNothing);
      expect(http.count(_reset) + http.count(_server), 0);
    });

    testWidgets('asks before changes are lost', (tester) async {
      final (app, _) = await open(tester);
      await openSheet(app);
      await app.tapToggle('CPU');
      await app.tapChip('Ev Sunucusu');
      expect(find.text(Strings.discardTitle), findsOneWidget);
      await app.tapButton(Strings.cancel);
      expect(app.selectedChip, Strings.preferenceGeneral);
      expect(app.toggleRow('CPU').value, isFalse);
      await app.tapChip('Ev Sunucusu');
      await app.tapButton(Strings.delete);
      expect(app.selectedChip, 'Ev Sunucusu');
      await app.tapChip(Strings.preferenceGeneral);
      expect(app.toggleRow('CPU').value, isTrue);
      await app.tapToggle('CPU');
      await app.back();
      expect(find.text(Strings.discardTitle), findsOneWidget);
    });

    testWidgets('times are chosen on a dial of 24 hours', (tester) async {
      final (app, http) = await open(tester);
      await openSheet(app);
      await app.tapToggle(Strings.quietHours);
      expect(find.text('23:00'), findsOneWidget);
      await app.tapCentered(find.text(Strings.quietStart));
      tester
          .widget<CupertinoDatePicker>(find.byType(CupertinoDatePicker))
          .onDateTimeChanged(DateTime(2015, 1, 1, 0, 5));
      await app.tapButton(Strings.apply);
      expect(find.text('00:05'), findsOneWidget);
      await app.tapButton(Strings.save);
      expect(http.bodies(_general), [
        preferenceJson(start: '00:05', end: '07:00'),
      ]);
    });

    testWidgets('both times must differ', (tester) async {
      final (app, http) = await open(
        tester,
        general: preferenceJson(start: '07:00', end: '08:00'),
      );
      await openSheet(app);
      await app.tapCentered(find.text(Strings.quietEnd));
      tester
          .widget<CupertinoDatePicker>(find.byType(CupertinoDatePicker))
          .onDateTimeChanged(DateTime(2015, 1, 1, 7));
      await app.tapButton(Strings.apply);
      await app.tapButton(Strings.save);
      expect(find.text(Strings.errorQuietHours), findsOneWidget);
      expect(http.count(_general), 0);
    });

    testWidgets('a server that is gone closes it', (tester) async {
      final (app, _) = await open(
        tester,
        on: {
          _server: (_) =>
              errorAnswer(404, 'not_found', message: 'Kayıt bulunamadı.'),
        },
      );
      await openSheet(app);
      await app.tapChip('Ev Sunucusu');
      await app.tapToggle(Strings.serverPreference);
      await app.tapButton(Strings.save);
      expect(isOpen(), isFalse);
      expect(find.text('Kayıt bulunamadı.'), findsOneWidget);
      expect(app.path, AppRoutes.settings);
    });

    testWidgets('another error stays in it', (tester) async {
      final (app, _) = await open(tester, on: {_general: noConnection});
      await openSheet(app);
      await app.tapToggle('CPU');
      await app.tapButton(Strings.save);
      expect(isOpen(), isTrue);
      expect(find.text(Strings.errorNetwork), findsOneWidget);
      expect(app.toggleRow('CPU').value, isFalse);
    });
  });

  group('the profile', () {
    testWidgets('changes the name', (tester) async {
      final (app, http) = await open(
        tester,
        on: {
          'PATCH /me': (request) => jsonAnswer(
            200,
            userJson(name: (request.data as Map)['display_name'] as String),
          ),
        },
      );
      await app.tapCentered(find.text(Strings.editProfile));
      await app.enter(Strings.displayName, '  Derya Demir ');
      expect(find.text(Strings.emailFixed), findsOneWidget);
      await app.tapButton(Strings.save);
      expect(http.bodies('PATCH /me'), [
        {'display_name': 'Derya Demir'},
      ]);
      expect(find.byType(GlassSheet), findsNothing);
      expect(find.text(Strings.nameUpdated), findsOneWidget);
      expect(find.text('Derya Demir'), findsOneWidget);
      expect(find.text('DD'), findsOneWidget);
    });

    testWidgets('checks the name and shows errors at the field', (
      tester,
    ) async {
      final (app, http) = await open(tester, on: {'PATCH /me': noConnection});
      await app.tapCentered(find.text(Strings.editProfile));
      await app.enter(Strings.displayName, ' ');
      await app.tapButton(Strings.save);
      expect(http.count('PATCH /me'), 0);
      expect(find.byType(FieldError), findsOneWidget);
      await app.enter(Strings.displayName, 'Derya Demir');
      await app.tapButton(Strings.save);
      expect(find.text(Strings.errorNetwork), findsOneWidget);
      await app.back();
      expect(find.text(Strings.discardTitle), findsOneWidget);
    });
  });

  group('the password', () {
    AppButton save(WidgetTester tester) =>
        tester.widget(find.widgetWithText(AppButton, Strings.updatePassword));

    testWidgets('is changed', (tester) async {
      final (app, http) = await open(
        tester,
        on: {_password: (_) => jsonAnswer(204, null)},
      );
      await app.tapCentered(find.text(Strings.changePassword));
      expect(save(tester).onPressed, isNull);
      await app.changePassword(
        current: 'test-password-1',
        fresh: 'test-password-2',
      );
      expect(http.bodies(_password), [
        {
          'current_password': 'test-password-1',
          'new_password': 'test-password-2',
        },
      ]);
      expect(find.byType(GlassSheet), findsNothing);
      expect(find.text(Strings.passwordChanged), findsOneWidget);
      expect(app.path, AppRoutes.settings);

      // Nothing of it stays.
      await app.tapCentered(find.text(Strings.changePassword));
      for (final field in tester.widgetList<EditableText>(
        find.byType(EditableText),
      )) {
        expect(field.controller.text, isEmpty);
      }
    });

    testWidgets('needs 10 characters twice', (tester) async {
      final (app, _) = await open(tester);
      await app.tapCentered(find.text(Strings.changePassword));
      await app.enter(Strings.currentPassword, 'x');
      await app.enter(Strings.newPassword, 'test-pass');
      await app.enter(Strings.confirmNewPassword, 'test-pass');
      expect(save(tester).onPressed, isNull);
      await app.enter(Strings.newPassword, 'test-password');
      expect(save(tester).onPressed, isNull);
      await app.enter(Strings.confirmNewPassword, 'test-password');
      expect(save(tester).onPressed, isNotNull);
    });

    testWidgets('a wrong one is no end of the session', (tester) async {
      final (app, http) = await open(
        tester,
        on: {
          _password: (_) => errorAnswer(
            401,
            'invalid_credentials',
            message: 'Mevcut parola hatalı.',
          ),
        },
      );
      await app.tapCentered(find.text(Strings.changePassword));
      await app.changePassword(
        current: 'test-password-1',
        fresh: 'test-password-2',
      );
      expect(find.text('Mevcut parola hatalı.'), findsOneWidget);
      expect(find.byType(GlassSheet), findsOneWidget);
      expect(http.count(_password), 1);
      expect(http.count('POST /auth/refresh'), 0);
      expect(app.session.state.value, isA<SignedIn>());

      await app.enter(Strings.currentPassword, 'test-password-3');
      expect(find.text('Mevcut parola hatalı.'), findsNothing);
    });
  });

  group('deleting the account', () {
    AppButton button(WidgetTester tester) =>
        tester.widget(find.widgetWithText(AppButton, Strings.deleteAccount));

    Future<(TestApp, ServerHttp)> openSheet(
      WidgetTester tester,
      Answer answer, {
      FakePush? push,
    }) async {
      final (app, http) = await open(tester, on: {_delete: answer}, push: push);
      await app.tapCentered(find.text(Strings.deleteAccount));
      return (app, http);
    }

    testWidgets('takes the password and ends on the login screen', (
      tester,
    ) async {
      final push = FakePush();
      final (app, http) = await openSheet(
        tester,
        (_) => jsonAnswer(204, null),
        push: push,
      );
      expect(button(tester).onPressed, isNull);
      await app.deleteAccount('test-password-1');
      expect(http.bodies(_delete), [
        {'password': 'test-password-1'},
      ]);
      expect(app.path, AppRoutes.login);
      expect(find.byType(GlassSheet), findsNothing);
      expect(find.text(Strings.accountDeleted), findsOneWidget);
      expect(app.session.state.value, isA<SignedOut>());
      // There is no session left to end, and no push comes any more.
      expect(http.count('POST /auth/logout'), 0);
      expect(push.current, isNull);
      await app.back();
      expect(app.path, isNot(AppRoutes.settings));
      await app.sleep(const Duration(seconds: 10));
      await app.settle();
    });

    testWidgets('a wrong password stays in the sheet', (tester) async {
      final (app, http) = await openSheet(
        tester,
        (_) =>
            errorAnswer(401, 'invalid_credentials', message: 'Parola hatalı.'),
      );
      await app.deleteAccount('x');
      expect(find.text('Parola hatalı.'), findsOneWidget);
      expect(http.count('POST /auth/refresh'), 0);
      expect(app.session.state.value, isA<SignedIn>());
      await app.enter(Strings.password, 'xy');
      expect(find.text('Parola hatalı.'), findsNothing);

      // Nothing of it stays.
      await app.back();
      await app.tapCentered(find.text(Strings.deleteAccount));
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        isEmpty,
      );
    });

    testWidgets('an owner is sent to the servers', (tester) async {
      final (app, _) = await openSheet(
        tester,
        (_) => errorAnswer(409, 'owned_servers_exist'),
      );
      expect(find.text(Strings.ownedServersTitle), findsNothing);
      await app.deleteAccount('test-password-1');
      expect(find.text(Strings.ownedServersTitle), findsOneWidget);
      await app.tapButton(Strings.toServers);
      expect(find.byType(GlassSheet), findsNothing);
      expect(app.path, AppRoutes.servers);
    });

    testWidgets('the way to the servers is visible on a low screen', (
      tester,
    ) async {
      final (app, _) = await openSheet(
        tester,
        (_) => errorAnswer(409, 'owned_servers_exist'),
      );
      tester.view.physicalSize = landscape * tester.view.devicePixelRatio;
      await app.settle();
      await app.deleteAccount('test-password-1');
      expect(
        find.text(Strings.ownedServersTitle).hitTestable(),
        findsOneWidget,
      );
      expect(find.text(Strings.toServers).hitTestable(), findsOneWidget);
    });

    testWidgets('too many tries close the button for a while', (tester) async {
      final (app, _) = await openSheet(
        tester,
        (_) => errorAnswer(429, 'rate_limited', headers: {'retry-after': '60'}),
      );
      await app.deleteAccount('test-password-1');
      expect(
        tester
            .widget<AppButton>(
              find.descendant(
                of: find.byType(SubmitButton),
                matching: find.byType(AppButton),
              ),
            )
            .onPressed,
        isNull,
      );
      await tester.pump(const Duration(seconds: 60));
      await app.settle();
      expect(button(tester).onPressed, isNotNull);
    });

    testWidgets('keeps the password when the phone is turned', (tester) async {
      final (app, _) = await openSheet(tester, (_) => jsonAnswer(204, null));
      await app.enter(Strings.password, 'test-password-1');
      tester.view.physicalSize = landscape * tester.view.devicePixelRatio;
      await app.settle();
      expect(button(tester).onPressed, isNotNull);
      tester.view.physicalSize = portrait * tester.view.devicePixelRatio;
      await app.settle();
      expect(button(tester).onPressed, isNotNull);
    });

    testWidgets('is sent once', (tester) async {
      final answer = Completer<ResponseBody>();
      final (app, http) = await openSheet(tester, (_) => answer.future);
      await app.enter(Strings.password, 'test-password-1');
      final tap = button(tester).onPressed!;
      tap();
      tap();
      await tester.pump();
      expect(button(tester).busy, isTrue);
      answer.complete(jsonAnswer(204, null));
      await app.settle();
      expect(http.count(_delete), 1);
      expect(app.path, AppRoutes.login);
      await app.sleep(const Duration(seconds: 10));
      await app.settle();
    });

    // The first answer got lost, so the account may be gone.
    testWidgets('another try after a lost answer signs out', (tester) async {
      final (app, http) = await openSheet(tester, noConnection);
      await app.deleteAccount('test-password-1');
      expect(find.text(Strings.errorNetwork), findsOneWidget);
      expect(app.session.state.value, isA<SignedIn>());
      http.on[_delete] = (_) => errorAnswer(401, 'account_disabled');
      await app.tapButton(Strings.deleteAccount);
      expect(app.path, AppRoutes.login);
      expect(find.text(Strings.accountDisabled), findsOneWidget);
      await app.sleep(const Duration(seconds: 10));
      await app.settle();
    });
  });

  group('signing out', () {
    testWidgets('asks first and names the device', (tester) async {
      final push = FakePush();
      final (app, http) = await open(
        tester,
        push: push,
        on: {'POST /auth/logout': (_) => jsonAnswer(204, null)},
      );
      await app.tapButton(Strings.signOut);
      expect(find.text(Strings.signOutText), findsOneWidget);
      await app.tapButton(Strings.cancel);
      expect(app.path, AppRoutes.settings);
      expect(http.count('POST /auth/logout'), 0);

      await app.tapButton(Strings.signOut);
      await app.tapButton(Strings.signOut);
      expect(app.path, AppRoutes.login);
      expect(http.bodies('POST /auth/logout'), [
        {'refresh_token': 'test-refresh-1', 'fcm_token': 'test-device-1'},
      ]);
      expect(push.current, isNull);
    });

    testWidgets('works without push and without a connection', (tester) async {
      final (app, http) = await open(
        tester,
        on: {'POST /auth/logout': noConnection},
      );
      await app.tapButton(Strings.signOut);
      await app.tapButton(Strings.signOut);
      expect(app.path, AppRoutes.login);
      expect(app.session.state.value, isA<SignedOut>());
      expect(http.bodies('POST /auth/logout').single.keys, ['refresh_token']);
    });
  });

  test('the version is the one of the app', () {
    final version = RegExp(
      r'^version: ([\d.]+)',
      multiLine: true,
    ).firstMatch(File('pubspec.yaml').readAsStringSync())![1];
    expect(appVersion, version);
  });

  testWidgets('the settings of Android are one tap away', (tester) async {
    final permission = FakePermission(allowed: false, grants: false);
    final app = await TestApp.start(
      tester,
      session: TestSession.verified,
      push: FakePush(),
      permission: permission,
    );
    await app.go(AppRoutes.settings);
    expect(find.text(Strings.notificationsOff), findsOneWidget);
    await app.tapButton(Strings.openSettings);
    expect(permission.settingsOpened, 1);
    permission.allowed = true;
    await app.sleep(const Duration(seconds: 10));
    await app.settle();
    expect(find.text(Strings.notificationsOff), findsNothing);
  });

  testWidgets('the next user sees no preference of the last one', (
    tester,
  ) async {
    final (app, http) = await open(tester);
    await app.tapToggle(Strings.pushAlerts);
    expect(app.toggleRow(Strings.pushAlerts).value, isFalse);
    await app.signOut();
    http.on['GET /me/notification-preferences'] = noConnection;
    await app.signIn(id: viewerId);
    await app.go(AppRoutes.settings);
    expect(find.text(Strings.preferencesFailed), findsOneWidget);
  });
}
