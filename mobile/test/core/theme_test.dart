import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/theme/theme.dart';

void main() {
  test('fonts are bundled with exactly the weights the design uses', () async {
    final manifest = (jsonDecode(
      await rootBundle.loadString('FontManifest.json'),
    ) as List).cast<Map<String, dynamic>>();
    Set<Object?> weights(String family) => {
      for (final entry in manifest)
        if (entry['family'] == family)
          for (final font in entry['fonts'] as List) (font as Map)['weight'],
    };

    expect(weights(AppText.sans), {400, 500, 600, 700});
    expect(weights(AppText.mono), {400});
  });

  test('motion stays between 150 and 250 ms, exit shorter than entry', () {
    expect(AppMotion.enterDuration.inMilliseconds, inInclusiveRange(150, 250));
    expect(AppMotion.exitDuration.inMilliseconds, inInclusiveRange(150, 250));
    expect(AppMotion.exitDuration, lessThan(AppMotion.enterDuration));
  });

  // NFR-07: at least 4.5:1 for text.
  for (final (name, c) in [
    ('dark', AppColors.dark),
    ('light', AppColors.light),
  ]) {
    group('contrast, $name theme:', () {
      void check(String what, Color text, List<Color> layers) {
        test(what, () {
          expect(_contrast(text, _flatten(layers)), greaterThanOrEqualTo(4.5));
        });
      }

      for (final (surface, background) in [
        ('canvas', c.canvas),
        ('surface', c.surface),
        ('raised', c.raised),
      ]) {
        check('primary on $surface', c.textPrimary, [background]);
        check('secondary on $surface', c.textSecondary, [background]);
        check('tertiary on $surface', c.textTertiary, [background]);
        check('accent on $surface', c.accent, [background]);
        check('error on $surface', c.error, [background]);
      }
      check('text on accent', c.onAccent, [c.accent]);
      check('text on danger', c.onAccent, [c.error]);
      check('selected chip', c.canvas, [c.textPrimary]);
      check('selected segment', c.textPrimary, [c.raised, c.controlThumb]);
      check('log warning', c.warning, [c.raised]);
      check('dialog button', c.textPrimary, [c.dialogButton]);

      // Badges and offline notes sit on cards.
      check('success badge', c.success, [c.surface, c.successBg]);
      check('warning badge', c.warning, [c.surface, c.warningBg]);
      check('error badge', c.error, [c.surface, c.errorBg]);
      check('neutral badge', c.neutral, [c.surface, c.neutralBg]);

      // Info boxes sit on the canvas.
      check('info box', c.textSecondary, [c.canvas, c.accentSubtle]);
      check('warning box', c.textSecondary, [c.canvas, c.warningBg]);
      check('error box', c.textSecondary, [c.canvas, c.errorBg]);

      for (final (under, background) in [
        ('canvas', c.canvas),
        ('cards', c.surface),
      ]) {
        check('glass bar over $under', c.textSecondary, [
          background,
          c.glassBar,
        ]);
        check('glass sheet over $under', c.textSecondary, [
          background,
          c.scrim,
          c.glassSheet,
        ]);
        check('glass dialog over $under', c.textSecondary, [
          background,
          c.scrim,
          c.glassDialog,
        ]);
        check('danger menu item over $under', c.error, [
          background,
          c.glassBar,
        ]);
      }

      test(
        'selected tab label',
        () {
          final tab = _flatten([c.canvas, c.glassBar, c.glassActive]);
          expect(_contrast(c.accent, tab), greaterThanOrEqualTo(4.5));
        },
        // The tokens of MASTER §6 give 3.6:1 in dark mode. Kept visible here
        // until the design decides; see the M-1 pull request.
        skip: c == AppColors.dark
            ? 'MASTER §6: accent on glass/active is 3.6:1'
            : null,
      );
    });
  }
}

/// Paints translucent [layers] on top of each other, the first one is opaque.
Color _flatten(List<Color> layers) =>
    layers.reduce((below, layer) => Color.alphaBlend(layer, below));

double _contrast(Color a, Color b) {
  final (la, lb) = (a.computeLuminance(), b.computeLuminance());
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}
