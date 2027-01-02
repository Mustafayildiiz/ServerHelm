import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/providers/appearance_provider.dart';
import 'package:serverhelm/services/appearance_store.dart';
import 'package:serverhelm/widgets/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/app.dart';
import '../support/auth_steps.dart';
import '../support/marks.dart';
import '../support/test_app.dart';

Future<AppearanceStore> _openStore(Map<String, Object> stored) {
  SharedPreferences.setMockInitialValues(stored);
  return AppearanceStore.open();
}

void main() {
  AppColors colors(WidgetTester tester) =>
      tester.element(find.byType(AppPage).last).colors;

  bool? switchOf(WidgetTester tester, String label) => tester
      .widget<AppSwitch>(
        find.descendant(
          of: find.widgetWithText(ToggleRow, label),
          matching: find.byType(AppSwitch),
        ),
      )
      .value;

  Future<TestApp> open(
    WidgetTester tester, {
    Map<String, Object>? preferences = const {},
    Size size = portrait,
  }) async {
    final app = await TestApp.start(
      tester,
      session: TestSession.verified,
      preferences: preferences,
      size: size,
    );
    await app.go(AppRoutes.settings);
    return app;
  }

  /// Closes the app and starts it again on the same phone.
  Future<TestApp> restart(TestApp app) async {
    await app.tester.pumpWidget(const SizedBox());
    return TestApp.start(
      app.tester,
      session: TestSession.verified,
      preferences: null,
    );
  }

  testWidgets('shows the defaults: system, graphite, everything on', (
    tester,
  ) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final app = await open(tester);

    expect(app.container.read(appearanceProvider), AppearanceStore.defaults);
    expect(colors(tester), AppColors.light);
    expect(find.text(Strings.appearance), findsOneWidget);
    expect(find.text(Strings.accentGraphite), findsOneWidget);
    expect(switchOf(tester, Strings.glassEffect), isTrue);
    expect(switchOf(tester, Strings.animations), isTrue);

    // Follows the phone.
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await app.settle();
    expect(colors(tester), AppColors.dark);
  });

  testWidgets('the pill slides while the palette is new at once', (
    tester,
  ) async {
    await open(tester);
    Color? label(String text) =>
        tester.widget<Text>(find.text(text)).style?.color;
    final theme = find.byType(ThemeRow);
    // The default follows the phone, which is dark here.
    await tester.tap(find.text(Strings.themeDark));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(markIn(tester, theme), (start: 2.0, end: 2.0));

    await tester.tap(find.text(Strings.themeLight));
    await tester.pump();
    expect(colors(tester), AppColors.light);
    // Nothing has moved yet, and no label has a colour of the old palette.
    expect(markIn(tester, theme), (start: 2.0, end: 2.0));
    expect(label(Strings.themeDark), AppColors.light.textPrimary);
    expect(label(Strings.themeLight), AppColors.light.textSecondary);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final moving = markIn(tester, theme);
    expect(moving.start, inExclusiveRange(1, moving.end));
    await tester.pumpAndSettle();
    expect(markIn(tester, theme), (start: 1.0, end: 1.0));
    expect(label(Strings.themeLight), AppColors.light.textPrimary);
  });

  testWidgets('every choice applies at once and survives a restart', (
    tester,
  ) async {
    var app = await open(tester);

    await app.tap(Strings.themeLight);
    expect(colors(tester), AppColors.light);
    for (final (name, accent) in [
      (Strings.accentBlue, AppAccent.blue),
      (Strings.accentTeal, AppAccent.teal),
      (Strings.accentLime, AppAccent.lime),
      (Strings.accentPink, AppAccent.pink),
      (Strings.accentSand, AppAccent.sand),
      (Strings.accentPurple, AppAccent.purple),
    ]) {
      await tester.tap(find.bySemanticsLabel(name));
      await tester.pump();
      expect(colors(tester), AppColors.of(Brightness.light, accent));
      expect(find.text(name), findsOneWidget);
    }
    await app.tap(Strings.glassEffect);
    expect(find.byType(BackdropFilter), findsNothing);
    await app.tap(Strings.animations);
    await tester.tap(menuTab(AppDestination.home));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    await app.settle();

    const chosen = (
      theme: ThemeMode.light,
      accent: AppAccent.purple,
      darkBase: DarkBase.black,
      glass: false,
      motion: false,
    );
    app = await restart(app);
    expect(app.container.read(appearanceProvider), chosen);
    expect(colors(tester), AppColors.of(Brightness.light, AppAccent.purple));
    expect(find.byType(BackdropFilter), findsNothing);

    // Another user on the same phone.
    await app.signOut();
    expect(colors(tester), AppColors.of(Brightness.light, AppAccent.purple));
    app = await restart(app);
    expect(app.container.read(appearanceProvider), chosen);
  });

  testWidgets('the dark theme can have a grey background', (tester) async {
    var app = await open(tester);
    await app.tap(Strings.themeDark);
    await app.tap(Strings.darkBaseGrey);
    expect(colors(tester), AppColors.darkGrey);
    app = await restart(app);
    await app.go(AppRoutes.settings);
    expect(colors(tester), AppColors.darkGrey);

    // The light theme has no such choice, and keeps it for later.
    await app.tap(Strings.themeLight);
    expect(find.text(Strings.darkBase), findsNothing);
    expect(colors(tester), AppColors.light);
    await app.tap(Strings.themeDark);
    expect(colors(tester), AppColors.darkGrey);
  });

  testWidgets('the first frame has the stored look', (tester) async {
    final frames = <AppColors>{};
    tester.binding.addPersistentFrameCallback((_) {
      final page = find.byType(AppPage).evaluate();
      if (page.isNotEmpty) frames.add(page.last.colors);
    });
    await open(
      tester,
      preferences: {'appearance.theme': 'light', 'appearance.accent': 'teal'},
    );
    expect(frames, {AppColors.of(Brightness.light, AppAccent.teal)});
  });

  test('a damaged value becomes its default and leaves the others', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final (stored, expected) in <(Map<String, Object>, Appearance)>[
      ({}, AppearanceStore.defaults),
      (
        {
          'appearance.theme': 'sepia',
          'appearance.accent': 'teal',
          'appearance.darkBase': 1,
          'appearance.glass': false,
          'appearance.motion': 'yes',
        },
        (
          theme: ThemeMode.system,
          accent: AppAccent.teal,
          darkBase: DarkBase.black,
          glass: false,
          motion: true,
        ),
      ),
      (
        {
          'appearance.theme': 3,
          'appearance.accent': 'gold',
          'appearance.darkBase': 'grey',
          'appearance.glass': 0,
          'appearance.motion': false,
        },
        (
          theme: ThemeMode.system,
          accent: AppAccent.graphite,
          darkBase: DarkBase.grey,
          glass: true,
          motion: false,
        ),
      ),
    ]) {
      expect((await _openStore(stored)).read(), expected);
    }
    expect(const AppearanceStore(null).read(), AppearanceStore.defaults);
    await const AppearanceStore(null).write(AppearanceStore.defaults);
  });

  testWidgets('the status bar follows the app and not the phone', (
    tester,
  ) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final app = await open(tester);
    Brightness? icons() => tester
        .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
          find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first,
        )
        .value
        .statusBarIconBrightness;
    expect(icons(), Brightness.light);

    await app.tap(Strings.themeLight);
    expect(icons(), Brightness.dark);
  });

  testWidgets('the switch shows the choice while the phone removes motion', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final app = await open(tester);

    expect(switchOf(tester, Strings.animations), isTrue);
    // Glass is another setting.
    expect(find.byType(BackdropFilter), findsOneWidget);
    await tester.tap(menuTab(AppDestination.home));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    await app.settle();
  });

  testWidgets('says name and state of colours and switches', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    expect(
      tester.getSemantics(find.bySemanticsLabel(Strings.accentTeal)),
      isSemantics(isButton: true, isSelected: false, hasTapAction: true),
    );
    expect(
      tester.getSemantics(
        find.descendant(
          of: find.byType(AccentRow),
          matching: find.bySemanticsLabel(Strings.accentGraphite),
        ),
      ),
      isSemantics(isButton: true, isSelected: true),
    );
    expect(
      tester.getSemantics(find.text(Strings.glassEffect)),
      isSemantics(isToggled: true, hasTapAction: true),
    );
    semantics.dispose();
  });
}
