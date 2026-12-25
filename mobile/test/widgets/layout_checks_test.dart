import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/app.dart';
import '../support/layout_checks.dart';

/// The size check of the screens has to find targets that are too small.
void main() {
  Widget target(double height, {double? width = 40}) => Semantics(
    label: 'Test',
    button: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {},
      child: SizedBox(width: width, height: height),
    ),
  );

  final isReported = throwsA(isA<TestFailure>());

  testWidgets('reports a small target', (tester) async {
    await tester.pumpWidget(testComponent(target(40)));
    await expectLater(expectAccessibleTargets(tester), isReported);
    await tester.pumpWidget(testComponent(target(48, width: 48)));
    await expectAccessibleTargets(tester);
  });

  testWidgets('reports one that fills a card', (tester) async {
    await tester.pumpWidget(
      testComponent(
        SurfaceCard(padding: EdgeInsets.zero, child: target(40, width: 200)),
      ),
    );
    await expectLater(expectAccessibleTargets(tester), isReported);
  });

  /// A list at the top left corner, with room above the target.
  Future<ScrollController> scroll(WidgetTester tester, double height) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      testApp(
        Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 300,
            height: 300,
            child: SingleChildScrollView(
              controller: controller,
              padding: const EdgeInsets.fromLTRB(20, 60, 20, 600),
              child: Align(
                alignment: Alignment.topLeft,
                child: target(height, width: 100),
              ),
            ),
          ),
        ),
      ),
    );
    return controller;
  }

  testWidgets('reports one in a list, but not what is half scrolled away', (
    tester,
  ) async {
    await scroll(tester, 40);
    await expectLater(expectAccessibleTargets(tester), isReported);

    final controller = await scroll(tester, 48);
    controller.jumpTo(80);
    await tester.pump();
    await expectAccessibleTargets(tester);
  });
}
