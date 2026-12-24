import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../providers/server_providers.dart';
import '../../widgets/widgets.dart';
import 'server_fields.dart';

/// 5, step 1. Name and description of a new server.
class AddServerScreen extends ConsumerStatefulWidget {
  const AddServerScreen({super.key});

  @override
  ConsumerState<AddServerScreen> createState() => _AddServerScreenState();
}

class _AddServerScreenState extends ConsumerState<AddServerScreen> {
  final _name = TextEditingController();
  final _description = TextEditingController();

  ServerValues get _values =>
      (name: _name.text.trim(), description: _description.text.trim());

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final notifier = ref.read(addServerProvider.notifier);
    final created = await showFormResult(context, notifier.submit(_values));
    // Takes the place of this screen: going back must not create a second server.
    if (created && mounted) {
      leaveFor(context, AppRoutes.pairServer(notifier.serverId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final form = ref.watch(addServerProvider);
    return AppPage(
      topBar: GlassTopBar.detail(
        title: Strings.titleAddServer,
        onBack: () => goBack(context, fallback: AppRoutes.servers),
      ),
      builder: (context, padding) => AppPageColumns(
        padding: padding,
        leading: [
          ServerFormFields(
            form: form,
            name: _name,
            description: _description,
            onChanged: (field) =>
                ref.read(addServerProvider.notifier).change(_values, field),
            onSubmitted: _submit,
          ),
          SubmitButton(
            label: Strings.continueAction,
            busy: form.busy,
            wait: form.wait,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}
