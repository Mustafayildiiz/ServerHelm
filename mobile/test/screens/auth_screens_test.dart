import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/services/secure_store.dart';
import 'package:serverhelm/services/session.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/app.dart';
import '../support/auth_steps.dart';
import '../support/fake_api.dart';
import '../support/fake_http.dart';
import '../support/test_app.dart';

const _address = 'yeni@serverhelm.test';

Future<TestApp> _registered(WidgetTester tester) async {
  final app = await TestApp.start(tester);
  await app.tap(Strings.toRegister);
  await app.register(email: _address);
  return app;
}

/// Answers a request when the test wants it.
class _HeldHttp extends FakeHttp {
  _HeldHttp(String call, {ResponseBody Function()? others})
    : super((_) => others?.call() ?? jsonAnswer(204, null)) {
    final other = answer;
    answer = (request) => '${request.method} ${request.path}' == call
        ? (held = Completer()).future
        : other(request);
  }

  late Completer<ResponseBody> held;
}

/// Like the storage of a phone, which takes some time.
class _SlowStore extends MemorySecureStore {
  @override
  Future<void> write(String key, String value) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await super.write(key, value);
  }
}

void main() {
  /// Lets a request start. The spinner turns, so `pumpAndSettle` would never end.
  Future<void> pumpBusy(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
  }

  bool hasFocus(WidgetTester tester, Finder field) => tester
      .widget<EditableText>(
        find.descendant(of: field, matching: find.byType(EditableText)),
      )
      .focusNode
      .hasFocus;

  bool isLocked(WidgetTester tester, Finder field) =>
      !tester.widget<TextField>(field).enabled!;

  AppButton button(WidgetTester tester, String label) =>
      tester.widget(find.widgetWithText(AppButton, label));

  List<String>? hints(WidgetTester tester, Finder field) =>
      tester.widget<TextField>(field).autofillHints?.toList();

  /// Whether the system was asked to save the typed password, in order.
  List<Object?> savedPasswords(WidgetTester tester) => [
    for (final call in tester.testTextInput.log)
      if (call.method == 'TextInput.finishAutofillContext') call.arguments,
  ];

  group('1. login', () {
    testWidgets('checks the fields first and then after every change', (
      tester,
    ) async {
      final http = FakeHttp((_) => jsonAnswer(200, authJson('1')));
      final app = await TestApp.start(tester, http: http);
      await app.enter(Strings.email, 'derya');
      expect(find.text(Strings.errorEmail), findsNothing);

      await app.tap(Strings.login);
      expect(find.text(Strings.errorEmail), findsOneWidget);
      expect(find.text(Strings.errorPasswordShort), findsOneWidget);
      expect(http.requests, isEmpty);

      await app.enter(Strings.email, 'derya@serverhelm.test');
      expect(find.text(Strings.errorEmail), findsNothing);
      expect(find.text(Strings.errorPasswordShort), findsOneWidget);
    });

    testWidgets('sends once, also with a double tap, and locks the form', (
      tester,
    ) async {
      final http = _HeldHttp('POST /auth/login');
      final app = await TestApp.start(tester, http: http);
      await app.enter(Strings.email, ' $ownerEmail ');
      await app.enter(Strings.password, ' $testPassword ');

      final login = find.widgetWithText(AppButton, Strings.login);
      await tester.tap(login);
      await tester.tap(login);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await pumpBusy(tester);
      expect(http.calls, ['POST /auth/login']);
      // Spaces belong to a password, but not to an address.
      expect(
        http.requests.single.body,
        allOf(
          containsPair('email', ownerEmail),
          containsPair('password', ' $testPassword '),
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(isLocked(tester, app.field(Strings.email)), isTrue);
      expect(isLocked(tester, app.field(Strings.password)), isTrue);

      http.held.complete(jsonAnswer(200, authJson('1')));
      await tester.pumpAndSettle();
      expect(app.path, AppRoutes.home);
    });

    testWidgets('the password can be shown', (tester) async {
      final app = await TestApp.start(tester);
      bool hidden() =>
          tester.widget<TextField>(app.field(Strings.password)).obscureText;
      expect(hidden(), isTrue);
      await tester.tap(find.bySemanticsLabel(Strings.showPassword));
      await tester.pump();
      expect(hidden(), isFalse);
      await tester.tap(find.bySemanticsLabel(Strings.hidePassword));
      await tester.pump();
      expect(hidden(), isTrue);
    });

    testWidgets('says once why the session ended', (tester) async {
      final app = await TestApp.start(tester, session: TestSession.verified);
      await app.signOut(SessionEndReason.accountDisabled);
      expect(find.text(Strings.accountDisabled), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text(Strings.accountDisabled), findsNothing);

      await app.go(AppRoutes.register);
      await app.go(AppRoutes.login);
      expect(find.text(Strings.accountDisabled), findsNothing);
    });

    for (final (size, name) in [
      (portrait, 'portrait'),
      (landscape, 'landscape'),
    ]) {
      testWidgets('"next" follows the order of the fields in $name', (
        tester,
      ) async {
        final app = await TestApp.start(tester, size: size);
        await app.go(AppRoutes.register);
        await tester.showKeyboard(app.field(Strings.displayName));
        for (final label in [Strings.email, Strings.password]) {
          await tester.testTextInput.receiveAction(TextInputAction.next);
          await tester.pump();
          expect(hasFocus(tester, app.field(label)), isTrue, reason: label);
        }
      });
    }

    testWidgets('typed values and focus survive a rotation', (tester) async {
      final app = await TestApp.start(tester);
      await app.enter(Strings.email, ownerEmail);
      await app.enter(Strings.password, testPassword);
      await tester.tap(find.bySemanticsLabel(Strings.showPassword));
      await tester.pump();

      setScreen(tester, landscape);
      await tester.pumpAndSettle();
      expect(find.text(ownerEmail), findsOneWidget);
      final password = tester.widget<TextField>(app.field(Strings.password));
      expect(password.controller!.text, testPassword);
      expect(password.obscureText, isFalse);
      expect(hasFocus(tester, app.field(Strings.password)), isTrue);
    });
  });

  group('autofill', () {
    testWidgets('fields tell the system what they hold', (tester) async {
      final app = await TestApp.start(tester);
      expect(hints(tester, app.field(Strings.email)), [
        AutofillHints.username,
        AutofillHints.email,
      ]);
      expect(hints(tester, app.field(Strings.password)), [
        AutofillHints.password,
      ]);

      await app.tap(Strings.toRegister);
      expect(hints(tester, app.field(Strings.displayName)), [
        AutofillHints.name,
      ]);
      expect(hints(tester, app.field(Strings.password)), [
        AutofillHints.newPassword,
      ]);

      await app.register(email: _address);
      expect(hints(tester, app.codeInput), [AutofillHints.oneTimeCode]);

      await app.openLink(resetLink);
      for (final label in [Strings.newPassword, Strings.confirmPassword]) {
        expect(hints(tester, app.field(label)), [AutofillHints.newPassword]);
      }
    });

    // The first call decides: it ends what the system knows about the typed values.
    testWidgets('a refused password is not saved', (tester) async {
      final app = await TestApp.start(tester);
      await app.logIn(email: _address);
      expect(savedPasswords(tester), isEmpty);
      await app.go(AppRoutes.register);
      expect(savedPasswords(tester), [false]);
    });

    testWidgets('an accepted password is saved, 1', (tester) async {
      final app = await TestApp.start(tester);
      await app.logIn();
      expect(savedPasswords(tester).first, isTrue);
    });

    testWidgets('an accepted password is saved, 2 above 1', (tester) async {
      final app = await TestApp.start(tester);
      await app.tap(Strings.toRegister);
      await app.register(email: _address);
      expect(app.path, AppRoutes.verifyEmail);
      expect(savedPasswords(tester).first, isTrue);
    });

    testWidgets('an accepted password is saved, 2 alone', (tester) async {
      final app = await TestApp.start(tester);
      await app.go(AppRoutes.register);
      tester.testTextInput.log.clear();
      await app.register(email: _address);
      expect(savedPasswords(tester).first, isTrue);
    });

    testWidgets('an accepted password is saved, 20 after 18 and 19', (
      tester,
    ) async {
      final app = await TestApp.start(tester);
      await app.enter(Strings.email, ownerEmail);
      await app.tap(Strings.forgotPassword);
      await app.tap(Strings.sendLink);
      await app.openLink(resetLink);
      tester.testTextInput.log.clear();
      await app.resetPassword();
      expect(app.path, AppRoutes.resetPasswordDone);
      expect(savedPasswords(tester).first, isTrue);
    });
  });

  group('18 and 19. reset link', () {
    testWidgets('19 counts down, sends again and starts over', (tester) async {
      final http = FakeHttp((_) => jsonAnswer(202, null));
      final app = await TestApp.start(tester, http: http);
      await app.enter(Strings.email, ownerEmail);
      await app.tap(Strings.forgotPassword);
      await app.tap(Strings.sendLink);
      // Neither the address in the route nor next to it.
      expect('${app.router.state.uri}', AppRoutes.forgotPasswordSent);
      expect(app.router.state.extra, isNull);
      expect(find.text('Tekrar gönder · 01:00'), findsOneWidget);

      await app.tap('Tekrar gönder · 01:00');
      expect(http.requests, hasLength(1));
      await app.sleep(const Duration(seconds: 45));
      expect(find.text('Tekrar gönder · 00:15'), findsOneWidget);
      await tester.pump(const Duration(seconds: 15));

      await tester.tap(find.text(Strings.sendAgain));
      await tester.tap(find.text(Strings.sendAgain));
      await tester.pumpAndSettle();
      expect(http.calls, [
        'POST /auth/forgot-password',
        'POST /auth/forgot-password',
      ]);
      expect(http.requests.last.body, {'email': ownerEmail});
      expect(find.text('Tekrar gönder · 01:00'), findsOneWidget);
    });

    testWidgets('19 opens the mail app only if there is one', (tester) async {
      final app = await TestApp.start(tester);
      await app.push(AppRoutes.forgotPasswordSent);
      expect(find.text(Strings.openEmailApp), findsNothing);
      await app.back();

      final calls = installEmailApp(tester);
      await app.push(AppRoutes.forgotPasswordSent);
      await app.tap(Strings.openEmailApp);
      expect(calls, ['isAvailable', 'open']);
    });

    testWidgets('18 leads back to the login', (tester) async {
      final app = await TestApp.start(tester);
      await app.tap(Strings.forgotPassword);
      await tester.tap(find.bySemanticsLabel(Strings.back));
      await tester.pumpAndSettle();
      expect(app.path, AppRoutes.login);

      await app.tap(Strings.forgotPassword);
      await app.tap(Strings.backToLogin);
      expect(app.path, AppRoutes.login);
      expect(await app.back(), isFalse);
    });
  });

  group('20. new password', () {
    testWidgets('the button opens when both rules are met', (tester) async {
      final app = await TestApp.start(tester, link: resetLink);
      bool open() => button(tester, Strings.updatePassword).onPressed != null;
      expect(open(), isFalse);

      await app.enter(Strings.newPassword, 'test');
      await app.enter(Strings.confirmPassword, 'test');
      expect(open(), isFalse);
      expect(find.byIcon(AppIcons.checkCircle), findsOneWidget);

      await app.enter(Strings.newPassword, testPassword);
      expect(find.text(Strings.passwordsDiffer), findsOneWidget);
      // The beginning of the same password is not a mistake yet.
      await app.enter(Strings.confirmPassword, 'test-pass');
      expect(find.text(Strings.passwordsDiffer), findsNothing);
      await app.enter(Strings.confirmPassword, 'test-pasz');
      expect(find.text(Strings.passwordsDiffer), findsOneWidget);
      expect(open(), isFalse);

      await app.enter(Strings.confirmPassword, testPassword);
      expect(find.text(Strings.passwordsDiffer), findsNothing);
      expect(find.byIcon(AppIcons.checkCircle), findsNWidgets(2));
      expect(open(), isTrue);
    });

    testWidgets('the keyboard leads from field to field to the end', (
      tester,
    ) async {
      final app = await TestApp.start(tester, link: resetLink);
      await app.enter(Strings.newPassword, testPassword);
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pump();
      expect(hasFocus(tester, app.field(Strings.confirmPassword)), isTrue);
      await app.enter(Strings.confirmPassword, testPassword);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(app.path, AppRoutes.resetPasswordDone);
    });

    testWidgets('a second link replaces the first one', (tester) async {
      final http = _HeldHttp('POST /auth/reset-password');
      final app = await TestApp.start(tester, http: http, link: resetLink);
      await app.enter(Strings.newPassword, testPassword);
      await app.enter(Strings.confirmPassword, testPassword);
      await tester.tap(find.text(Strings.updatePassword));
      await pumpBusy(tester);
      expect(http.requests.single.body, containsPair('token', 'test-token'));

      // The answer about the first token must not throw the second one away.
      app.links.open(
        Uri.parse('https://serverhelm.invalid/sifirla/test-token-2'),
      );
      http.held.complete(errorAnswer(410, 'reset_link_invalid'));
      await tester.pumpAndSettle();
      expect(find.text(Strings.titleResetLinkInvalid), findsNothing);
      expect(app.links.resetToken.value, 'test-token-2');

      await tester.tap(find.text(Strings.updatePassword));
      await pumpBusy(tester);
      expect(http.requests.last.body, containsPair('token', 'test-token-2'));
      http.held.complete(jsonAnswer(204, null));
      await tester.pumpAndSettle();
      expect(app.path, AppRoutes.resetPasswordDone);
    });

    testWidgets('a new link opens the form again', (tester) async {
      final app = await TestApp.start(tester, link: expiredResetLink);
      await app.resetPassword();
      expect(find.text(Strings.titleResetLinkInvalid), findsOneWidget);
      await app.openLink(resetLink);
      expect(find.text(Strings.titleResetPassword), findsOneWidget);
      await app.resetPassword();
      expect(app.path, AppRoutes.resetPasswordDone);
    });
  });

  group('22. verification', () {
    final resendIn = find.textContaining('${Strings.resendCode} · ');

    testWidgets('waits for the code that the registration has sent', (
      tester,
    ) async {
      final app = await _registered(tester);
      expect(find.text('Kodu tekrar gönder · 01:00'), findsOneWidget);
      await tester.pump(const Duration(seconds: 18));
      expect(find.text('Kodu tekrar gönder · 00:42'), findsOneWidget);
      await app.sleep(const Duration(seconds: 40));
      expect(find.text('Kodu tekrar gönder · 00:02'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(resendIn, findsNothing);

      await app.enterCode('48');
      await app.tap(Strings.resendCode);
      expect(find.text(Strings.newCodeSent), findsOneWidget);
      expect(find.text('Kodu tekrar gönder · 01:00'), findsOneWidget);
      expect(tester.widget<TextField>(app.codeInput).controller!.text, isEmpty);
    });

    testWidgets('waits also when the phone stores the session slowly', (
      tester,
    ) async {
      final app = await TestApp.start(tester, store: _SlowStore());
      await app.tap(Strings.toRegister);
      await app.register(email: _address);
      expect(app.path, AppRoutes.verifyEmail);
      expect(resendIn, findsOneWidget);
    });

    testWidgets('an account can be deleted without a verified address', (
      tester,
    ) async {
      final app = await _registered(tester);
      await app.tap(Strings.deleteAccount);
      expect(find.byType(GlassSheet), findsOneWidget);
      await app.enter(Strings.password, testPassword);
      await app.tap(Strings.deleteAccount);
      expect(app.path, AppRoutes.login);
      expect(find.text(Strings.accountDeleted), findsOneWidget);
      await app.sleep(const Duration(seconds: 10));
      await app.settle();
    });

    testWidgets('does not wait after a login, which sends no code', (
      tester,
    ) async {
      final app = await _registered(tester);
      await app.signOut();
      await app.signIn(id: 'user-2', verified: false);
      expect(app.path, AppRoutes.verifyEmail);
      expect(resendIn, findsNothing);
      expect(find.text(Strings.resendCode), findsOneWidget);
    });

    testWidgets('sends itself once with the sixth digit', (tester) async {
      final http = _HeldHttp(
        'POST /auth/verify-email',
        others: () => jsonAnswer(200, userJson(verified: false)),
      );
      final app = await TestApp.start(
        tester,
        session: TestSession.unverified,
        http: http,
      );
      int sent() =>
          http.calls.where((call) => call == 'POST /auth/verify-email').length;

      await app.enterCode('12345');
      expect(sent(), 0);
      expect(button(tester, Strings.verify).onPressed, isNull);
      await tester.enterText(app.codeInput, '123456');
      await tester.tap(find.byType(SubmitButton));
      await pumpBusy(tester);
      await tester.tap(find.byType(SubmitButton));
      await pumpBusy(tester);
      expect(sent(), 1);
      expect(isLocked(tester, app.codeInput), isTrue);

      http.held.complete(jsonAnswer(200, userJson()));
      await tester.pumpAndSettle();
      expect(app.path, AppRoutes.verifyEmailDone);
    });

    testWidgets('a wrong code is marked until the first change', (
      tester,
    ) async {
      final app = await _registered(tester);
      await app.enterCode('481903');
      const message = 'Kod hatalı. Kontrol edip tekrar dene.';
      expect(find.text(message), findsOneWidget);
      expect(tester.widget<CodeField>(find.byType(CodeField)).error, message);
      expect(find.text(Strings.changeEmail), findsNothing);
      expect(button(tester, Strings.verify).onPressed, isNotNull);
      // A new code cannot be sent yet.
      expect(find.textContaining('Yeni kod iste · '), findsOneWidget);

      await app.enterCode('4');
      expect(find.text(message), findsNothing);
      expect(find.text(Strings.changeEmail), findsOneWidget);
    });

    testWidgets('a pasted code replaces a refused one', (tester) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async => switch (call.method) {
          // As it is written in the mail.
          'Clipboard.getData' => {'text': '123 456'},
          'Clipboard.hasStrings' => {'value': true},
          _ => null,
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final app = await _registered(tester);
      await app.enterCode('481903');

      final field = tester.state<EditableTextState>(find.byType(EditableText));
      expect(field.widget.focusNode.hasFocus, isTrue);
      await field.pasteText(SelectionChangedCause.toolbar);
      await tester.pumpAndSettle();
      expect(app.path, AppRoutes.verifyEmailDone);
    });

    testWidgets('an old code offers a new one', (tester) async {
      final app = await _registered(tester);
      await app.sleep(const Duration(minutes: 16));
      await app.enterCode('123456');
      expect(find.text(Strings.codeExpired), findsOneWidget);

      await app.tap(Strings.requestNewCode);
      expect(find.text(Strings.codeExpired), findsNothing);
      expect(find.text(Strings.newCodeSent), findsOneWidget);
      await app.enterCode('123456');
      expect(app.path, AppRoutes.verifyEmailDone);
    });

    testWidgets('both back buttons ask before they sign out', (tester) async {
      final app = await _registered(tester);
      expect(await app.back(), isTrue);
      expect(find.text(Strings.signOutTitle), findsOneWidget);
      expect(find.text(Strings.signOutText), findsOneWidget);
      await app.tap(Strings.cancel);
      expect(app.path, AppRoutes.verifyEmail);
      expect(app.session.credentials, isNotNull);

      await tester.tap(find.bySemanticsLabel(Strings.back));
      await tester.pumpAndSettle();
      await app.tap(Strings.signOut);
      expect(app.path, AppRoutes.login);
      expect(app.session.credentials, isNull);
      // The user knows why.
      expect(find.byType(GlassSnackbar), findsNothing);
    });

    testWidgets('leads on when the address was verified elsewhere', (
      tester,
    ) async {
      var verified = false;
      final app = await TestApp.start(
        tester,
        session: TestSession.unverified,
        http: FakeHttp(
          (request) => request.path == '/auth/resend-verification'
              ? errorAnswer(409, 'email_already_verified')
              : jsonAnswer(200, userJson(verified: verified)),
        ),
      );
      verified = true;
      await app.tap(Strings.resendCode);
      expect(app.path, AppRoutes.verifyEmailDone);
    });
  });

  group('22. sheet for the address', () {
    testWidgets('starts with the address and shares the wait', (tester) async {
      final app = await _registered(tester);
      await app.tap(Strings.changeEmail);
      final field = app.field(Strings.email);
      expect(tester.widget<TextField>(field).controller!.text, _address);
      expect(find.textContaining('Kaydet · '), findsOneWidget);

      await tester.pump(const Duration(seconds: 60));
      await app.enter(Strings.email, 'yeni@serverhelm');
      await app.tap(Strings.save);
      expect(find.text(Strings.errorEmail), findsOneWidget);
      await app.enter(Strings.email, ownerEmail);
      await app.tap(Strings.save);
      expect(find.text('Bu e-posta adresi kullanılıyor.'), findsOneWidget);
      expect(find.byType(GlassSheet), findsOneWidget);
    });

    testWidgets('asks before a typed address is lost', (tester) async {
      final app = await _registered(tester);
      await app.tap(Strings.changeEmail);
      await app.back();
      expect(find.byType(GlassSheet), findsNothing);

      await app.tap(Strings.changeEmail);
      await app.enter(Strings.email, 'baska@serverhelm.test');
      await app.back();
      expect(find.text(Strings.discardTitle), findsOneWidget);
      await app.tap(Strings.delete);
      expect(find.byType(GlassSheet), findsNothing);
      expect(find.text(Strings.verifyEmailText(_address)), findsOneWidget);
    });

    testWidgets('closes when the address was verified elsewhere', (
      tester,
    ) async {
      var verified = false;
      final app = await TestApp.start(
        tester,
        session: TestSession.unverified,
        http: FakeHttp(
          (request) => request.method == 'PATCH'
              ? errorAnswer(409, 'email_already_verified')
              : jsonAnswer(200, userJson(verified: verified)),
        ),
      );
      await app.tap(Strings.changeEmail);
      await app.enter(Strings.email, _address);
      verified = true;
      await app.tap(Strings.save);
      expect(app.path, AppRoutes.verifyEmailDone);
      expect(find.byType(GlassSheet), findsNothing);
      await app.tap(Strings.continueAction);
      expect(app.path, AppRoutes.home);
    });
  });
}
