// Renders the finished screens of the app to PNG files for pull requests.
//
//   flutter test tool/screens.dart
//
// Output: build/screenshots/. The numbers are those of docs/17, so that a file can be
// compared with docs/ekranlar.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test/support/alert_scenes.dart';
import '../test/support/app.dart';
import '../test/support/auth_scenes.dart';
import '../test/support/console_scenes.dart';
import '../test/support/customization_scenes.dart';
import '../test/support/fonts.dart';
import '../test/support/history_scenes.dart';
import '../test/support/info_scenes.dart';
import '../test/support/server_scenes.dart';
import '../test/support/service_scenes.dart';
import '../test/support/settings_scenes.dart';
import '../test/support/sharing_scenes.dart';
import '../test/support/terminal_scenes.dart';
import 'save_screenshot.dart';

void main() {
  setUpAll(loadAppFonts);

  for (final MapEntry(key: name, value: scene) in {
    ...authScenes,
    ...infoScenes,
    ...serverScenes,
    ...serviceScenes,
    ...consoleScenes,
    ...terminalScenes,
    ...settingsScenes,
    ...customizationScenes,
    ...sharingScenes,
    ...alertScenes,
    ...historyScenes,
    ...datePickerScenes,
  }.entries) {
    for (final (size, direction) in [
      (portrait, 'dikey'),
      (landscape, 'yatay'),
    ]) {
      for (final (brightness, theme) in [
        (Brightness.dark, 'koyu'),
        (Brightness.light, 'acik'),
      ]) {
        testWidgets('$name $direction $theme', (tester) async {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          await withShadows(() async {
            await scene(tester, size);
            await saveScreenshot(tester, '$name-$direction-$theme');
          });
        }, timeout: const Timeout(Duration(minutes: 1)));
      }
    }
  }
}
