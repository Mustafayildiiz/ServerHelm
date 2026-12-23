import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/main.dart';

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

/// Wraps [home] like the real app does. [textScale] and [disableAnimations]
/// replace the system settings.
Widget testApp(
  Widget home, {
  Brightness brightness = Brightness.dark,
  double textScale = 1,
  bool disableAnimations = false,
  bool reduceTransparency = false,
}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: brightness == Brightness.dark ? AppTheme.dark : AppTheme.light,
    locale: const Locale('tr'),
    supportedLocales: const [Locale('tr')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
        disableAnimations: disableAnimations,
      ),
      child: AppFrame(reduceTransparency: reduceTransparency, child: child!),
    ),
    home: home,
  );
}

/// A widget on a plain screen, for component tests.
Widget testComponent(
  Widget child, {
  Brightness brightness = Brightness.dark,
  double textScale = 1,
  bool disableAnimations = false,
  bool reduceTransparency = false,
}) => testApp(
  Scaffold(
    body: Center(
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    ),
  ),
  brightness: brightness,
  textScale: textScale,
  disableAnimations: disableAnimations,
  reduceTransparency: reduceTransparency,
);
