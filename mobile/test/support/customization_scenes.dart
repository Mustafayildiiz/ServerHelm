import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/widgets/widgets.dart' show ListGroupRow;

import 'auth_scenes.dart';
import 'fake_api.dart';
import 'alert_scenes.dart';
import 'test_app.dart';

/// What a user arranged: an icon, all four places for services and another order.
const arranged = <String, Object>{
  'custom.looks': '{"$homeServer":["laptop","teal"]}',
  'custom.sections': '["commands","services","chart"]',
};

/// Screens 32 to 35, and what they change on screen 3.
final customizationScenes = <String, Scene>{
  '32-genel-ayar': _open(AppRoutes.homeSettings),
  '32-genel-ayar-sayi': _open(AppRoutes.homeSettings, {
    'custom.cardLook': 'number',
    'custom.hidden': '["chart"]',
  }),
  '33-sabit-servisler': _open(AppRoutes.pinnedServices(homeServer)),
  '33-sabit-servisler-secili': (tester, size) async {
    final app = await _open(AppRoutes.pinnedServices(homeServer))(tester, size);
    for (var i = 0; i < 4; i++) {
      final off = find.byWidgetPredicate(
        (widget) => widget is Switch && !widget.value,
      );
      if (off.evaluate().isEmpty) break;
      await app.tapCentered(off.first);
    }
    return app;
  },
  '34-sunucu-sirasi': _open(AppRoutes.serverOrder, arranged),
  '34-sunucu-simge': (tester, size) async {
    final app = await _open(AppRoutes.serverOrder, arranged)(tester, size);
    await app.tapCentered(find.text('Ev Sunucusu'));
    return app;
  },
  '35-terminal-ayar': _open(AppRoutes.terminalSettings),
  '35-terminal-ayar-yesil': _open(AppRoutes.terminalSettings, {
    'custom.terminalColors': 'green',
    'custom.terminalSize': 'large',
  }),
  '03-genel-ozel': _open(AppRoutes.home, {
    ...arranged,
    'custom.cardLook': 'bar',
  }),
  '03-genel-sayi': _open(AppRoutes.home, {
    ...arranged,
    'custom.cardLook': 'number',
    'appearance.darkBase': 'grey',
    'appearance.accent': 'sand',
  }),
  '03-genel-bolumsuz': _open(AppRoutes.home, {
    'custom.hidden': '["services","chart","commands"]',
  }),
  '17-ayarlar-koyu-gri': _open(AppRoutes.settings, {
    'appearance.darkBase': 'grey',
    'appearance.accent': 'lime',
  }),
  '17-ayarlar-kisisel': (tester, size) async {
    final app = await _open(AppRoutes.settings)(tester, size);
    await Scrollable.ensureVisible(
      tester.element(find.text(Strings.customizationNote)),
      alignment: 0.8,
    );
    await tester.pumpAndSettle();
    return app;
  },
};

Scene _open(String route, [Map<String, Object> preferences = const {}]) =>
    (tester, size) async {
      final app = await TestApp.start(
        tester,
        size: size,
        session: TestSession.verified,
        preferences: preferences,
      );
      await app.go(route);
      return app;
    };

extension CustomizationSteps on TestApp {
  /// Pulls the handle of the row [label] over [rows] rows.
  Future<void> dragRow(String label, int rows) async {
    final row = find
        .ancestor(of: find.text(label), matching: find.byType(ListGroupRow))
        .first;
    final height = tester.getSize(row).height;
    final gesture = await tester.startGesture(
      tester.getCenter(
        find.descendant(
          of: row,
          matching: find.byIcon(AppIcons.dotsSixVertical),
        ),
      ),
    );
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(Offset(0, height * rows * 1.1 / 10));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await gesture.up();
    await settle();
  }
}
