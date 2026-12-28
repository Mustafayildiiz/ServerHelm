import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/member_providers.dart';
import '../../widgets/widgets.dart';

/// First word of a name, for a question about the person.
String firstNameOf(String name) => name.trim().split(RegExp(r'\s+')).first;

/// Asks for which services the member has a [permission]. A choice goes to the page at
/// once; only "Kaydet" there sends it.
Future<void> showServiceScopeSheet(
  BuildContext context, {
  required MemberKey memberKey,
  required Capability permission,
  required String title,
}) => showGlassSheet<void>(
  context,
  title: title,
  content: (_) => _ServiceScope(memberKey: memberKey, permission: permission),
  actions: (context) => [
    AppButton(
      label: Strings.done,
      onPressed: () => Navigator.of(context).pop(),
    ),
  ],
);

class _ServiceScope extends ConsumerStatefulWidget {
  const _ServiceScope({required this.memberKey, required this.permission});

  final MemberKey memberKey;
  final Capability permission;

  @override
  ConsumerState<_ServiceScope> createState() => _ServiceScopeState();
}

class _ServiceScopeState extends ConsumerState<_ServiceScope> {
  String get _code => widget.permission.code;

  /// Not taken from the permission: "Seçtiklerim" without a service is the same as
  /// "Kapalı" there.
  late GrantScope _scope;

  /// Kept while another scope is chosen.
  late Set<String> _chosen;

  @override
  void initState() {
    super.initState();
    final grant = ref
        .read(editedPermissionsProvider(widget.memberKey))
        ?.grant(widget.permission);
    _scope = grant?.scope ?? GrantScope.none;
    _chosen = grant?.serviceIds ?? const {};
  }

  void _change(GrantScope scope, Set<String> chosen) {
    setState(() {
      _scope = scope;
      _chosen = chosen;
    });
    ref.read(permissionDraftProvider(widget.memberKey).notifier).set(
      switch (scope) {
        GrantScope.all => PermissionGrant.all(_code),
        GrantScope.services => PermissionGrant.services(_code, chosen),
        _ => PermissionGrant.none(_code),
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final edited = ref.watch(editedPermissionsProvider(widget.memberKey));
    if (edited == null) return const SizedBox.shrink();
    final most = edited.most(widget.permission);
    final name = firstNameOf(edited.stored.member.displayName);
    final services = edited.stored.services;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.s16,
      children: [
        PageNote(switch (widget.permission) {
          Capability.serviceStart => Strings.mayStart(name),
          Capability.serviceStop => Strings.mayStop(name),
          Capability.serviceRestart => Strings.mayRestart(name),
          _ => Strings.mayReadLogs(name),
        }),
        Segment<GrantScope>(
          options: const {
            GrantScope.none: Strings.scopeNone,
            GrantScope.services: Strings.scopeSome,
            GrantScope.all: Strings.scopeAll,
          },
          selected: _scope,
          disabled: {if (!most.isAll) GrantScope.all},
          onChanged: (scope) => _change(scope, _chosen),
        ),
        if (!most.isAll) const PageNote(Strings.scopeAllLocked),
        if (_scope == GrantScope.all) const PageNote(Strings.scopeAllNote),
        if (_scope == GrantScope.services)
          if (services.isEmpty)
            const FeedbackState.empty(
              icon: AppIcons.hardDrives,
              title: Strings.noServices,
              message: Strings.noServicesToChoose,
            )
          else
            ListGroup.onSheet(
              children: [
                for (final service in services)
                  if (most.allows(service.id))
                    ToggleRow(
                      label: service.name,
                      value: _chosen.contains(service.id),
                      onChanged: (value) => _change(GrantScope.services, {
                        for (final id in _chosen)
                          if (id != service.id) id,
                        if (value) service.id,
                      }),
                    )
                  else
                    ToggleRow.locked(
                      label: service.name,
                      description: Strings.notYours,
                    ),
              ],
            ),
      ],
    );
  }
}
