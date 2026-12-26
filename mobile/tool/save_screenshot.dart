import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Runs [body] with real shadows. Tests draw them as solid shapes, because blurring
/// differs between computers.
Future<void> withShadows(Future<void> Function() body) async {
  debugDisableShadows = false;
  try {
    await body();
  } finally {
    debugDisableShadows = true;
  }
}

/// Writes what is inside the outermost [RepaintBoundary] to
/// `build/screenshots/[name].png`. With [settled] off it takes the frame that is on the
/// screen, for looking at a movement.
Future<void> saveScreenshot(
  WidgetTester tester,
  String name, {
  bool settled = true,
}) async {
  if (settled) {
    await tester.pump();
    // Moves the spinner past its first frame, which is only a dot.
    await tester.pump(const Duration(milliseconds: 400));
  }
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byType(RepaintBoundary).first,
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final file = File('build/screenshots/$name.png');
    await file.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
  });
}
