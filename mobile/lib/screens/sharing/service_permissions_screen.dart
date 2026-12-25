import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/form_notifier.dart';
import '../../providers/member_providers.dart';
import '../../widgets/widgets.dart';
import 'sharing_parts.dart';

/// 13. What an operator may do with each service. Everything is saved at once.
class ServicePermissionsScreen extends ConsumerStatefulWidget {
  const ServicePermissionsScreen({
    super.key,
    required this.serverId,
    required this.userId,
  });

  final String serverId;
  final String userId;

  @override
  ConsumerState<ServicePermissionsScreen> createState() =>
      _ServicePermissionsScreenState();
}

class _ServicePermissionsScreenState
    extends ConsumerState<ServicePermissionsScreen> {
  final _guard = GlobalKey<LeaveGuardState>();

  MemberKey get _key => (serverId: widget.serverId, userId: widget.userId);

  void _reload() => ref
    ..invalidate(membersProvider(widget.serverId))
    ..invalidate(servicePermissionsProvider(_key));

  Future<void> _refresh() => Future.wait([
    ref.refresh(membersProvider(widget.serverId).future),
    ref.refresh(servicePermissionsProvider(_key).future),
  ]);

  Future<void> _save() async {
    final saved = await showChangeResult(
      context,
      ref
          .read(savePermissionsProvider(_key).notifier)
          .submit(ref.read(editedPermissionsProvider(_key)).permissions),
      reload: _reload,
    );
    if (saved && mounted) {
      showGlassSnackbar(context, Strings.permissionsSaved);
    }
  }

  /// "Kaydet", in the header row or above the menu.
  Widget _saveButton(
    Widget Function(FormStatus form, VoidCallback? onPressed) builder,
  ) => Consumer(
    builder: (_, ref, _) {
      final hasChanges = ref.watch(
        editedPermissionsProvider(_key).select((edited) => edited.hasChanges),
      );
      return builder(
        ref.watch(savePermissionsProvider(_key)),
        hasChanges ? _save : null,
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final page = permissionPageProvider(_key);
    return Consumer(
      builder: (_, ref, child) => LeaveGuard(
        key: _guard,
        hasChanges: ref.watch(
          editedPermissionsProvider(_key).select((edited) => edited.hasChanges),
        ),
        onLeave: () =>
            goBack(context, fallback: AppRoutes.members(widget.serverId)),
        child: child!,
      ),
      child: AppPage(
        topBar: GlassTopBar.detail(
          title: Strings.titleServicePermissions,
          onBack: () => _guard.currentState!.leave(),
        ),
        tool: _saveButton(
          (form, onPressed) => HeaderButton(
            label: Strings.save,
            busy: form.busy,
            wait: form.wait,
            onPressed: onPressed,
          ),
        ),
        footer: _saveButton(
          (form, onPressed) => SubmitButton(
            label: Strings.save,
            busy: form.busy,
            wait: form.wait,
            oneLine: true,
            onPressed: onPressed,
          ),
        ),
        builder: (context, padding) => AutoRefresh(
          edgeOffset: padding.top,
          onRefresh: _refresh,
          child: Consumer(
            builder: (_, ref, _) => DataView(
              value: ref.watch(page),
              errorTitle: Strings.permissionsFailed,
              onRetry: _reload,
              frame: (state) =>
                  AppPageColumns(padding: padding, leading: [state]),
              builder: (context, data) => AppPageList(
                padding: padding,
                header: [
                  ..._header(context, data.member),
                  if (data.permissions.isEmpty)
                    const FeedbackState.empty(
                      icon: AppIcons.hardDrives,
                      title: Strings.noServices,
                      message: Strings.noPermissionsText,
                    ),
                ],
                itemCount: data.permissions.length,
                itemBuilder: (_, index) => _ServiceSection(
                  key: ValueKey(data.permissions[index].serviceId),
                  memberKey: _key,
                  serviceId: data.permissions[index].serviceId,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _header(BuildContext context, Member member) {
    final row = ListGroup(children: [MemberTile(member: member)]);
    const note = SharingNote(Strings.permissionsNote);
    if (!AppPage.hasHeaderRow(context)) return [row, note];
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.s16,
        children: [
          Expanded(child: row),
          const Expanded(child: note),
        ],
      ),
    ];
  }
}

/// The switches of one service.
class _ServiceSection extends ConsumerWidget {
  const _ServiceSection({
    super.key,
    required this.memberKey,
    required this.serviceId,
  });

  final MemberKey memberKey;
  final String serviceId;

  static const _labels = {
    ServiceRight.start: Strings.actionStart,
    ServiceRight.stop: Strings.actionStop,
    ServiceRight.restart: Strings.actionRestart,
    ServiceRight.logs: Strings.rightLogs,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shown = ref.watch(
      editedPermissionsProvider(memberKey).select(
        (edited) => switch (edited[serviceId]) {
          final permission? => (
            name: permission.serviceName,
            // As bits, so that equal ones are equal.
            rights: [
              for (final right in ServiceRight.values)
                if (permission.has(right)) 1 << right.index,
            ].fold(0, (all, bit) => all | bit),
            isEditable: edited.isEditable,
          ),
          null => null,
        },
      ),
    );
    if (shown == null) return const SizedBox.shrink();
    final locked =
        !shown.isEditable ||
        ref.watch(
          savePermissionsProvider(memberKey).select((form) => form.busy),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppPage.hasHeaderRow(context) ? AppSpacing.s12 : AppSpacing.s16,
      children: [
        SectionHeader(shown.name),
        ListGroup(
          children: [
            for (final MapEntry(key: right, value: label) in _labels.entries)
              () {
                final allowed = shown.rights & 1 << right.index != 0;
                return PermissionRow(
                  label: label,
                  stateText: allowed ? Strings.allowed : Strings.notAllowed,
                  value: allowed,
                  onChanged: locked
                      ? null
                      : (value) => ref
                            .read(permissionDraftProvider(memberKey).notifier)
                            .set(serviceId, right, value),
                );
              }(),
          ],
        ),
      ],
    );
  }
}
