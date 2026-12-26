import 'package:flutter/material.dart';

import '../core/strings.dart';
import '../core/theme/theme.dart';
import 'app_text_field.dart';
import 'console_entry.dart';
import 'keyboard_space.dart';
import 'page_note.dart';
import 'tappable.dart';

/// `Chip/Command`: a suggestion of the console.
class CommandChip extends StatelessWidget {
  const CommandChip({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tappable(
    onTap: onTap,
    child: Container(
      constraints: const BoxConstraints(minHeight: AppSizes.chip),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s16,
        vertical: AppSpacing.s8,
      ),
      decoration: BoxDecoration(
        color: context.colors.raised,
        borderRadius: AppRadii.full,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [Flexible(child: Text(label, style: AppText.code))],
      ),
    ),
  );
}

enum ConsolePanelPlace {
  /// At the lower edge of the screen.
  below,

  /// To the right of the output.
  beside,

  /// The same, but the keyboard leaves only little height.
  besideLow,
}

/// `Console/Panel`: suggestions above the command line, or a question above its buttons.
///
/// [content] brings its own space at the sides and is as wide as the panel, so that
/// suggestions can scroll up to the edge.
class ConsolePanel extends StatelessWidget {
  const ConsolePanel({
    super.key,
    required this.place,
    required this.content,
    required this.controls,
  });

  final ConsolePanelPlace place;

  /// [ConsoleSuggestions] or [ConsoleQuestionText].
  final Widget content;

  /// [ConsoleInput] or `ConfirmButtons`.
  final Widget controls;

  @override
  Widget build(BuildContext context) {
    final isBelow = place == ConsolePanelPlace.below;
    final isLow = place == ConsolePanelPlace.besideLow;
    // The chips have 4 dp of touch area above and below what is visible.
    final top = switch (place) {
      ConsolePanelPlace.below => AppSpacing.s8,
      ConsolePanelPlace.beside => AppSpacing.s12,
      ConsolePanelPlace.besideLow => AppSpacing.s4,
    };
    return Container(
      width: isBelow ? null : AppSizes.consolePanel,
      padding: EdgeInsets.only(
        top: top,
        bottom: isLow ? AppSpacing.s8 : AppSpacing.s16,
      ),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: isBelow ? AppRadii.r24Top : AppRadii.r14,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: isBelow ? MainAxisSize.min : MainAxisSize.max,
        children: [
          if (isBelow)
            content
          else
            Expanded(
              child: Align(
                alignment: isLow ? Alignment.bottomLeft : Alignment.topLeft,
                child: SingleChildScrollView(reverse: isLow, child: content),
              ),
            ),
          const SizedBox(height: AppSpacing.s8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
            child: controls,
          ),
          if (isBelow) const SystemBarSpace(),
        ],
      ),
    );
  }
}

/// What can be typed next, or the [hint] why there is nothing.
class ConsoleSuggestions extends StatelessWidget {
  const ConsoleSuggestions({
    super.key,
    required this.chips,
    this.hint,
    this.inOneLine = true,
  });

  final List<CommandChip> chips;
  final String? hint;

  /// Scrolls sideways instead of taking the lines it needs.
  final bool inOneLine;

  @override
  Widget build(BuildContext context) {
    const sides = EdgeInsets.symmetric(horizontal: AppSpacing.s16);
    if (hint case final hint?) {
      return Container(
        constraints: const BoxConstraints(minHeight: AppSizes.touch),
        alignment: Alignment.centerLeft,
        padding: sides,
        child: PageNote(hint),
      );
    }
    return inOneLine
        ? SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: sides,
            child: Row(spacing: AppSpacing.s8, children: chips),
          )
        : Padding(
            padding: sides,
            child: Wrap(spacing: AppSpacing.s8, children: chips),
          );
  }
}

/// Title and text of a question, in place of the suggestions.
class ConsoleQuestionText extends StatelessWidget {
  const ConsoleQuestionText({
    super.key,
    required this.title,
    required this.text,
  });

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.s16,
      vertical: AppSpacing.s4,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.s4,
      children: [
        Semantics(
          header: true,
          liveRegion: true,
          child: Text(title, style: AppText.section),
        ),
        Text(
          text,
          style: AppText.callout.copyWith(color: context.colors.textSecondary),
        ),
      ],
    ),
  );
}

/// The command line with its button. The keyboard stays open after sending.
class ConsoleInput extends StatelessWidget {
  const ConsoleInput({
    super.key,
    required this.controller,
    this.focusNode,
    required this.onSend,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      spacing: AppSpacing.s8,
      children: [
        Expanded(
          child: Semantics(
            label: Strings.command,
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              style: AppText.code,
              autocorrect: false,
              enableSuggestions: false,
              smartDashesType: SmartDashesType.disabled,
              smartQuotesType: SmartQuotesType.disabled,
              textInputAction: TextInputAction.send,
              // Without this the field would lose the focus.
              onEditingComplete: onSend,
              decoration:
                  fieldDecoration(
                    context,
                    hint: Strings.commandHint,
                    prefix: const Padding(
                      padding: EdgeInsets.only(
                        left: AppSpacing.s16,
                        right: AppSpacing.s8,
                      ),
                      child: ConsolePrompt(),
                    ),
                  ).copyWith(
                    hintStyle: AppText.code.copyWith(
                      color: colors.textTertiary,
                    ),
                    prefixIconConstraints: const BoxConstraints(),
                    constraints: const BoxConstraints(
                      minHeight: AppSizes.touch,
                    ),
                    contentPadding: const EdgeInsets.fromLTRB(
                      0,
                      AppSpacing.s12,
                      AppSpacing.s16,
                      AppSpacing.s12,
                    ),
                  ),
            ),
          ),
        ),
        Material(
          color: colors.accent,
          shape: const CircleBorder(),
          child: Tappable(
            onTap: onSend,
            semanticLabel: Strings.run,
            child: Icon(AppIcons.arrowUp, color: colors.onAccent),
          ),
        ),
      ],
    );
  }
}
