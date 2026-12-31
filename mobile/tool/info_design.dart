// Draws the screens 27 to 30 for approval, before they are connected.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/screens/info/about_screen.dart';
import 'package:serverhelm/screens/info/help_screen.dart';
import 'package:serverhelm/screens/info/intro_screen.dart';
import 'package:serverhelm/screens/info/legal_screen.dart';

import '../test/support/app.dart';
import '../test/support/fonts.dart';
import 'save_screenshot.dart';

void main() {
  setUpAll(loadAppFonts);
  Widget legal(String title, String file) => LegalScreen(
    title: title,
    text: File('assets/legal/$file.txt').readAsStringSync(),
    supportEmail: 'destek@ornek.com',
    onBack: () {},
  );
  for (final MapEntry(:key, :value) in {
    for (var page = 0; page < 3; page++) ...{
      '27-a$page': IntroScreen(initialPage: page, onDone: () {}),
      '27-b$page': IntroScreen(
        initialPage: page,
        showsSamples: true,
        onDone: () {},
      ),
    },
    '28': HelpScreen(initiallyOpen: 0, onBack: () {}),
    '29': AboutScreen(onBack: () {}),
    '30-gizlilik': legal('Gizlilik politikası', 'privacy'),
    '30-sartlar': legal('Kullanım şartları', 'terms'),
  }.entries) {
    for (final (size, direction) in [
      (portrait, 'dikey'),
      (landscape, 'yatay'),
    ]) {
      for (final brightness in Brightness.values) {
        for (final scale in [1.0, 1.3]) {
          testWidgets('$key $direction ${brightness.name} $scale', (t) async {
            setScreen(t, size);
            await withShadows(() async {
              await t.pumpWidget(
                RepaintBoundary(
                  child: testApp(
                    value,
                    brightness: brightness,
                    textScale: scale,
                  ),
                ),
              );
              await t.pumpAndSettle();
              await saveScreenshot(
                t,
                '$key-$direction-${brightness.name}-$scale',
              );
            });
          });
        }
      }
    }
  }
}
