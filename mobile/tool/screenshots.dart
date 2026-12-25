// Renders the component gallery to PNG files for pull requests.
//
//   flutter test tool/screenshots.dart
//
// Output: build/screenshots/. The files are for people to look at. They are not
// compared in CI, because text is rasterised differently on every platform.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/screens/debug/component_gallery_screen.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../test/support/app.dart';
import '../test/support/fonts.dart';
import 'save_screenshot.dart';

void main() {
  setUpAll(loadAppFonts);

  for (final dark in [true, false]) {
    final theme = dark ? 'koyu' : 'acik';

    for (final (size, name) in [(portrait, 'dikey'), (landscape, 'yatay')]) {
      for (final scale in [1.0, 1.3]) {
        _shots('gallery $name $theme $scale', (tester) async {
          await _open(tester, size, dark: dark, scale: scale);
          final position = _scrollPosition(tester);
          final step = size.height * 0.75;
          var page = 1;
          while (true) {
            await saveScreenshot(tester, 'galeri-$name-$theme-$scale-$page');
            if (position.pixels >= position.maxScrollExtent) break;
            position.jumpTo(
              (position.pixels + step).clamp(0, position.maxScrollExtent),
            );
            page++;
          }
        });
      }

      for (final (button, layer) in [
        ('Onay diyaloğunu aç', 'diyalog'),
        ('Uzun etiketli diyaloğu aç', 'diyalog-uzun'),
        ('Alt sayfayı aç', 'alt-sayfa'),
      ]) {
        for (final glass in [true, false]) {
          _shots('$layer $name $theme glass=$glass', (tester) async {
            await _open(tester, size, dark: dark, glass: glass);
            await _tap(tester, find.text(button));
            await saveScreenshot(
              tester,
              '$layer-$name-$theme${glass ? '' : '-cam-kapali'}',
            );
          });
        }
      }

      for (final accent in AppAccent.values) {
        _shots('${accent.name} $name $theme', (tester) async {
          await _open(tester, size, dark: dark, accent: accent);
          await saveScreenshot(tester, 'renk-${accent.name}-$name-$theme');
        });
      }

      _shots('menu $name $theme', (tester) async {
        await _open(tester, size, dark: dark);
        await _tap(tester, find.bySemanticsLabel('Menüyü aç'));
        await saveScreenshot(tester, 'menu-$name-$theme');
        await _tap(tester, find.text('Ajan anahtarını iptal et').last);
        await saveScreenshot(tester, 'snackbar-$name-$theme');
      });

      _shots('detail bar $name $theme', (tester) async {
        await _open(tester, size, dark: dark);
        await _tap(tester, find.text('Detay üst barı'));
        _scrollPosition(tester).jumpTo(150);
        await saveScreenshot(tester, 'detay-bar-$name-$theme');
      });

      _shots('no glass $name $theme', (tester) async {
        await _open(tester, size, dark: dark, glass: false);
        _scrollPosition(tester).jumpTo(150);
        await saveScreenshot(tester, 'galeri-$name-$theme-cam-kapali');
      });
    }
  }
}

void _shots(String name, Future<void> Function(WidgetTester tester) body) =>
    testWidgets(name, (tester) => withShadows(() => body(tester)));

Future<void> _open(
  WidgetTester tester,
  Size size, {
  required bool dark,
  bool glass = true,
  double scale = 1,
  AppAccent accent = AppAccent.graphite,
}) async {
  setScreen(tester, size);
  await tester.pumpWidget(
    RepaintBoundary(
      child: testApp(
        ComponentGalleryScreen(
          initialDark: dark,
          initialAccent: accent,
          initialGlass: glass,
        ),
        brightness: dark ? Brightness.dark : Brightness.light,
        textScale: scale,
      ),
    ),
  );
}

ScrollPosition _scrollPosition(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byType(AppPageColumns),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position;

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder, warnIfMissed: false);
  // The gallery contains a spinner, so it never settles.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}
