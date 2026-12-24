import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/strings.dart';
import '../core/theme/theme.dart';
import 'app_page.dart';
import 'field_error.dart';
import 'tappable.dart';

/// `Field/Text`: a label that is always visible, the input and an error line.
class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    required this.label,
    this.controller,
    this.focusNode,
    this.hint,
    this.error,
    this.obscure = false,
    this.enabled = true,
    this.readOnly = false,
    this.autofocus = false,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.autofillHints,
    this.inputFormatters,
    this.suffix,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
  });

  final String label;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? hint;

  /// Error text; `null` when the value is fine.
  final String? error;

  /// Hides the text and adds a show/hide button. For passwords.
  final bool obscure;
  final bool enabled;
  final bool readOnly;
  final bool autofocus;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;

  /// 48 dp widget at the end of the input, for example a [Tappable] icon.
  final Widget? suffix;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onTap;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  late bool _hidden = widget.obscure;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.s8,
      children: [
        ExcludeSemantics(
          child: Text(
            widget.label,
            style: AppText.footnoteStrong.copyWith(color: colors.textSecondary),
          ),
        ),
        Semantics(
          label: widget.label,
          child: TextField(
            controller: widget.controller,
            focusNode: widget.focusNode,
            enabled: widget.enabled,
            readOnly: widget.readOnly,
            autofocus: widget.autofocus,
            obscureText: _hidden,
            autocorrect:
                !widget.obscure &&
                widget.keyboardType != TextInputType.emailAddress,
            enableSuggestions: !widget.obscure,
            keyboardType: widget.keyboardType,
            textInputAction: widget.textInputAction,
            textCapitalization: widget.textCapitalization,
            autofillHints: widget.autofillHints,
            inputFormatters: widget.inputFormatters,
            scrollPadding: _scrollPadding(context),
            style: AppText.body.copyWith(
              color: widget.enabled ? colors.textPrimary : colors.textTertiary,
            ),
            decoration: fieldDecoration(
              context,
              hint: widget.hint,
              hasError: widget.error != null,
              suffix: widget.suffix ?? _visibilityButton(),
            ),
            onChanged: widget.onChanged,
            onSubmitted: widget.onSubmitted,
            onTap: widget.onTap,
          ),
        ),
        if (widget.error case final error?) FieldError(error),
      ],
    );
  }

  /// Keeps the field clear of the title bar, which floats above the page.
  EdgeInsets _scrollPadding(BuildContext context) {
    const space = EdgeInsets.all(AppSpacing.s20);
    final page = context.findAncestorWidgetOfExactType<AppPage>();
    if (page?.topBar?.title == null) return space;
    return space.copyWith(
      top:
          MediaQuery.viewPaddingOf(context).top +
          AppSizes.pageTop +
          AppSpacing.s12,
    );
  }

  Widget? _visibilityButton() {
    if (!widget.obscure) return null;
    return Tappable(
      onTap: () => setState(() => _hidden = !_hidden),
      semanticLabel: _hidden ? Strings.showPassword : Strings.hidePassword,
      child: Icon(
        _hidden ? AppIcons.eye : AppIcons.eyeSlash,
        size: AppSizes.icon,
        color: context.colors.textSecondary,
      ),
    );
  }
}

/// Fill, padding and borders shared by text inputs. There is no border at rest;
/// focus and error draw a 2 dp one.
InputDecoration fieldDecoration(
  BuildContext context, {
  String? hint,
  bool hasError = false,
  Widget? prefix,
  Widget? suffix,
  BorderRadius borderRadius = AppRadii.r12,
}) {
  final colors = context.colors;
  OutlineInputBorder border(Color? color) => OutlineInputBorder(
    borderRadius: borderRadius,
    // Would be added to the padding.
    gapPadding: 0,
    borderSide: color == null
        ? BorderSide.none
        : BorderSide(color: color, width: AppSizes.focusBorder),
  );
  final resting = border(hasError ? colors.error : null);
  const slot = BoxConstraints(
    minWidth: AppSizes.touch,
    minHeight: AppSizes.touch,
  );

  return InputDecoration(
    isDense: true,
    filled: true,
    fillColor: colors.raised,
    hoverColor: Colors.transparent,
    hintText: hint,
    hintStyle: AppText.body.copyWith(color: colors.textTertiary),
    constraints: const BoxConstraints(minHeight: AppSizes.field),
    contentPadding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.s16,
      vertical: AppSpacing.s12,
    ),
    prefixIcon: prefix,
    prefixIconConstraints: slot,
    suffixIcon: suffix,
    suffixIconConstraints: slot,
    border: resting,
    enabledBorder: resting,
    disabledBorder: border(null),
    focusedBorder: border(hasError ? colors.error : colors.accent),
  );
}
