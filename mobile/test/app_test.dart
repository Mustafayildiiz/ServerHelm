import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/bundled_licenses.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/main.dart';
import 'package:serverhelm/screens/debug/component_gallery_screen.dart';

void main() {
  testWidgets('app shell renders', (tester) async {
    await tester.pumpWidget(const ServerHelmApp());

    expect(find.text(Strings.appName), findsOneWidget);
  });

  testWidgets('a debug build can open the component gallery', (tester) async {
    await tester.pumpWidget(const ServerHelmApp());

    await tester.tap(find.text(ComponentGalleryScreen.title));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(ComponentGalleryScreen), findsOneWidget);
  });

  testWidgets('theme follows the system brightness', (tester) async {
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    AppColors colors() => tester.element(find.text(Strings.appName)).colors;

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpWidget(const ServerHelmApp());
    expect(colors(), same(AppColors.dark));

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    expect(colors(), same(AppColors.light));
  });

  testWidgets('text scale is clamped to the supported range', (tester) async {
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    double scale() =>
        MediaQuery.textScalerOf(tester.element(find.text(Strings.appName)))
            .scale(10);

    tester.platformDispatcher.textScaleFactorTestValue = 1.2;
    await tester.pumpWidget(const ServerHelmApp());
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
