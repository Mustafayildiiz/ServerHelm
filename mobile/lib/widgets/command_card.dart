import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/strings.dart';
import '../core/theme/theme.dart';
import 'app_icon_button.dart';
import 'list_group.dart';

/// A command to run on the server, with a button that copies it.
class CommandCard extends StatefulWidget {
  const CommandCard({super.key, this.text, required this.command});

  /// Above the command.
  final String? text;
  final String command;

  @override
  State<CommandCard> createState() => _CommandCardState();
}

class _CommandCardState extends State<CommandCard> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.command));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) => SurfaceCard(
    child: Row(
      spacing: AppSpacing.s12,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.s4,
            children: [
              if (widget.text case final text?)
                Text(
                  text,
                  style: AppText.callout.copyWith(
                    color: context.colors.textSecondary,
                  ),
                ),
              Text(widget.command, style: AppText.code),
            ],
          ),
        ),
        AppIconButton(
          icon: _copied ? AppIcons.check : AppIcons.copy,
          label: Strings.copy,
          onPressed: _copy,
        ),
      ],
    ),
  );
}
