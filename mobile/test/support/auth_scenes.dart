import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/services/api_exception.dart';
import 'package:serverhelm/services/session.dart';

import 'auth_steps.dart';
import 'fake_http.dart';
import 'test_app.dart';

/// Opens the app in the state that a picture shows.
typedef Scene = Future<TestApp> Function(WidgetTester tester, Size size);

/// The identity screens and their states. A name starts with the number in docs/17.
final authScenes = <String, Scene>{
  '01-giris': (tester, size) => TestApp.start(tester, size: size),
  '01-giris-hatali': (tester, size) async {
    final app = await TestApp.start(tester, size: size);
    await app.logIn(email: 'derya@serverhelm.test');
    return app;
  },
  '01-giris-429': (tester, size) async {
    final app = await TestApp.start(
      tester,
      size: size,
      http: FakeHttp(
        (_) => errorAnswer(
          429,
          ApiErrorCode.rateLimited.code,
          message: 'Çok fazla deneme yaptın. Biraz sonra yeniden dene.',
          headers: {'retry-after': '583'},
        ),
      ),
    );
    await app.logIn(email: 'derya@serverhelm.test');
    return app;
  },
  '01-giris-oturum-bitti': (tester, size) async {
    final app = await TestApp.start(
      tester,
      size: size,
      session: TestSession.verified,
    );
    await app.signOut(SessionEndReason.expired);
    return app;
  },
  '02-kayit': (tester, size) async {
    final app = await TestApp.start(tester, size: size);
    await app.tap(Strings.toRegister);
    return app;
  },
  '02-kayit-hatali': (tester, size) async {
    final app = await TestApp.start(tester, size: size);
    await app.tap(Strings.toRegister);
    await app.register(password: 'kisa');
    return app;
  },
  '18-parolami-unuttum': (tester, size) async {
    final app = await TestApp.start(tester, size: size);
    await app.enter(Strings.email, 'derya@serverhelm.test');
    await app.tap(Strings.forgotPassword);
    return app;
  },
  '18-parolami-unuttum-hatali': (tester, size) async {
    final app = await TestApp.start(tester, size: size);
    await app.tap(Strings.forgotPassword);
    await app.tap(Strings.sendLink);
    return app;
  },
  '19-baglanti-gonderildi': (tester, size) async {
    installEmailApp(tester);
    final app = await TestApp.start(tester, size: size);
    await app.enter(Strings.email, 'derya@serverhelm.test');
    await app.tap(Strings.forgotPassword);
    await app.tap(Strings.sendLink);
    await tester.pump(const Duration(seconds: 17));
    return app;
  },
  '20-yeni-parola': (tester, size) =>
      TestApp.start(tester, size: size, link: resetLink),
  '20-yeni-parola-hatali': (tester, size) async {
    final app = await TestApp.start(tester, size: size, link: resetLink);
    await app.enter(Strings.confirmPassword, 'test-passw');
    await app.enter(Strings.newPassword, 'test-password');
    return app;
  },
  '20-baglanti-gecersiz': (tester, size) async {
    final app = await TestApp.start(tester, size: size, link: expiredResetLink);
    await app.resetPassword();
    return app;
  },
  '21-parola-guncellendi': (tester, size) async {
    final app = await TestApp.start(tester, size: size, link: resetLink);
    await app.resetPassword();
    return app;
  },
  '22-dogrulama': (tester, size) async {
    final app = await _registered(tester, size);
    await app.enterCode('482');
    await tester.pump(const Duration(seconds: 17));
    return app;
  },
  '22-kod-hatali': (tester, size) async {
    final app = await _registered(tester, size);
    await app.enterCode('481903');
    // Runs out, so that the button is open as in the picture.
    await tester.pump(const Duration(seconds: 60));
    return app;
  },
  '22-kod-suresi-doldu': (tester, size) async {
    final app = await _registered(tester, size);
    await app.sleep(const Duration(minutes: 16));
    await app.enterCode('123456');
    return app;
  },
  '22-adres-degistir': (tester, size) async {
    final app = await _registered(tester, size);
    await tester.pump(const Duration(seconds: 17));
    await app.tap(Strings.changeEmail);
    return app;
  },
  '22-cikis-onayi': (tester, size) async {
    final app = await _registered(tester, size);
    await app.back();
    return app;
  },
  '23-dogrulandi': (tester, size) async {
    final app = await _registered(tester, size);
    await app.enterCode('123456');
    return app;
  },
};

Future<TestApp> _registered(WidgetTester tester, Size size) async {
  final app = await TestApp.start(tester, size: size);
  await app.tap(Strings.toRegister);
  await app.register(email: 'derya@serverhelm.test');
  return app;
}
