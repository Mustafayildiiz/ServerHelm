import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/member_providers.dart';
import '../../widgets/widgets.dart';
import '../labels.dart';
import 'service_scope_sheet.dart';

/// 13. What a member may do: a preset, and every permission on its own. Everything is
/// saved at once.
class MemberPermissionsScreen extends ConsumerStatefulWidget {
  const MemberPermissionsScreen({
    super.key,
    required this.serverId,
    required this.userId,
  });

  final String serverId;
  final String userId;

  @override
  ConsumerState<MemberPermissionsScreen> createState() =>
      _MemberPermissionsScreenState();
}

class _MemberPermissionsScreenState
    extends ConsumerState<MemberPermissionsScreen> {
  final _guard = GlobalKey<LeaveGuardState>();

  MemberKey get _key => (serverId: widget.serverId, userId: widget.userId);

  void _reload() => ref.invalidate(memberPermissionsProvider(_key));

  void _goBack() =>
      goBack(context, fallback: AppRoutes.members(widget.serverId));

  Future<void> _save() async {
    final edited = ref.read(editedPermissionsProvider(_key));
    if (edited == null) return;
    final saved = await showChangeResult(
      context,
      ref.read(savePermissionsProvider(_key).notifier).submit(edited),
      reload: _reload,
    );
    if (saved && mounted) {
      showGlassSnackbar(context, Strings.permissionsSaved);
    }
  }

  Future<void> _remove(Member member) async {
    final confirmed = await showGlassDialog(
      context,
      title: Strings.removeMemberTitle(member.displayName),
      message: Strings.removeMemberText,
      confirmLabel: Strings.remove,
    );
    if (!confirmed || !mounted) return;
    final removed = await showChangeResult(
      context,
      ref
          .read(removeMemberProvider(widget.serverId).notifier)
          .submit(member.userId),
      reload: _reload,
    );
    if (!removed || !mounted) return;
    showGlassSnackbar(context, Strings.memberRemoved);
    _goBack();
  }

  @override
  Widget build(BuildContext context) => Consumer(
    // Not built again for every change of a permission, but for their number.
    builder: (context, ref, _) {
      final (:changes, :name) = ref.watch(
        editedPermissionsProvider(_key).select(
          (edited) => (
            changes: edited?.changes ?? 0,
            name: edited?.stored.member.displayName ?? '',
          ),
        ),
      );
      final form = ref.watch(savePermissionsProvider(_key));
      return LeaveGuard(
        key: _guard,
        hasChanges: changes > 0,
        message: Strings.leaveText(firstNameOf(name), changes),
        onLeave: _goBack,
        child: AppPage(
          topBar: GlassTopBar.detail(
            title: Strings.titleMemberPermissions,
            onBack: () => _guard.currentState!.leave(),
          ),
          showsTabBar: false,
          tool: HeaderButton(
            label: Strings.save,
            busy: form.busy,
            wait: form.wait,
            onPressed: changes > 0 ? _save : null,
          ),
          showsSaveBar: changes > 0,
          saveBar: SaveBar(
            changes: changes,
            busy: form.busy,
            wait: form.wait,
            onDiscard: ref.read(permissionDraftProvider(_key).notifier).clear,
            onSave: _save,
          ),
          builder: (context, padding) => AutoRefresh(
            edgeOffset: padding.top,
            onRefresh: () =>
                ref.refresh(memberPermissionsProvider(_key).future),
            child: Consumer(
              builder: (_, ref, _) => DataView(
                value: ref.watch(memberPermissionsProvider(_key)),
                errorTitle: Strings.permissionsFailed,
                onRetry: _reload,
                frame: (state) =>
                    AppPageColumns(padding: padding, leading: [state]),
                builder: (_, _) => _Permissions(
                  padding: padding,
                  memberKey: _key,
                  onRemove: _remove,
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _Permissions extends ConsumerWidget {
  const _Permissions({
    required this.padding,
    required this.memberKey,
    required this.onRemove,
  });

  final EdgeInsets padding;
  final MemberKey memberKey;
  final ValueChanged<Member> onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final edited = ref.watch(editedPermissionsProvider(memberKey));
    if (edited == null) return const SizedBox.shrink();
    final member = edited.stored.member;
    final removing = ref.watch(
      removeMemberProvider(memberKey.serverId).select((form) => form.busy),
    );
    final saving = ref.watch(
      savePermissionsProvider(memberKey).select((form) => form.busy),
    );
    final draft = ref.read(permissionDraftProvider(memberKey).notifier);
    final enabled = member.canEdit && !saving && !removing;

    Widget toggle(Capability permission, String label, String description) {
      // Who may not change the member at all sees the switches, but cannot move them.
      if (member.canEdit && edited.most(permission).isOff) {
        return ToggleRow.locked(
          label: label,
          description: permission == Capability.memberManage
              ? Strings.onlyOwnerGives
              : Strings.notYours,
        );
      }
      return ToggleRow(
        label: label,
        description: description,
        value: edited.grant(permission).isAll,
        onChanged: enabled
            ? (value) => draft.set(
                value
                    ? PermissionGrant.all(permission.code)
                    : PermissionGrant.none(permission.code),
              )
            : null,
      );
    }

    return AppPageColumns(
      padding: padding,
      leading: [
        _MemberHeader(member),
        ..._preset(context, edited, draft, enabled: enabled),
        const SectionHeader(Strings.titleServices),
        ListGroup(
          children: [
            for (final (permission, label) in const [
              (Capability.serviceStart, Strings.actionStart),
              (Capability.serviceStop, Strings.actionStop),
              (Capability.serviceRestart, Strings.actionRestart),
              (Capability.logsRead, Strings.readLogs),
            ])
              if (member.canEdit && edited.most(permission).isOff)
                SettingRow(
                  label: label,
                  value: Strings.notYours,
                  isLocked: true,
                )
              else
                SettingRow(
                  label: label,
                  value: _scopeText(edited.grant(permission)),
                  onTap: enabled
                      ? () => showServiceScopeSheet(
                          context,
                          memberKey: memberKey,
                          permission: permission,
                          title: label,
                        )
                      : null,
                ),
          ],
        ),
      ],
      trailing: [
        const SectionHeader(Strings.alerts),
        ListGroup(
          children: [
            toggle(
              Capability.alertAck,
              Strings.acknowledgeAlerts,
              Strings.acknowledgeAlertsText,
            ),
            toggle(
              Capability.alertManage,
              Strings.manageRules,
              Strings.manageRulesText,
            ),
          ],
        ),
        const SectionHeader(Strings.records),
        ListGroup(
          children: [
            toggle(
              Capability.commandHistory,
              Strings.allCommands,
              Strings.allCommandsText,
            ),
            toggle(
              Capability.reportView,
              Strings.titleReports,
              Strings.reportsText,
            ),
            toggle(Capability.auditRead, Strings.titleAudit, Strings.auditText),
          ],
        ),
        const SectionHeader(Strings.titleMembers),
        ListGroup(
          children: [
            toggle(
              Capability.memberManage,
              Strings.manageMembers,
              Strings.manageMembersText,
            ),
            if (edited.stored.terminal case final terminal?)
              _terminal(context, edited, terminal, draft, enabled: enabled),
          ],
        ),
        const PageNote(Strings.permissionsNote),
        AppButton.quietDanger(
          label: Strings.removeMember,
          onPressed: enabled ? () => onRemove(member) : null,
        ),
      ],
    );
  }

  Widget _terminal(
    BuildContext context,
    EditedPermissions edited,
    TerminalGrant terminal,
    PermissionDraft draft, {
    required bool enabled,
  }) {
    final member = edited.stored.member;
    if (member.canEdit && !terminal.canChange) {
      return const ToggleRow.locked(
        label: Strings.titleTerminal,
        description: Strings.onlyOwnerGives,
      );
    }
    final isPossible = edited.grant(Capability.memberManage).isAll;
    Future<void> change(bool value) async {
      if (value &&
          !await showGlassDialog(
            context,
            title: Strings.giveTerminalTitle(firstNameOf(member.displayName)),
            message: Strings.giveTerminalText,
            confirmLabel: Strings.giveTerminal,
          )) {
        return;
      }
      if (!context.mounted) return;
      draft.setTerminal(allowed: value);
    }

    return Opacity(
      opacity: isPossible ? 1 : 0.5,
      child: ToggleRow(
        label: Strings.titleTerminal,
        description: Strings.terminalPermissionText,
        value: edited.terminal,
        onChanged: enabled && isPossible ? change : null,
      ),
    );
  }

  static String _scopeText(PermissionGrant grant) => grant.isAll
      ? Strings.scopeAll
      : grant.isOff
      ? Strings.scopeNone
      : Strings.serviceCount(grant.serviceIds.length);

  List<Widget> _preset(
    BuildContext context,
    EditedPermissions edited,
    PermissionDraft draft, {
    required bool enabled,
  }) {
    final presets = edited.stored.presets;
    final preset = edited.preset;
    void choose(PermissionPreset preset) =>
        draft.choose(preset, edited.grants.map((grant) => grant.code));

    return [
      if (!AppPage.hasHeaderRow(context)) const SectionHeader(Strings.preset),
      Segment<Role>(
        options: {
          for (final preset in presets) preset.role: roleLabel(preset.role),
        },
        selected: edited.role,
        disabled: {
          for (final preset in presets)
            if (!preset.assignable) preset.role,
        },
        onChanged: enabled
            ? (role) =>
                  choose(presets.firstWhere((preset) => preset.role == role))
            : null,
      ),
      // As high with the button as without it. Otherwise a switch further down would
      // move away below the finger that has just changed it.
      ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: double.infinity,
          minHeight: AppSizes.touch,
        ),
        // With a large font the button goes below the text.
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          runAlignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.s12,
          children: [
            PageNote(
              edited.isCustomized
                  ? Strings.customizedPreset(roleLabel(edited.role))
                  : presetDescription(edited.role) ?? '',
            ),
            if (preset != null &&
                preset.assignable &&
                edited.isCustomized &&
                edited.stored.member.canEdit)
              AppActionChip(
                icon: AppIcons.clock,
                label: Strings.backToPreset,
                onTap: enabled ? () => choose(preset) : null,
              ),
          ],
        ),
      ),
      if (edited.stored.member.canEdit &&
          presets.any(
            (preset) => preset.role == Role.admin && !preset.assignable,
          ))
        const PageNote(Strings.adminPresetNote),
    ];
  }
}

class _MemberHeader extends StatelessWidget {
  const _MemberHeader(this.member);

  final Member member;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Row(
      spacing: AppSpacing.s12,
      children: [
        LeadingCircle.avatar(member.displayName),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(member.displayName, style: AppText.bodyStrong),
              MemberDetail(member.email),
            ],
          ),
        ),
      ],
    ),
  );
}
