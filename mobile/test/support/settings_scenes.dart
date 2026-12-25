import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/theme/theme.dart';

import 'auth_scenes.dart';
import 'test_app.dart';

/// Screen 17 with every main colour. A name starts with the number in docs/17.
final settingsScenes = <String, Scene>{
  '17-ayarlar': _open,
  for (final accent in AppAccent.values.skip(1))
    '17-ayarlar-${accent.name}': (tester, size) =>
        _open(tester, size, {'appearance.accent': accent.name}),
};

Future<TestApp> _open(
  WidgetTester tester,
  Size size, [
  Map<String, Object> preferences = const {},
]) async {
  final app = await TestApp.start(
    tester,
    size: size,
    session: TestSession.verified,
    preferences: preferences,
  );
  await app.go(AppRoutes.settings);
  return app;
}
