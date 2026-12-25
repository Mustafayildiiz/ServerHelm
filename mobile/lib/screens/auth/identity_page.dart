import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import '../../widgets/widgets.dart';

enum _Kind { entrance, form, message }

/// Layout of the screens without navigation (1, 2 and 18 to 23): a heading and what
/// belongs to it, below each other in portrait and side by side in landscape.
class IdentityPage extends StatelessWidget {
  /// Login and registration.
  const IdentityPage.entrance({
    super.key,
    this.tile,
    required this.title,
    required this.text,
    this.firstField,
    required this.children,
  }) : _kind = _Kind.entrance,
       onBack = null,
       endGap = 0;

  /// A form with a back button.
  const IdentityPage.form({
    super.key,
    required VoidCallback this.onBack,
    required this.title,
    required this.text,
    this.endGap = 0,
    required this.children,
  }) : _kind = _Kind.form,
       tile = null,
       firstField = null;

  /// Only a message. In portrait its buttons are at the bottom.
  const IdentityPage.message({
    super.key,
    this.onBack,
    required Widget this.tile,
    required this.title,
    required this.text,
    this.endGap = 0,
    required this.children,
  }) : _kind = _Kind.message,
       firstField = null;

  final _Kind _kind;
  final VoidCallback? onBack;
  final Widget? tile;
  final String title;
  final String text;

  /// `AppLink.gap` of a link at the end of [children]. The layout measures from its
  /// text and not from its touch area.
  final double endGap;

  /// Belongs to the heading: in landscape it stays below it on the left, so that the
  /// rest fits on the right.
  final Widget? firstField;

  /// Fields and buttons, with their own gaps.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final system = MediaQuery.viewPaddingOf(context);
    final centered = landscape && _kind != _Kind.entrance;
    final (top, bottom) = switch (_kind) {
      _ when centered => (AppSpacing.s16, AppSpacing.s16),
      _Kind.entrance when landscape => (AppSpacing.s32, AppSpacing.s16),
      _Kind.message => (AppSizes.messageTop, AppSizes.identityBottom - endGap),
      _ => (AppSizes.identityTop, AppSizes.identityBottom - endGap),
    };

    return AppPage(
      topBar: onBack == null ? null : GlassTopBar.back(onBack: onBack!),
      builder: (context, page) => LayoutBuilder(
        builder: (context, constraints) {
          final side = centered ? AppSpacing.s16 : 0.0;
          final padding = page.copyWith(
            left: page.left + side,
            right: page.right + side,
            top: system.top + top,
            bottom: system.bottom + bottom,
          );
          return SingleChildScrollView(
            padding: padding,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: math.max(
                  0,
                  constraints.maxHeight - padding.vertical,
                ),
              ),
              child: AutofillGroup(
                // An accepted password was already saved, see [savePassword].
                onDisposeAction: AutofillContextAction.cancel,
                // The same widgets in both directions: rotating the phone must not
                // replace the fields.
                child: Flex(
                  direction: landscape ? Axis.horizontal : Axis.vertical,
                  mainAxisAlignment: !landscape && _kind == _Kind.message
                      ? MainAxisAlignment.spaceBetween
                      : MainAxisAlignment.start,
                  crossAxisAlignment: centered
                      ? CrossAxisAlignment.center
                      : landscape
                      ? CrossAxisAlignment.start
                      : CrossAxisAlignment.stretch,
                  spacing: _kind == _Kind.entrance
                      ? AppSpacing.s16
                      : landscape
                      ? AppSpacing.s32
                      : AppSpacing.s24,
                  children: [
                    _half(
                      landscape,
                      // Keeps the heading clear of the back button.
                      EdgeInsets.symmetric(
                        vertical: landscape && onBack != null
                            ? AppSizes.topBar - AppSpacing.s16
                            : 0,
                      ),
                      [
                        ..._heading(context),
                        if (firstField case final field?) ...[formGap, field],
                      ],
                    ),
                    _half(
                      landscape,
                      EdgeInsets.only(top: centered ? endGap : 0),
                      children,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _half(bool landscape, EdgeInsets padding, List<Widget> children) =>
      Flexible(
        flex: landscape ? 1 : 0,
        fit: landscape ? FlexFit.tight : FlexFit.loose,
        // "Next" on the keyboard and a screen reader go through the left half first.
        child: FocusTraversalGroup(
          child: Semantics(
            container: true,
            explicitChildNodes: true,
            child: Padding(
              padding: padding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: children,
              ),
            ),
          ),
        ),
      );

  List<Widget> _heading(BuildContext context) {
    final gap = SizedBox(
      height: _kind == _Kind.entrance
          ? (tile == null ? AppSpacing.s8 : AppSpacing.s16)
          : AppSpacing.s12,
    );
    return [
      if (tile case final tile?) ...[
        Align(alignment: Alignment.centerLeft, child: tile),
        gap,
      ],
      Semantics(header: true, child: Text(title, style: AppText.largeTitle)),
      gap,
      Text(
        text,
        style: AppText.body.copyWith(color: context.colors.textSecondary),
      ),
    ];
  }
}

/// Space between two fields, or between a field and a button.
const formGap = SizedBox(height: AppSpacing.s16);
