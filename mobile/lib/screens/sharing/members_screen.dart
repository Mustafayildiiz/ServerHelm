import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/member_providers.dart';
import '../../providers/server_providers.dart';
import '../../widgets/widgets.dart';
import '../labels.dart';
import 'sharing_parts.dart';

/// 12. The members of a server and what the user may change about them.
class MembersScreen extends ConsumerWidget {
  const MembersScreen({super.key, required this.serverId});

  final String serverId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = memberPageProvider(serverId);
    // Alive as long as the screen: a request may run while the member is not shown.
    ref.listen(memberChangeProvider(serverId), (_, _) {});
    void reload() {
      ref
        ..invalidate(serverProvider(serverId))
        ..invalidate(membersProvider(serverId));
    }

    void invite() => context.push(AppRoutes.createInvite(serverId));

    return AppPage(
      topBar: GlassTopBar.detail(
        title: Strings.titleMembers,
        onBack: () => goBack(context, fallback: AppRoutes.server(serverId)),
      ),
      tool: Consumer(
        builder: (_, ref, _) => HeaderButton(
          label: Strings.inviteMember,
          onPressed: ref.watch(page.select(DataView.shows)) ? invite : null,
        ),
      ),
      builder: (context, padding) => AutoRefresh(
        edgeOffset: padding.top,
        onRefresh: () => Future.wait([
          ref.refresh(serverProvider(serverId).future),
          ref.refresh(membersProvider(serverId).future),
        ]),
        child: Consumer(
          builder: (_, ref, _) => DataView(
            value: ref.watch(page),
            errorTitle: Strings.membersFailed,
            onRetry: reload,
            frame: (state) =>
                AppPageColumns(padding: padding, leading: [state]),
            builder: (_, data) => _MemberList(
              padding: padding,
              server: data.server,
              // [page] waits for the server too, but a change shows at once.
              members:
                  ref.watch(membersProvider(serverId)).value ?? data.members,
              onInvite: invite,
              onReload: reload,
            ),
          ),
        ),
      ),
    );
  }
}

/// The list, and the section of the member that was tapped.
class _MemberList extends ConsumerStatefulWidget {
  const _MemberList({
    required this.padding,
    required this.server,
    required this.members,
    required this.onInvite,
    required this.onReload,
  });

  final EdgeInsets padding;
  final Server server;
  final List<Member> members;
  final VoidCallback onInvite;
  final VoidCallback onReload;

  @override
  ConsumerState<_MemberList> createState() => _MemberListState();
}

class _MemberListState extends ConsumerState<_MemberList> {
  final _roles = GlobalKey();
  String? _selectedId;

  /// `null` also when the member has left, or may not be changed any more.
  Member? get _selected => widget.members
      .where((member) => member.userId == _selectedId && member.canEdit)
      .firstOrNull;

  void _select(Member member) {
    setState(() => _selectedId = member.userId);
    // Below a long list the section would open unseen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_roles.currentContext case final section? when mounted) {
        Scrollable.ensureVisible(
          section,
          alignment: 0.5,
          duration: AppMotion.of(context, AppMotion.enterDuration),
          curve: AppMotion.curve,
        );
      }
    });
  }

  Future<bool> _send(Member member, {Role? role}) => showChangeResult(
    context,
    ref.read(memberChangeProvider(widget.server.id).notifier).submit((
      userId: member.userId,
      role: role,
    )),
    reload: widget.onReload,
  );

  Future<void> _changeRole(Member member, Role role) async {
    if (role == member.role) return;
    // What the member loses with the old role (docs/06).
    final loss = switch (member.role) {
      Role.operator => Strings.losesPermissions(member.displayName),
      Role.admin => Strings.losesInvites(member.displayName),
      _ => null,
    };
    if (loss != null) {
      final confirmed = await showGlassDialog(
        context,
        title: Strings.changeRoleTitle,
        message: loss,
        confirmLabel: Strings.change,
        danger: false,
      );
      if (!confirmed || !mounted) return;
    }
    if (await _send(member, role: role) && mounted) {
      showGlassSnackbar(context, Strings.roleUpdated);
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
    if (await _send(member) && mounted) {
      showGlassSnackbar(context, Strings.memberRemoved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final landscape = AppPage.hasHeaderRow(context);
    final selected = _selected;
    return AppPageColumns(
      padding: widget.padding,
      leading: [
        ListGroup(
          children: [
            for (final member in widget.members)
              MemberTile(
                key: ValueKey(member.userId),
                member: member,
                isSelected: member.userId == selected?.userId,
                onTap: member.canEdit ? () => _select(member) : null,
              ),
          ],
        ),
        if (!landscape)
          AppButton(label: Strings.inviteMember, onPressed: widget.onInvite),
      ],
      trailing: [
        if (selected != null)
          ..._section(selected)
        else if (landscape)
          // Keeps the list in its column.
          const SizedBox.shrink(),
      ],
    );
  }

  List<Widget> _section(Member member) {
    final busy = ref.watch(
      memberChangeProvider(widget.server.id).select((form) => form.busy),
    );
    return [
      SectionHeader(Strings.selectedMember(member.displayName)),
      FilterChipWrap(
        key: _roles,
        children: [
          for (final role in widget.server.assignableRoles)
            AppFilterChip(
              label: roleLabel(role),
              selected: role == member.role,
              onTap: busy ? null : () => _changeRole(member, role),
            ),
        ],
      ),
      // Only operators have service permissions (docs/06).
      if (member.role == Role.operator)
        ListGroup(
          children: [
            SettingRow(
              icon: AppIcons.key,
              label: Strings.editPermissions,
              value: Strings.permittedServices(member.permittedServiceCount),
              onTap: () => context.push(
                AppRoutes.servicePermissions(widget.server.id, member.userId),
              ),
            ),
          ],
        ),
      AppButton.quietDanger(
        label: Strings.removeMember,
        onPressed: busy ? null : () => _remove(member),
      ),
    ];
  }
}
