import 'package:flutter/painting.dart';

/// Text styles (MASTER §3). Styles carry no colour: text inherits
/// `text/primary`, anything else is set with `style.copyWith(color: …)`.
///
/// Numbers that change on screen use [tabular], or the text moves with every refresh.
abstract final class AppText {
  /// Titles, names and values.
  static const condensed = 'BarlowSemiCondensed';
  static const sans = 'Barlow';
  static const mono = 'JetBrainsMono';

  static const largeTitle = TextStyle(
    fontFamily: condensed,
    fontSize: 36,
    height: 40 / 36,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Value in the middle of a gauge.
  static const gauge = TextStyle(
    fontFamily: condensed,
    fontSize: 28,
    height: 32 / 28,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  static const title = TextStyle(
    fontFamily: condensed,
    fontSize: 24,
    height: 28 / 24,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Heading of a section, written like a sentence.
  static const section = TextStyle(
    fontFamily: condensed,
    fontSize: 20,
    height: 24 / 20,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  static const headline = TextStyle(
    fontFamily: condensed,
    fontSize: 19,
    height: 24 / 19,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Name of a row, letters of an avatar.
  static const bodyStrong = TextStyle(
    fontFamily: condensed,
    fontSize: 18,
    height: 24 / 18,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Name of the selected tab, name under a gauge.
  static const tab = TextStyle(
    fontFamily: condensed,
    fontSize: 16,
    height: 20 / 16,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  static const body = TextStyle(
    fontFamily: sans,
    fontSize: 16,
    height: 24 / 16,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  static const button = TextStyle(
    fontFamily: sans,
    fontSize: 16,
    height: 24 / 16,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  static const callout = TextStyle(
    fontFamily: sans,
    fontSize: 15,
    height: 22 / 15,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  static const footnote = TextStyle(
    fontFamily: sans,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  static const footnoteStrong = TextStyle(
    fontFamily: sans,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Chart axis and labels of the side menu only.
  static const caption = TextStyle(
    fontFamily: sans,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Logs, identifiers and code.
  static const code = TextStyle(
    fontFamily: mono,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Largest supported text scale (NFR-06). Bigger system settings are clamped.
  static const maxScale = 1.3;
}

extension TabularFigures on TextStyle {
  /// Digits of equal width. Barlow's digits are proportional by default.
  TextStyle get tabular =>
      copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
}
