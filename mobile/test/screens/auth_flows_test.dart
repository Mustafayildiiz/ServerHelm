import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/providers/app_providers.dart';

import '../support/auth_steps.dart';
import '../support/fake_api.dart';
import '../support/test_app.dart';

/// The identity screens from start to end with the fake API.
void main() {
  const address = 'yeni@serverhelm.test';

  testWidgets('register, verify the address and arrive on Genel', (
    tester,
  ) async {
    final app = await TestApp.start(tester);
    await app.tap(Strings.toRegister);
    expect(app.path, AppRoutes.register);

    await app.register(email: '  $address ');
    expect(app.path, AppRoutes.verifyEmail);
    expect(find.text(Strings.verifyEmailText(address)), findsOneWidget);

    // Sends itself with the sixth digit.
    await app.enterCode('123456');
    expect(app.path, AppRoutes.verifyEmailDone);
    expect(find.text(Strings.titleVerifyEmailDone), findsOneWidget);

    await app.tap(Strings.continueAction);
    expect(app.path, AppRoutes.home);
    // No screen of the registration is left behind it.
    expect(await app.back(), isFalse);
  });

  testWidgets('an invite waits until the address is verified', (tester) async {
    final app = await TestApp.start(
      tester,
      link: 'https://serverhelm.invalid/davet/TEST-TEST-TEST',
    );
    await app.go(AppRoutes.register);
    await app.register(email: address);
    await app.enterCode('123456');
    await app.tap(Strings.continueAction);
    expect(app.path, AppRoutes.acceptInvite);
  });

  testWidgets('an invite link leads a new user to the server', (tester) async {
    final app = await TestApp.start(
      tester,
      link: 'https://serverhelm.invalid/davet/AAAA-BBBB-CCCC',
    );
    expect(app.path, AppRoutes.login);
    await app.tap(Strings.toRegister);
    await app.register(email: address);
    await app.enterCode('123456');
    await app.tap(Strings.continueAction);
    expect(app.path, AppRoutes.acceptInvite);
    expect(app.links.inviteCode.value, isNull);

    await app.tap(Strings.join);
    expect(app.path, AppRoutes.server(homeServer));
    expect(find.text(Strings.joined('Ev Sunucusu')), findsOneWidget);
    await app.back();
    expect(app.path, AppRoutes.servers);
    expect(find.text('Ev Sunucusu'), findsOneWidget);
  });

  testWidgets('login leads home, or to 22 without a verified address', (
    tester,
  ) async {
    final app = await TestApp.start(tester);
    await app.tap(Strings.toRegister);
    await app.register(email: address);
    await app.signOut();
    expect(app.path, AppRoutes.login);

    await app.logIn(email: address);
    expect(app.path, AppRoutes.verifyEmail);
    await app.signOut();

    await app.logIn();
    expect(app.path, AppRoutes.home);
  });

  testWidgets('reset the password and log in with the new one', (tester) async {
    final app = await TestApp.start(tester);
    await app.enter(Strings.email, ownerEmail);
    await app.tap(Strings.forgotPassword);
    expect(app.path, AppRoutes.forgotPassword);
    expect(find.text(ownerEmail), findsOneWidget);

    await app.tap(Strings.sendLink);
    expect(app.path, AppRoutes.forgotPasswordSent);
    expect(
      find.text(Strings.forgotPasswordSentText(ownerEmail)),
      findsOneWidget,
    );

    await app.openLink(resetLink);
    expect(app.path, AppRoutes.resetPassword);
    await app.resetPassword();
    expect(app.path, AppRoutes.resetPasswordDone);
    expect(find.text(Strings.titleResetPasswordDone), findsOneWidget);
    // The link works once.
    expect(app.links.resetToken.value, isNull);

    await app.tap(Strings.login);
    expect(app.path, AppRoutes.login);
    await app.logIn();
    expect(app.path, AppRoutes.home);
  });

  testWidgets('an old reset link leads to a new one', (tester) async {
    final app = await TestApp.start(tester, link: expiredResetLink);
    await app.resetPassword();
    expect(app.path, AppRoutes.resetPassword);
    expect(find.text(Strings.titleResetLinkInvalid), findsOneWidget);
    expect(find.text(Strings.resetLinkInvalidText), findsOneWidget);
    expect(app.links.resetToken.value, isNull);

    await app.tap(Strings.requestNewLink);
    expect(app.path, AppRoutes.forgotPassword);
    await app.back();
    await app.tap(Strings.backToLogin);
    expect(app.path, AppRoutes.login);
  });

  testWidgets('a reset ends the session on this phone without a reason', (
    tester,
  ) async {
    final app = await TestApp.start(tester, session: TestSession.verified);
    await app.openLink(resetLink);
    await app.resetPassword();
    expect(app.path, AppRoutes.resetPasswordDone);
    expect(app.container.read(currentUserProvider), isNull);

    // The back button goes to the login too.
    expect(await app.back(), isTrue);
    expect(app.path, AppRoutes.login);
    expect(find.text(Strings.sessionExpired), findsNothing);
  });

  testWidgets('a wrong address is corrected on 19 and 22', (tester) async {
    final app = await TestApp.start(tester);
    await app.enter(Strings.email, 'yanlis@serverhelm.test');
    await app.tap(Strings.forgotPassword);
    await app.tap(Strings.sendLink);
    await app.tap(Strings.changeEmail);
    expect(app.path, AppRoutes.forgotPassword);
    await app.enter(Strings.email, ownerEmail);
    await app.tap(Strings.sendLink);
    expect(
      find.text(Strings.forgotPasswordSentText(ownerEmail)),
      findsOneWidget,
    );

    await app.go(AppRoutes.register);
    await app.register(email: 'yanlis@serverhelm.test');
    await tester.pump(const Duration(seconds: 60));
    await app.enterCode('123');
    await app.tap(Strings.changeEmail);
    await app.enter(Strings.email, address);
    await app.tap(Strings.save);
    expect(app.path, AppRoutes.verifyEmail);
    expect(find.text(Strings.verifyEmailText(address)), findsOneWidget);
    expect(find.text(Strings.newCodeSent), findsOneWidget);
    // The digits of the old code are gone.
    expect(find.text('3'), findsNothing);

    await app.enterCode('123456');
    expect(app.path, AppRoutes.verifyEmailDone);
  });
}
