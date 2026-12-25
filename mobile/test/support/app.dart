import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/main.dart';
import 'package:serverhelm/widgets/widgets.dart';

/// Design sizes of docs/05.
const portrait = Size(360, 800);
const landscape = Size(800, 360);

/// Sets the size of the test screen for the current test, at 1 pixel per dp.
void setScreen(WidgetTester tester, Size size) {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size;
  addTearDown(tester.view.reset);
}

/// The card of a server with this status. The card only shows its icon.
Finder serverCard(String status) => find.byWidgetPredicate(
  (widget) => widget is ServerCard && widget.status.label == status,
);

/// The touch area of a tab in the menu. Only the selected tab shows its name.
Finder menuTab(AppDestination destination) => find.byKey(ValueKey(destination));

/// Wraps [home] like the real app does. [textScale] and [disableAnimations]
/// replace the system settings, [glass] and [motion] are the settings of the user.
Widget testApp(
  Widget home, {
  Brightness brightness = Brightness.dark,
  AppAccent accent = AppAccent.graphite,
  double textScale = 1,
  bool disableAnimations = false,
  bool glass = true,
  bool motion = true,
}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.of(brightness, accent),
    locale: const Locale('tr'),
    supportedLocales: const [Locale('tr')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
        disableAnimations: disableAnimations,
      ),
      child: AppFrame(glass: glass, motion: motion, child: child!),
    ),
    home: home,
  );
}

/// A widget on a plain screen, for component tests.
Widget testComponent(
  Widget child, {
  Brightness brightness = Brightness.dark,
  AppAccent accent = AppAccent.graphite,
  double textScale = 1,
  bool disableAnimations = false,
  bool glass = true,
  bool motion = true,
}) => testApp(
  Scaffold(
    body: Center(
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    ),
  ),
  brightness: brightness,
  accent: accent,
  textScale: textScale,
  disableAnimations: disableAnimations,
  glass: glass,
  motion: motion,
);
