import 'package:flutter/material.dart';

import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../providers/form_notifier.dart';
import '../../providers/server_providers.dart';
import '../../widgets/widgets.dart';

/// Name and description of a server, on screen 5 and in the sheet of screen 6.
class ServerFormFields extends StatelessWidget {
  const ServerFormFields({
    super.key,
    required this.form,
    required this.name,
    required this.description,
    required this.onChanged,
    required this.onSubmitted,
  });

  final FormStatus form;
  final TextEditingController name;
  final TextEditingController description;

  /// Gets the name of the field, see [ServerFields].
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.s16,
      children: [
        AppTextField(
          label: Strings.serverName,
          hint: Strings.serverNameHint,
          controller: name,
          enabled: !form.busy,
          error: form.errors[ServerFields.name],
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          onChanged: (_) => onChanged(ServerFields.name),
        ),
        AppTextField(
          label: Strings.serverDescription,
          hint: Strings.serverDescriptionHint,
          controller: description,
          enabled: !form.busy,
          error: form.errors[ServerFields.description],
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          onChanged: (_) => onChanged(ServerFields.description),
          onSubmitted: (_) => onSubmitted(),
        ),
      ],
    );
  }
}
