import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/notification_providers.dart';
import '../../providers/server_providers.dart';
import '../../services/api_exception.dart';
import '../../widgets/widgets.dart';
import '../labels.dart';
import 'time_dialog.dart';

/// The sheet "Bildirim tercihleri" of screen 17: the general preference, or the own one
/// of a server.
Future<void> showPreferencesSheet(
  BuildContext context,
  WidgetRef ref,
  NotificationPreferences saved,
) async {
  final draft = _PreferenceDraft(
    saved,
    ref.read(preferencesProvider.notifier).lastQuietHours,
  );
  await showGlassSheet<void>(
    context,
    title: Strings.notificationPreferences,
    hasUnsavedChanges: () => draft.isChanged,
    content: (_) => _PreferenceForm(draft: draft),
    actions: (sheet) => [
      Consumer(
        builder: (_, ref, _) {
          final form = ref.watch(savePreferenceProvider);
          return SubmitButton(
            label: Strings.save,
            busy: form.busy,
            wait: form.wait,
            onPressed: () => _save(context, sheet, ref, draft),
          );
        },
      ),
    ],
  );
}

Future<void> _save(
  BuildContext page,
  BuildContext sheet,
  WidgetRef ref,
  _PreferenceDraft draft,
) async {
  // Deleting what is not there would be an error.
  if (!draft.isChanged) return Navigator.of(sheet).pop();
  final container = ProviderScope.containerOf(page, listen: false);
  void reload() => container
    ..invalidate(preferencesProvider)
    ..invalidate(serversProvider);
  try {
    final form = ref.read(savePreferenceProvider.notifier);
    if (!await form.submit(draft.values)) {
      if (sheet.mounted) showFirstError(sheet);
      return;
    }
    if (sheet.mounted) {
      Navigator.of(sheet).pop();
    } else {
      // Closed in the meantime: the screen was not told.
      reload();
    }
    if (page.mounted) showGlassSnackbar(page, Strings.preferencesSaved);
  } on ApiException catch (error) {
    // The server is gone. The sheet would cover the message.
    if (sheet.mounted) Navigator.of(sheet).pop();
    if (page.mounted) showChangeError(page, error, reload: reload);
  }
}

typedef _Scope = ({String id, String name});

/// The values of the open sheet.
class _PreferenceDraft extends ChangeNotifier {
  _PreferenceDraft(this._saved, this._quietHours) {
    show(null);
  }

  final NotificationPreferences _saved;

  /// What the quiet hours are when they are switched on.
  QuietHours _quietHours;

  _Scope? _server;
  late bool _isOwn;
  late NotificationPreference _preference;
  bool _changed = false;

  /// `null` for the general preference.
  _Scope? get server => _server;

  /// Whether the server has a preference of its own.
  bool get isOwn => _isOwn;
  NotificationPreference get preference => _preference;

  bool get isChanged => _changed;

  PreferenceValues get values =>
      (server: _server, preference: _isOwn ? _preference : null);

  /// Servers that have a preference of their own.
  List<_Scope> get savedServers => [
    for (final server in _saved.servers)
      (id: server.serverId, name: server.serverName),
  ];

  void show(_Scope? server) {
    final own = _saved.servers
        .where((it) => it.serverId == server?.id)
        .firstOrNull;
    _server = server;
    _isOwn = server == null || own != null;
    // A new one starts as a copy, also of the time zone.
    _preference = own?.preference ?? _saved.general;
    _quietHours = _preference.quietHours ?? _quietHours;
    _changed = false;
    notifyListeners();
  }

  void setOwn(bool isOwn) {
    _isOwn = isOwn;
    // Off as before is no change.
    _changed =
        isOwn || _saved.servers.any((server) => server.serverId == _server?.id);
    notifyListeners();
  }

  void change(NotificationPreference preference) {
    _preference = preference;
    _quietHours = preference.quietHours ?? _quietHours;
    _changed = true;
    notifyListeners();
  }

  void switchQuietHours(bool on) => change(
    on
        ? _preference.withQuietHours(_quietHours.start, _quietHours.end)
        : _preference.withQuietHours(null, null),
  );
}

class _PreferenceForm extends ConsumerWidget {
  const _PreferenceForm({required this.draft});

  final _PreferenceDraft draft;

