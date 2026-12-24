import 'package:flutter/painting.dart';

/// Spacing scale (MASTER §4).
abstract final class AppSpacing {
  static const double s4 = 4;
  static const double s8 = 8;
  static const double s12 = 12;
  static const double s16 = 16;
  static const double s20 = 20;
  static const double s24 = 24;
  static const double s32 = 32;
  static const double s40 = 40;
  static const double s48 = 48;

  /// Screen edge in portrait and landscape.
  static const double edge = s16;
  static const double edgeLandscape = s24;
}

/// Radius scale (MASTER §4). No other value is allowed.
abstract final class AppRadii {
  static const r8 = BorderRadius.all(Radius.circular(8));
  static const r12 = BorderRadius.all(Radius.circular(12));
  static const r16 = BorderRadius.all(Radius.circular(16));
  static const r24 = BorderRadius.all(Radius.circular(24));
  static const r24Top = BorderRadius.vertical(top: Radius.circular(24));
  static const full = BorderRadius.all(Radius.circular(999));
}

/// Component measurements (BILESENLER). Heights of components that contain
/// text are minimums, so that they grow with the text scale.
abstract final class AppSizes {
  /// Smallest allowed touch target.
  static const double touch = 48;

  static const double iconSmall = 16;
  static const double iconCaret = 20;
  static const double icon = 24;
  static const double iconLarge = 32;

  static const double border = 1;
  static const double focusBorder = 2;

  static const double badge = 28;
  static const double button = 48;
  static const double spinner = 20;
  static const double spinnerStroke = 2;
  static const double chip = 40;
  static const double segment = 48;
  static const double segmentItem = 40;
  static const double meter = 8;
  static const double field = 48;
  static const double codeCellWidth = 48;
  static const double codeCellHeight = 56;

  /// Round icon or avatar at the start of a card or row.
  static const double leading = 40;

  static const double statCard = 120;
  static const double chart = 80;
  static const double chartAxis = 16;
  static const double chartLine = 2;
  static const double memberRow = 68;
  static const double row = 56;
  static const double feedbackIcon = 64;
  static const double skeletonLine = 16;
  static const double logMaxHeight = 320;
  static const double unreadDot = 8;

  // QR viewfinder, with the corner lines around the place for the code.
  static const double viewfinderWidth = 280;
  static const double viewfinderHeight = 240;
  static const double viewfinderCorner = 30;
  static const double viewfinderLine = 3;

  static const double brandTile = 64;
  static const double messageTile = 72;

  /// Narrowest title that still reads well next to a badge, at text scale 1;
  /// below this the badge moves under the title.
  static const double minTitle = 96;

  static const double topBar = 56;
  static const double topBarCapsule = 50;
  static const double topBarCircle = 44;

  /// Touch area of a top bar circle beyond its visible edge, per side.
  static const double topBarOverhang = (touch - topBarCircle) / 2;

  static const double tabBar = 60;
  static const double tabItem = 50;
  static const double railWidth = 80;
  static const double railItem = 56;
  static const double railMargin = 12;

  static const double fab = 56;

  /// Gap between the floating button and the tab bar below it.
  static const double fabGap = 20;

  static const double snackbar = 50;

  /// Gap between a snackbar and the tab bar below it.
  static const double snackbarGap = 40;

  static const double dialogWidth = 312;
  static const double menuWidth = 240;
  static const double menuItem = 48;
  static const double sheetMaxWidth = 520;
  static const double sheetMaxHeightFactor = 0.9;
  static const double sheetHandleWidth = 36;
  static const double sheetHandleHeight = 5;

  /// Content padding of a screen: under the top bar and above the tab bar.
  static const double pageTop = 72;
  static const double pageBottom = 96;

  /// Content padding of a screen without navigation (identity screens).
  static const double identityTop = 96;
  static const double identityBottom = 32;

  /// Top padding of the identity screens that only show a message.
  static const double messageTop = 120;
}
