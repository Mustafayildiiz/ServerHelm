import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/strings.dart';
import '../core/theme/theme.dart';
import 'field_error.dart';

/// `Field/Code`: digits shown in separate cells.
///
/// The cells are only drawn; one invisible text field on top of them takes the
/// input, so typing, pasting (`482 915` works too) and one-time-code autofill
/// behave like in any other field.
class CodeField extends StatefulWidget {
  const CodeField({
    super.key,
    this.controller,
    this.focusNode,
    this.length = 6,
    this.error,
    this.enabled = true,
    this.autofocus = false,
    this.onChanged,
    this.onCompleted,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final int length;
  final String? error;
  final bool enabled;
  final bool autofocus;
  final ValueChanged<String>? onChanged;

  /// Called when the last digit is entered.
  final ValueChanged<String>? onCompleted;

  @override
  State<CodeField> createState() => _CodeFieldState();
}

class _CodeFieldState extends State<CodeField> {
  TextEditingController? _ownController;
  FocusNode? _ownFocusNode;

  TextEditingController get _controller =>
      widget.controller ?? (_ownController ??= TextEditingController());
  FocusNode get _focusNode =>
      widget.focusNode ?? (_ownFocusNode ??= FocusNode());

  @override
  void dispose() {
    _ownController?.dispose();
    _ownFocusNode?.dispose();
    super.dispose();
  }

  void _handleChanged(String code) {
    widget.onChanged?.call(code);
    if (code.length == widget.length) widget.onCompleted?.call(code);
  }

  /// The cursor cannot be seen, so a tap must not put it between two digits. In a full
  /// field the next digit, or a pasted code, replaces everything.
  void _handleTap() {
    final length = _controller.text.length;
    _controller.selection = TextSelection(
      baseOffset: length == widget.length ? 0 : length,
      extentOffset: length,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.s16,
      children: [
        Stack(
          children: [
            ExcludeSemantics(
              child: ListenableBuilder(
                listenable: Listenable.merge([_controller, _focusNode]),
                builder: (context, _) => _cells(context),
              ),
            ),
            Positioned.fill(child: _input(context)),
          ],
        ),
        if (widget.error case final error?) FieldError(error),
      ],
    );
  }

  Widget _cells(BuildContext context) {
    final colors = context.colors;
    final text = _controller.text;
    final active = _focusNode.hasFocus
        ? text.length.clamp(0, widget.length - 1)
        : null;

    Color? border(int index) {
      if (widget.error != null) return colors.error;
      return index == active ? colors.accent : null;
    }

    return Row(
      spacing: AppSpacing.s8,
      children: [
        for (var i = 0; i < widget.length; i++)
          Flexible(
            child: Container(
              constraints: const BoxConstraints(
                maxWidth: AppSizes.codeCellWidth,
                minHeight: AppSizes.codeCellHeight,
              ),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.raised,
                borderRadius: AppRadii.r12,
              ),
              foregroundDecoration: BoxDecoration(
                borderRadius: AppRadii.r12,
                border: switch (border(i)) {
                  null => null,
                  final color => Border.all(
                    color: color,
                    width: AppSizes.focusBorder,
                  ),
                },
              ),
              child: Text(
                i < text.length ? text[i] : '',
                style: AppText.title.tabular.copyWith(
                  color: widget.enabled
                      ? colors.textPrimary
                      : colors.textTertiary,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _input(BuildContext context) {
    return TextSelectionTheme(
      data: const TextSelectionThemeData(
        selectionColor: Colors.transparent,
        selectionHandleColor: Colors.transparent,
      ),
      child: Semantics(
        label: Strings.verificationCode,
        child: TextField(
          controller: _controller,
          focusNode: _focusNode,
          enabled: widget.enabled,
          autofocus: widget.autofocus,
          keyboardType: TextInputType.number,
          autofillHints: const [AutofillHints.oneTimeCode],
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(widget.length),
          ],
          onChanged: _handleChanged,
          onTap: _handleTap,
          showCursor: false,
          expands: true,
          maxLines: null,
          style: AppText.title.copyWith(color: Colors.transparent),
          decoration: const InputDecoration(border: InputBorder.none),
        ),
      ),
    );
  }
}
