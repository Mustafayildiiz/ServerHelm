import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/auth_steps.dart';
import '../support/fake_api.dart';
import '../support/test_app.dart';

/// Names of the widgets that are built while [body] runs.
Future<Set<String>> _built(Future<void> Function() body) async {
  final built = <String>{};
  debugOnRebuildDirtyWidget = (element, _) =>
      built.add('${element.widget.runtimeType}');
  try {
    await body();
  } finally {
    debugOnRebuildDirtyWidget = null;
  }
  return built;
}

/// Everything that a screen or the sheet consists of.
const _expensive = {
  'HomeScreen',
  'ServerListScreen',
  'ServerDetailScreen',
  'AppPage',
  'AppPageColumns',
  'AppPageList',
  'AutoRefresh',
  'Consumer',
  'ServerSummaryCard',
  'ServerCard',
  'GaugeCard',
  'Gauge',
  'AlertRow',
  'ListGroup',
  'SettingRow',
  'SurfaceCard',
  'GlassTopBar',
  'GlassTabBar',
  'GlassSheet',
  'ServerFormFields',
  'AppTextField',
  'TextField',
  'SubmitButton',
  'AppButton',
  'Text',
};

/// "Sunucuyu düzenle" on the real screens. test/widgets/performance_test.dart checks the
/// parts alone.
void main() {
  final sheet = find.byType(GlassSheet);

  Future<void> frames(WidgetTester tester, int milliseconds) async {
    for (var time = 0; time < milliseconds; time += 16) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  for (final (name, path) in [
    ('home', AppRoutes.home),
    ('the list', AppRoutes.servers),
    ('the detail', AppRoutes.server(homeServer)),
  ]) {
    testWidgets('editing a server from $name builds nothing while it moves', (
      tester,
    ) async {
      final app = await TestApp.start(tester, session: TestSession.verified);
      await app.go(path);
      final pencil = find.bySemanticsLabel(
        Strings.editServerNamed('Ev Sunucusu'),
      );
      // In the middle: the menu covers the edge.
      await Scrollable.ensureVisible(tester.element(pencil), alignment: 0.5);
      await tester.pump();
      await tester.tap(pencil);
      await tester.pump();
      expect(sheet, findsOneWidget);
      expect(find.byType(BackdropFilter), findsNothing);

      final top = tester.getRect(sheet).top;
      final whileOpening = await _built(() => frames(tester, 352));
      expect(tester.getRect(sheet).top, lessThan(top - 200));
      expect(whileOpening.intersection(_expensive), isEmpty);
      // The slide itself, so that the hook is known to work.
      expect(whileOpening, contains('SlideTransition'));

      await tester.showKeyboard(app.field(Strings.serverName));
      await tester.pumpAndSettle();
      final whileTyping = await _built(() async {
        for (var height = 30.0; height <= 300; height += 30) {
          tester.view.viewInsets = FakeViewPadding(bottom: height);
          await tester.pump(const Duration(milliseconds: 16));
        }
      });
      expect(tester.getRect(sheet).bottom, 500);
      expect(whileTyping.intersection(_expensive), isEmpty);
      expect(whileTyping, contains('AboveKeyboard'));

      tester.view.viewInsets = FakeViewPadding.zero;
      await app.back();
    });
  }

  testWidgets('pages change in one frame when "Animasyonlar" is off', (
    tester,
  ) async {
    final app = await TestApp.start(
      tester,
      session: TestSession.verified,
      preferences: const {'appearance.motion': false},
    );
    app.router.push<void>(AppRoutes.server(homeServer)).ignore();
    await tester.pump();
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    expect(app.path, AppRoutes.server(homeServer));
    await app.settle();

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    expect(app.path, AppRoutes.home);
    await app.settle();
  });
}
