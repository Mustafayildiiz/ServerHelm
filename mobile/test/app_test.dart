import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/bundled_licenses.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/providers/app_providers.dart';
import 'package:serverhelm/repositories/fake/fake_backend.dart';
import 'package:serverhelm/services/secure_store.dart';
import 'package:serverhelm/services/session.dart';

import 'support/fake_api.dart';
import 'support/test_app.dart';

void main() {
  testWidgets('the app opens with the fake API and shows its data', (
    tester,
  ) async {
    final app = await TestApp.start(tester);
    expect(find.text(Strings.titleLogin), findsOneWidget);

    // The fake API answers after a delay, like a network.
    Future<T> answer<T>(Future<T> call) async {
      await tester.pump(const Duration(seconds: 1));
      return call;
    }

    await answer(
      app.container
          .read(authServiceProvider)
          .login(email: ownerEmail, password: testPassword),
    );
    await tester.pumpAndSettle();
    expect(find.text(Strings.titleLogin), findsNothing);
    final servers = await answer(
      app.container.read(repositoriesProvider).servers.servers(),
    );
    expect(servers.map((server) => server.name), contains('Ev Sunucusu'));
  });

  test('the sample data is part of the app bundle', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final session = SessionManager(MemorySecureStore());
    final backend = await FakeBackend.load(rootBundle, session: session);
    expect(backend.servers, isNotEmpty);
  });

  testWidgets('theme follows the system brightness', (tester) async {
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    AppColors colors() => tester.element(find.text(Strings.titleLogin)).colors;

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await TestApp.start(tester);
    expect(colors(), same(AppColors.dark));

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    expect(colors(), same(AppColors.light));
  });

  testWidgets('text scale is clamped to the supported range', (tester) async {
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    double scale() =>
        MediaQuery.textScalerOf(tester.element(find.text(Strings.titleLogin)))
            .scale(10);

    tester.platformDispatcher.textScaleFactorTestValue = 1.2;
    await TestApp.start(tester);
    expect(scale(), closeTo(12, 0.01));

    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await tester.pumpAndSettle();
    expect(scale(), closeTo(13, 0.01));
  });

  test('licence page lists the bundled fonts', () async {
    registerBundledLicenses();

    final texts = <String, String>{};
    await for (final entry in LicenseRegistry.licenses) {
      final text = entry.paragraphs.map((p) => p.text).join('\n');
      for (final package in entry.packages) {
        texts[package] = '${texts[package] ?? ''}$text';
      }
    }

    expect(texts['Inter'], contains('SIL OPEN FONT LICENSE'));
    expect(texts['JetBrains Mono'], contains('SIL OPEN FONT LICENSE'));
    expect(texts['Phosphor Icons'], contains('MIT License'));
  });
}
