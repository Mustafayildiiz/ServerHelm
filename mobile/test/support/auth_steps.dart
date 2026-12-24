import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/widgets/widgets.dart';

import 'fake_api.dart';
import 'test_app.dart';

/// Links from the reset mail. The fake API refuses the second one.
const resetLink = 'https://serverhelm.invalid/sifirla/test-token';
const expiredResetLink = 'https://serverhelm.invalid/sifirla/expired';

/// What a user does on the identity screens.
extension AuthSteps on TestApp {
  Finder field(String label) => find.descendant(
    of: find.byWidgetPredicate(
      (widget) => widget is AppTextField && widget.label == label,
    ),
    matching: find.byType(TextField),
  );

  Finder get codeInput => find.descendant(
    of: find.byType(CodeField),
    matching: find.byType(TextField),
  );

  Future<void> enter(String label, String text) async {
    await tester.enterText(field(label), text);
    await tester.pump();
  }

  /// Taps the button or link with this text, wherever it is on the page, and not a
  /// title with the same text.
  Future<void> tap(String label) async {
    // A focused field may still scroll into view.
    await tester.pumpAndSettle();
    final target = find.byElementPredicate((element) {
      if (element.widget case Text(data: final text)) {
        return text == label &&
            element.findAncestorWidgetOfExactType<GlassTopBar>() == null;
      }
      return false;
    }, description: 'button "$label"').last;
    if (target.hitTestable().evaluate().isEmpty) {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
    }
    await tester.tap(target);
    await settle();
  }

  Future<void> logIn({
    String email = ownerEmail,
    String password = testPassword,
  }) async {
    await enter(Strings.email, email);
    await enter(Strings.password, password);
    await tap(Strings.login);
  }

  /// Fills in screen 2 and sends it.
  Future<void> register({
    String displayName = 'Derya Aksoy',
    String email = 'yeni@serverhelm.test',
    String password = testPassword,
  }) async {
    await enter(Strings.displayName, displayName);
    await enter(Strings.email, email);
    await enter(Strings.password, password);
    await tap(Strings.register);
  }

  /// Fills in screen 20 and sends it.
  Future<void> resetPassword({String password = testPassword}) async {
    await enter(Strings.newPassword, password);
    await enter(Strings.confirmPassword, password);
    await tap(Strings.updatePassword);
  }

  Future<void> enterCode(String code) async {
    await tester.enterText(codeInput, code);
    await settle();
  }
}

/// Puts a mail app on the phone. The returned list holds the calls to it.
List<String> installEmailApp(WidgetTester tester) {
  final calls = <String>[];
  const channel = MethodChannel('serverhelm/email_app');
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(channel, (call) async {
    calls.add(call.method);
    return true;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  return calls;
}
