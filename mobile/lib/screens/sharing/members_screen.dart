import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../models/models.dart';
import '../../providers/app_providers.dart';
import '../../providers/member_providers.dart';
import '../../widgets/widgets.dart';
import '../labels.dart';

/// 12. The members of a server. A tap opens what a member may do.
class MembersScreen extends ConsumerWidget {
  const MembersScreen({super.key, required this.serverId});

  final String serverId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = membersProvider(serverId);
    void invite() => context.push(AppRoutes.createInvite(serverId));

    return AppPage(
      topBar: GlassTopBar.detail(
        title: Strings.titleMembers,
        onBack: () => goBack(context, fallback: AppRoutes.server(serverId)),
      ),
      tool: Consumer(
        builder: (_, ref, _) => HeaderButton(
          label: Strings.inviteMember,
          onPressed: ref.watch(provider.select(DataView.shows)) ? invite : null,
        ),
      ),
      builder: (context, padding) => AutoRefresh(
        edgeOffset: padding.top,
        onRefresh: () => ref.refresh(provider.future),
        child: Consumer(
          builder: (context, ref, _) {
            final userId = ref.watch(
              currentUserProvider.select((user) => user?.id),
            );
            return DataView(
              value: ref.watch(provider),
              errorTitle: Strings.membersFailed,
              onRetry: () => ref.invalidate(provider),
              frame: (state) =>
                  AppPageColumns(padding: padding, leading: [state]),
              builder: (context, members) => AppPageColumns(
                padding: padding,
                leading: [
                  ListGroup(
                    children: [
                      for (final member in members)
                        _MemberTile(
                          key: ValueKey(member.userId),
                          member: member,
                          isSelf: member.userId == userId,
                          onTap: () => _open(
                            context,
                            member,
                            isSelf: member.userId == userId,
                          ),
                        ),
                    ],
                  ),
                  if (!AppPage.hasHeaderRow(context)) ...[
                    AppButton(label: Strings.inviteMember, onPressed: invite),
                    const PageNote(Strings.membersNote),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  void _open(BuildContext context, Member member, {required bool isSelf}) {
    if (member.canEdit) {
      context.push(AppRoutes.memberPermissions(serverId, member.userId));
      return;
    }
    showGlassSnackbar(
      context,
      isSelf
          ? Strings.notYourself
          : member.role == Role.owner
          ? Strings.notTheOwner
          : Strings.notThisMember,
      kind: SnackbarKind.info,
    );
  }
}

/// `Row/Member` of [member], built again only when it changes.
class _MemberTile extends StatelessWidget {
  const _MemberTile({
    super.key,
    required this.member,
    required this.isSelf,
    required this.onTap,
  });

  final Member member;
  final bool isSelf;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Keep(
    value: (
      name: member.displayName,
      role: member.role,
      customized: member.customized,
      canEdit: member.canEdit,
      isSelf: isSelf,
    ),
    builder: (_, value) => MemberRow(
      name: value.name,
      detail: memberSummary(value.role, customized: value.customized),
      role: roleLabel(value.role),
      isOwner: value.role == Role.owner,
      isSelf: value.isSelf,
      opens: value.canEdit,
      onTap: onTap,
    ),
  );
}
