import 'package:flutter/material.dart';

import '../core/strings.dart';
import '../core/theme/theme.dart';
import 'app_icon_button.dart';
import 'app_text_field.dart';

/// `Bar/Search`. The filter button is shown only when [onFilter] is given.
class AppSearchBar extends StatelessWidget {
  const AppSearchBar({
    super.key,
    required this.hint,
    this.controller,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.onFilter,
    this.filterActive = false,
  });

  final String hint;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onFilter;

  /// Marks the filter button with an accent dot.
  final bool filterActive;

  @override
  Widget build(BuildContext context) {
    return Row(
      spacing: AppSpacing.s8,
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            onChanged: onChanged,
            onSubmitted: onSubmitted,
            textInputAction: TextInputAction.search,
            style: AppText.body,
            decoration: fieldDecoration(
              context,
              hint: hint,
              borderRadius: AppRadii.full,
              prefix: Padding(
                padding: const EdgeInsetsDirectional.only(
                  start: AppSpacing.s16,
                  end: AppSpacing.s12,
                ),
                child: Icon(
                  AppIcons.search,
                  size: AppSizes.icon,
                  color: context.colors.textSecondary,
                ),
              ),
            ),
          ),
        ),
        if (onFilter != null)
          AppIconButton(
            icon: AppIcons.funnel,
            label: filterActive ? Strings.filterActive : Strings.filter,
            showDot: filterActive,
            onPressed: onFilter,
          ),
      ],
    );
  }
}
