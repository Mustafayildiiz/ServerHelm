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

    expect(weights(AppText.sans), {400, 500, 600});
    expect(weights(AppText.condensed), {600});
    expect(weights(AppText.mono), {400});
  });

  test('motion is short, exit shorter than entry (MASTER §7)', () {
    expect(AppMotion.enterDuration.inMilliseconds, inInclusiveRange(150, 250));
    expect(AppMotion.exitDuration.inMilliseconds, inInclusiveRange(150, 250));
    expect(AppMotion.exitDuration, lessThan(AppMotion.enterDuration));
    expect(AppMotion.sheetEnter, const Duration(milliseconds: 340));
    expect(AppMotion.sheetExit, const Duration(milliseconds: 220));
    expect(AppMotion.lensLead, const Duration(milliseconds: 240));
    expect(AppMotion.lensTrail, const Duration(milliseconds: 500));
  });

  test('a palette is the same object every time', () {
    for (final brightness in Brightness.values) {
      for (final accent in AppAccent.values) {
        for (final base in DarkBase.values) {
          expect(
            AppTheme.of(brightness, accent, base),
            same(AppTheme.of(brightness, accent, base)),
          );
          expect(
            AppColors.of(brightness, accent, base),
            same(AppColors.of(brightness, accent, base)),
          );
        }
      }
    }
    expect(
      AppTheme.of(Brightness.light, AppAccent.blue, DarkBase.grey),
      same(AppTheme.of(Brightness.light, AppAccent.blue)),
    );
    expect(
      AppTheme.of(Brightness.dark, AppAccent.blue, DarkBase.grey),
      isNot(same(AppTheme.of(Brightness.dark, AppAccent.blue))),
    );
  });

  for (final name in TerminalColors.values) {
    for (final brightness in Brightness.values) {
      test('the terminal is readable: ${name.name}, ${brightness.name}', () {
        final palette = TerminalPalette.of(
          name,
          AppColors.of(brightness, AppAccent.graphite),
          brightness,
        );
        for (final color in [
          palette.foreground,
          palette.dim,
          ?palette.bright,
          palette.ansi.red,
          palette.ansi.green,
          palette.ansi.yellow,
          palette.ansi.blue,
          palette.ansi.magenta,
          palette.ansi.cyan,
        ]) {
          expect(
            _contrast(color, palette.background),
            greaterThanOrEqualTo(4.5),
            reason: '$color',
          );
        }
      });
    }
  }

  // NFR-07: at least 4.5:1 for text, for every colour the user can pick.
  for (final (theme, brightness, base) in [
    ('dark', Brightness.dark, DarkBase.black),
    ('grey', Brightness.dark, DarkBase.grey),
    ('light', Brightness.light, DarkBase.black),
  ]) {
    for (final accent in AppAccent.values) {
      final c = AppColors.of(brightness, accent, base);
      group('contrast, $theme theme, ${accent.name}:', () {
        void check(String what, Color text, List<Color> layers) {
          test(what, () {
            expect(
              _contrast(text, _flatten(layers)),
              greaterThanOrEqualTo(4.5),
            );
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

        // Badges and offline notes sit on cards.
        check('success badge', c.success, [c.surface, c.successBg]);
        check('warning badge', c.warning, [c.surface, c.warningBg]);
        check('error badge', c.error, [c.surface, c.errorBg]);
        check('neutral badge', c.neutral, [c.surface, c.neutralBg]);

        // Info boxes sit on the canvas.
        check('info box', c.textSecondary, [c.canvas, c.accentSubtle]);
        check('warning box', c.textSecondary, [c.canvas, c.warningBg]);
        check('error box', c.textSecondary, [c.canvas, c.errorBg]);

        check('selected tab, opaque', c.accentBar, [c.opaqueActive]);
        check('floating surface', c.textPrimary, [c.opaqueBar]);
        check('menu item, danger', c.error, [c.opaqueBar]);
        for (final (under, background) in [
          ('canvas', c.canvas),
          ('cards', c.surface),
        ]) {
          check('glass menu over $under', c.textSecondary, [
            background,
            c.glassBar,
          ]);
          check('selected tab over $under', c.accentBar, [
            background,
            c.glassBar,
            c.glassActive,
          ]);
        }
      });
    }
  }
}

/// Paints translucent [layers] on top of each other, the first one is opaque.
Color _flatten(List<Color> layers) =>
    layers.reduce((below, layer) => Color.alphaBlend(layer, below));

double _contrast(Color a, Color b) {
  final (la, lb) = (a.computeLuminance(), b.computeLuminance());
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}
