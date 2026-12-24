import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/core/wait.dart';
import 'package:serverhelm/providers/app_providers.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/app.dart';
import '../support/layout_checks.dart';

void main() {
  group('SubmitButton', () {
    var slept = Duration.zero;
    var taps = 0;
    setUp(() {
      slept = Duration.zero;
      taps = 0;
    });

    Widget button(WidgetTester tester, {Wait? wait}) => ProviderScope(
      overrides: [
        clockProvider.overrideWithValue(
          () => tester.binding.clock.now().add(slept),
        ),
      ],
      child: testComponent(
        SubmitButton(label: 'Gönder', wait: wait, onPressed: () => taps++),
      ),
    );

    testWidgets('counts down and opens again', (tester) async {
      final wait = Wait(
        tester.binding.clock.now(),
        const Duration(seconds: 60),
      );
      await tester.pumpWidget(button(tester, wait: wait));
      expect(find.text('Gönder · 01:00'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Gönder · 00:59'), findsOneWidget);
      await tester.tap(find.byType(AppButton));
      expect(taps, 0);

      await tester.pump(const Duration(seconds: 58));
      expect(find.text('Gönder · 00:01'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Gönder'), findsOneWidget);
      await tester.tap(find.byType(AppButton));
      expect(taps, 1);
    });

    testWidgets('stays right while the phone sleeps', (tester) async {
      final wait = Wait(
        tester.binding.clock.now(),
        const Duration(seconds: 60),
      );
      await tester.pumpWidget(button(tester, wait: wait));

      slept = const Duration(milliseconds: 40300);
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.text('Gönder · 00:20'), findsOneWidget);
      // The next change comes with the end of the shown second.
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.text('Gönder · 00:19'), findsOneWidget);
    });

    testWidgets('starts when a wait arrives later', (tester) async {
      await tester.pumpWidget(button(tester));
      expect(find.text('Gönder'), findsOneWidget);
      await tester.pumpWidget(
        button(
          tester,
          wait: Wait(tester.binding.clock.now(), const Duration(minutes: 15)),
        ),
      );
      expect(find.text('Gönder · 15:00'), findsOneWidget);
    });
  });

  group('AppLink', () {
    testWidgets('its touch area fills the space to its neighbours', (
      tester,
    ) async {
      await tester.pumpWidget(
        testComponent(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppLink(label: 'Girişe dön', onPressed: () {}),
              AppLink.small(label: 'Parolamı unuttum', onPressed: () {}),
              AppLink(label: 'Kısa', gap: AppSpacing.s12, onPressed: () {}),
            ],
          ),
        ),
      );
      double height(String label) =>
          tester.getSize(find.widgetWithText(AppLink, label)).height;
      expect(height('Girişe dön'), 24 + 2 * 16);
      expect(height('Parolamı unuttum'), 20 + 2 * 16);
      expect(height('Kısa'), 48);
      await expectAccessibleTargets(tester);
    });

    testWidgets('is a plain text without an action', (tester) async {
      await tester.pumpWidget(
        testComponent(const AppLink.small(label: 'Bekle', onPressed: null)),
      );
      final style = tester
          .widget<RichText>(
            find.descendant(
              of: find.byType(AppLink),
              matching: find.byType(RichText),
            ),
          )
          .text
          .style!;
      expect(style.color, AppColors.dark.textSecondary);
      expect(style.fontWeight, FontWeight.w400);
    });
  });

  testWidgets('PasswordRules shows and says which rules are met', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      testComponent(const PasswordRules(longEnough: true, matching: false)),
    );
    expect(find.byIcon(AppIcons.checkCircle), findsOneWidget);
    expect(find.byIcon(AppIcons.xCircle), findsOneWidget);
    expect(
      tester.getSemantics(find.text('En az 10 karakter')),
      isSemantics(
        label: 'En az 10 karakter',
        hasCheckedState: true,
        isChecked: true,
      ),
    );
    expect(
      tester.getSemantics(find.text('Parolalar eşleşiyor')),
      isSemantics(
        label: 'Parolalar eşleşiyor',
        hasCheckedState: true,
        isChecked: false,
      ),
    );
    semantics.dispose();
  });

  testWidgets('a tap on the code never puts the cursor between digits', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(testComponent(CodeField(controller: controller)));
    Future<void> tapFirstCell() async {
      await tester.tapAt(
        tester.getTopLeft(find.byType(CodeField)) + const Offset(8, 28),
      );
      await tester.pump(const Duration(seconds: 1));
    }

    await tester.enterText(find.byType(TextField), '482');
    await tapFirstCell();
    expect(controller.selection, const TextSelection.collapsed(offset: 3));

    // A full field is replaced as a whole.
    await tester.enterText(find.byType(TextField), '482915');
    await tapFirstCell();
    expect(
      controller.selection,
      const TextSelection(baseOffset: 0, extentOffset: 6),
    );
  });
}