  Future<void> _show(BuildContext context, WidgetRef ref, _Scope? scope) async {
    if (scope?.id == draft.server?.id) return;
    if (draft.isChanged) {
      final discard = await showGlassDialog(
        context,
        title: Strings.discardTitle,
        confirmLabel: Strings.delete,
      );
      if (!discard || !context.mounted) return;
    }
    draft.show(scope);
    _changed(ref);
  }

  /// Checks the values again and takes back what the backend said about the old ones.
  void _changed(WidgetRef ref) {
    ref.read(savePreferenceProvider.notifier)
      ..change(draft.values, PreferenceFields.form)
      ..change(draft.values, PreferenceFields.quietStart);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final form = ref.watch(savePreferenceProvider);
    final servers = ref.watch(
      serversProvider(allServers).select((servers) => servers.value),
    );
    return ListenableBuilder(
      listenable: draft,
      builder: (context, _) {
        final scopes = [
          null,
          if (servers == null)
            ...draft.savedServers
          else
            for (final server in servers) (id: server.id, name: server.name),
        ];
        void change(NotificationPreference preference) {
          draft.change(preference);
          _changed(ref);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.s16,
          children: [
            if (scopes.length > 1)
              Semantics(
                container: true,
                explicitChildNodes: true,
                label: Strings.preferenceScope,
                child: FilterChipWrap(
                  children: [
                    for (final scope in scopes)
                      AppFilterChip(
                        label: scope?.name ?? Strings.preferenceGeneral,
                        selected: scope?.id == draft.server?.id,
                        onTap: form.busy
                            ? null
                            : () => _show(context, ref, scope),
                      ),
                  ],
                ),
              ),
            if (draft.server != null)
              ListGroup.onSheet(
                children: [
                  ToggleRow(
                    label: Strings.serverPreference,
                    value: draft.isOwn,
                    onChanged: form.busy
                        ? null
                        : (isOwn) {
                            draft.setOwn(isOwn);
                            _changed(ref);
                          },
                  ),
                ],
              ),
            if (draft.isOwn)
              ..._fields(
                context,
                draft.preference,
                form.busy ? null : change,
                form.busy
                    ? null
                    : (on) {
                        draft.switchQuietHours(on);
                        _changed(ref);
                      },
              ),
            if (form.errors.values.firstOrNull case final error?)
              FieldError(error),
          ],
        );
      },
    );
  }

  /// The callbacks are `null` while the form is locked.
  List<Widget> _fields(
    BuildContext context,
    NotificationPreference preference,
    ValueChanged<NotificationPreference>? onChanged,
    ValueChanged<bool>? onQuietHours,
  ) {
    Widget toggle(
      String label,
      bool value,
      NotificationPreference Function(bool on) change,
    ) => ToggleRow(
      label: label,
      value: value,
      onChanged: onChanged == null ? null : (on) => onChanged(change(on)),
    );

    Widget time(
      String label,
      String value,
      NotificationPreference Function(String time) change,
    ) => SettingRow(
      icon: AppIcons.clock,
      label: label,
      value: value,
      onTap: onChanged == null
          ? null
          : () async {
              final time = await showTimeDialog(
                context,
                title: label,
                time: value,
              );
              if (time != null && context.mounted) onChanged(change(time));
            },
    );

    return [
      ListGroup.onSheet(
        children: [
          toggle(
            Strings.pushAlerts,
            preference.pushEnabled,
            preference.withPush,
          ),
        ],
      ),
      const SectionHeader(Strings.alertKinds),
      ListGroup.onSheet(
        children: [
          for (final kind in alertKinds)
            toggle(
              alertKindLabel(kind),
              preference.includes(kind),
              (on) => preference.withKind(kind, enabled: on),
            ),
        ],
      ),
      ListGroup.onSheet(
        children: [
          ToggleRow(
            label: Strings.quietHours,
            value: preference.quietHours != null,
            onChanged: onQuietHours,
          ),
          if (preference.quietHours case (:final start, :final end)) ...[
            time(
              Strings.quietStart,
              start,
              (time) => preference.withQuietHours(time, end),
            ),
            time(
              Strings.quietEnd,
              end,
              (time) => preference.withQuietHours(start, time),
            ),
          ],
        ],
      ),
      const PageNote(Strings.quietHoursNote),
    ];
  }
}
