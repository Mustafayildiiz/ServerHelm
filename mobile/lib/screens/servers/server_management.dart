import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/strings.dart';
import '../../models/models.dart';
import '../../providers/form_notifier.dart';
import '../../providers/server_providers.dart';
import '../../services/api_exception.dart';
import '../../widgets/widgets.dart';
import 'server_fields.dart';

/// Entries of the "more" menu of screen 6.
enum ServerTask { edit, revoke, delete }

/// Everything that `server.manage` allows, for the screens with a server card (3, 4 and
/// 6): the sheet "Sunucuyu düzenle" and the two confirmations. They open over the
/// screen, with the values that are already on it.
mixin ServerManagement<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  // Of the sheet and the dialog. They live here because those still show them while
  // they close.
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _typedName = TextEditingController();
  final _nameMatches = ValueNotifier(false);

  ServerValues get _values =>
      (name: _name.text.trim(), description: _description.text.trim());

  /// The server is gone. The screen stays and loads its list again.
  void onServerDeleted() => _reload(null);

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _typedName.dispose();
    _nameMatches.dispose();
    super.dispose();
  }

  Future<void> manage(ServerTask? task, Server server) async => switch (task) {
    ServerTask.edit => editServer(server),
    ServerTask.revoke => _revoke(server),
    ServerTask.delete => deleteServer(server),
    null => null,
  };

  Future<void> editServer(Server server) async {
    final provider = editServerProvider(server.id);
    _name.text = server.name;
    _description.text = server.description ?? '';
    final before = _values;
    // The dialogs open on the page, after the sheet has closed.
    final next = await showGlassSheet<ServerTask>(
      context,
      title: Strings.editServer,
      hasUnsavedChanges: () => _values != before,
      content: (sheet) => Consumer(
        builder: (_, ref, _) => ServerFormFields(
          form: ref.watch(provider),
          name: _name,
          description: _description,
          onChanged: (field) =>
              ref.read(provider.notifier).change(_values, field),
          onSubmitted: () => _save(sheet, server),
        ),
      ),
      actions: (sheet) => [
        _SheetButton(
          serverId: server.id,
          builder: (form) => SubmitButton(
            label: Strings.save,
            busy: form.busy,
            wait: form.wait,
            onPressed: () => _save(sheet, server),
          ),
        ),
        if (server.agentPaired)
          _SheetButton(
            serverId: server.id,
            builder: (form) => AppButton.secondary(
              label: Strings.revokeAgent,
              onPressed: form.busy
                  ? null
                  : () => Navigator.of(sheet).pop(ServerTask.revoke),
            ),
          ),
        _SheetButton(
          serverId: server.id,
          builder: (form) => AppButton.quietDanger(
            label: Strings.deleteServer,
            onPressed: form.busy
                ? null
                : () => Navigator.of(sheet).pop(ServerTask.delete),
          ),
        ),
      ],
    );
    if (mounted) await manage(next, server);
  }

  Future<void> _save(BuildContext sheet, Server server) async {
    final notifier = ref.read(editServerProvider(server.id).notifier);
    try {
      if (!await notifier.submit(_values)) return;
      if (sheet.mounted) Navigator.of(sheet).pop();
      if (!mounted) return;
      showGlassSnackbar(context, Strings.serverUpdated);
      _reload(server);
    } on ApiException catch (error) {
      // The permission or the server is gone. The sheet would cover the message.
      if (sheet.mounted) Navigator.of(sheet).pop();
      if (mounted) {
        showApiError(context, error, reload: () => _reload(server));
      }
    }
  }

  Future<void> _revoke(Server server) async {
    final confirmed = await showGlassDialog(
      context,
      title: Strings.revokeTitle,
      message: Strings.revokeText,
      confirmLabel: Strings.revoke,
      danger: true,
    );
    if (!confirmed || !mounted) return;
    if (await _send(server, ServerAction.revokeAgent) && mounted) {
      showGlassSnackbar(context, Strings.agentRevoked);
      _reload(server);
    }
  }

  Future<void> deleteServer(Server server) async {
    _typedName.clear();
    _nameMatches.value = false;
    final confirmed = await showGlassDialog(
      context,
      title: Strings.deleteServerTitle(server.name),
      message: Strings.deleteServerText,
      confirmLabel: Strings.delete,
      danger: true,
      confirmEnabled: _nameMatches,
      content: AppTextField(
        label: Strings.serverName,
        controller: _typedName,
        autofocus: true,
        textInputAction: TextInputAction.done,
        // Keyboards like to add a space.
        onChanged: (text) => _nameMatches.value = text.trim() == server.name,
      ),
    );
    if (!confirmed || !mounted) return;
    if (await _send(server, ServerAction.delete) && mounted) {
      showGlassSnackbar(context, Strings.serverDeleted);
      onServerDeleted();
    }
  }

  Future<bool> _send(Server server, ServerAction action) async {
    final provider = serverActionProvider(server.id);
    // Nothing on the screens shows it, but it has to live as long as the request.
    final alive = ref.listenManual(provider, (_, _) {});
    try {
      return await showFormResult(
        context,
        ref.read(provider.notifier).submit(action),
        reload: () => _reload(server),
      );
    } finally {
      alive.close();
    }
  }

  /// Loads the server again wherever it is shown. An error is left to `DataView`.
  void _reload(Server? server) {
    ref.invalidate(serversProvider);
    if (server != null) ref.invalidate(serverProvider(server.id));
  }
}

/// A button of the sheet that follows the state of its form.
class _SheetButton extends ConsumerWidget {
  const _SheetButton({required this.serverId, required this.builder});

  final String serverId;
  final Widget Function(FormStatus form) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      builder(ref.watch(editServerProvider(serverId)));
}
