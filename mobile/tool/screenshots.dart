// Renders the component gallery to PNG files for pull requests.
//
//   flutter test tool/screenshots.dart
//
// Output: build/screenshots/. The files are for people to look at. They are not
// compared in CI, because text is rasterised differently on every platform.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/screens/debug/component_gallery_screen.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../test/support/app.dart';
import '../test/support/fonts.dart';

const _pixelRatio = 2.0;
final _boundary = GlobalKey();

void main() {
  setUpAll(loadAppFonts);

  for (final dark in [true, false]) {
    final theme = dark ? 'koyu' : 'acik';

    for (final (size, name) in [(portrait, 'dikey'), (landscape, 'yatay')]) {
      for (final scale in [1.0, 1.3]) {
        testWidgets('gallery $name $theme $scale', (tester) async {
          await _open(tester, size, dark: dark, scale: scale);
          final position = _scrollPosition(tester);
          final step = size.height * 0.75;
          var page = 1;
          while (true) {
            await _save(tester, 'galeri-$name-$theme-$scale-$page');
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
        for (final reduced in [false, true]) {
          testWidgets('$layer $name $theme reduced=$reduced', (tester) async {
            await _open(tester, size, dark: dark, reduced: reduced);
            await _tap(tester, find.text(button));
            await _save(
              tester,
              '$layer-$name-$theme${reduced ? '-dusuk-efekt' : ''}',
            );
          });
        }
      }

      testWidgets('menu $name $theme', (tester) async {
        await _open(tester, size, dark: dark);
        await _tap(tester, find.byType(GlassFab));
        await _save(tester, 'menu-$name-$theme');
        await _tap(tester, find.text('Ajan anahtarını iptal et').last);
        await _save(tester, 'snackbar-$name-$theme');
      });

      testWidgets('detail bar $name $theme', (tester) async {
        await _open(tester, size, dark: dark);
        await _tap(tester, find.text('Detay üst barı'));
        _scrollPosition(tester).jumpTo(150);
        await _save(tester, 'detay-bar-$name-$theme');
      });

      testWidgets('reduced $name $theme', (tester) async {
        await _open(tester, size, dark: dark, reduced: true);
        _scrollPosition(tester).jumpTo(150);
        await _save(tester, 'galeri-$name-$theme-dusuk-efekt');
      });
    }
  }
}

Future<void> _open(
  WidgetTester tester,
  Size size, {
  required bool dark,
  bool reduced = false,
  double scale = 1,
}) async {
  setScreen(tester, size);
  await tester.pumpWidget(
    RepaintBoundary(
      key: _boundary,
      child: testApp(
        ComponentGalleryScreen(initialDark: dark, initialReduced: reduced),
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

Future<void> _save(WidgetTester tester, String name) async {
  await tester.pump();
  // Moves the spinner past its first frame, which is only a dot.
  await tester.pump(const Duration(milliseconds: 400));
  final boundary =
      _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: _pixelRatio);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final file = File('build/screenshots/$name.png');
    await file.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
  });
}
