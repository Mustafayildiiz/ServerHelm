import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/app_providers.dart';
import '../../providers/form_notifier.dart';
import '../../providers/member_providers.dart';
import '../../providers/server_providers.dart';
import '../../widgets/widgets.dart';
import '../labels.dart';
import 'sharing_parts.dart';

/// 14. Creates an invite and lists the ones that can still be used.
///
/// The link and the code are secrets that the backend gives once. They live in this
/// state and are gone with the page.
class CreateInviteScreen extends ConsumerStatefulWidget {
  const CreateInviteScreen({super.key, required this.serverId});

  final String serverId;

  @override
  ConsumerState<CreateInviteScreen> createState() => _CreateInviteScreenState();
}

class _CreateInviteScreenState extends ConsumerState<CreateInviteScreen> {
  static const _days = [1, 7, 30];

  final _uses = TextEditingController(text: '1');
  final _card = GlobalKey();
  Role _role = Role.viewer;
  int _validDays = 7;

  /// The new invite and the validity it was asked for.
  ({CreatedInvite invite, int days})? _created;

  @override
  void dispose() {
    _uses.dispose();
    super.dispose();
  }

  InviteValues get _values => (role: _role, days: _validDays, uses: _uses.text);

  void _reload() => ref
    ..invalidate(serverProvider(widget.serverId))
    ..invalidate(invitesProvider(widget.serverId));

  Future<void> _create() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final form = ref.read(createInviteProvider(widget.serverId).notifier);
    final days = _validDays;
    final created = await showChangeResult(
      context,
      form.submit(_values),
      reload: _reload,
    );
    if (!created || !mounted) return;
    setState(() => _created = (invite: form.takeCreated(), days: days));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_card.currentContext case final card? when mounted) {
        Scrollable.ensureVisible(
          card,
          alignment: 0.5,
          duration: AppMotion.of(context, AppMotion.enterDuration),
          curve: AppMotion.curve,
        );
      }
    });
  }

  Future<void> _revoke(Invite invite) async {
    final confirmed = await showGlassDialog(
      context,
      title: Strings.revokeInviteTitle,
      message: Strings.revokeInviteText,
      confirmLabel: Strings.revoke,
    );
    if (!confirmed || !mounted) return;
    final revoked = await showChangeResult(
      context,
      ref
          .read(revokeInviteProvider(widget.serverId).notifier)
          .submit(invite.id),
      reload: _reload,
    );
    if (!revoked || !mounted) return;
    // Its link does not work any more.
    if (_created?.invite.invite.id == invite.id) {
      setState(() => _created = null);
    }
    showGlassSnackbar(context, Strings.inviteRevoked);
  }

  @override
  Widget build(BuildContext context) {
    final page = invitePageProvider(widget.serverId);
    final formProvider = createInviteProvider(widget.serverId);
    // Alive as long as the screen: a request may run while the list is not shown.
    ref.listen(revokeInviteProvider(widget.serverId), (_, _) {});
    final form = ref.watch(formProvider);
    return AppPage(
      topBar: GlassTopBar.detail(
        title: Strings.titleCreateInvite,
        onBack: () =>
            goBack(context, fallback: AppRoutes.server(widget.serverId)),
      ),
      tool: Consumer(
        builder: (_, ref, _) => HeaderButton(
          label: Strings.createInvite,
          busy: form.busy,
          wait: form.wait,
          onPressed: ref.watch(page.select(DataView.shows)) ? _create : null,
        ),
      ),
      builder: (context, padding) => AutoRefresh(
        edgeOffset: padding.top,
        onRefresh: () => Future.wait([
          ref.refresh(serverProvider(widget.serverId).future),
          ref.refresh(invitesProvider(widget.serverId).future),
        ]),
        child: Consumer(
          builder: (_, ref, _) => DataView(
            value: ref.watch(page),
            errorTitle: Strings.invitesFailed,
            onRetry: _reload,
            frame: (state) =>
                AppPageColumns(padding: padding, leading: [state]),
            builder: (context, data) {
              final choice = _choice(data.server.assignableRoles, form.busy);
              final uses = _usesField(form);
              final card = switch (_created) {
                final created? => _InviteCard(
                  key: _card,
                  serverName: data.server.name,
                  created: created.invite,
                  days: created.days,
                ),
                null => null,
              };
              final invites = [
                if (data.invites.isNotEmpty)
                  _ActiveInvites(
                    serverId: widget.serverId,
                    invites: data.invites,
                    onRevoke: _revoke,
                  ),
              ];
              return AppPage.hasHeaderRow(context)
                  ? AppPageColumns(
                      padding: padding,
                      leading: [...choice, ...invites],
                      trailing: [uses, ?card],
                    )
                  : AppPageColumns(
                      padding: padding,
                      leading: choice,
                      trailing: [
                        uses,
                        SubmitButton(
                          label: Strings.createInvite,
                          busy: form.busy,
                          wait: form.wait,
                          onPressed: _create,
                        ),
                        ?card,
                        ...invites,
                      ],
                    );
            },
          ),
        ),
      ),
    );
  }

  List<Widget> _choice(Set<Role> assignable, bool busy) => [
    const SectionHeader(Strings.role),
    FilterChipWrap(
      children: [
        // The weakest role first, because it is the default.
        for (final role in assignable.toList().reversed)
          AppFilterChip(
            label: roleLabel(role),
            selected: role == _role,
            onTap: busy ? null : () => setState(() => _role = role),
          ),
      ],
    ),
    SharingNote(
      assignable.contains(Role.admin)
          ? Strings.roleNote
          : '${Strings.roleNote} ${Strings.roleNoteAdmin}',
    ),
    const SectionHeader(Strings.validity),
    Segment<int>(
      options: {for (final int days in _days) days: Strings.days(days)},
      selected: _validDays,
      onChanged: busy ? null : (days) => setState(() => _validDays = days),
    ),
  ];

  Widget _usesField(FormStatus form) => AppTextField(
    label: Strings.maxUses,
    controller: _uses,
    enabled: !form.busy,
    error: form.errors[InviteFields.maxUses],
    keyboardType: TextInputType.number,
    textInputAction: TextInputAction.done,
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(2),
    ],
    onChanged: (_) => ref
        .read(createInviteProvider(widget.serverId).notifier)
        .change(_values, InviteFields.maxUses),
    onSubmitted: (_) => _create(),
  );
}

/// The link and the code of a new invite, shown once.
class _InviteCard extends ConsumerStatefulWidget {
  const _InviteCard({
    super.key,
    required this.serverName,
    required this.created,
    required this.days,
  });

  final String serverName;
  final CreatedInvite created;
  final int days;

  @override
  ConsumerState<_InviteCard> createState() => _InviteCardState();
}

class _InviteCardState extends ConsumerState<_InviteCard> {
  bool _copied = false;

  @override
  void didUpdateWidget(_InviteCard old) {
    super.didUpdateWidget(old);
    if (old.created != widget.created) _copied = false;
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.created.url));
    if (mounted) setState(() => _copied = true);
  }

  Future<void> _share() async {
    final CreatedInvite(:url, :code) = widget.created;
    final opened = await ref
        .read(shareSheetProvider)
        .open(Strings.inviteMessage(widget.serverName, url, code));
    if (!opened && mounted) {
      showGlassSnackbar(
        context,
        Strings.errorInternal,
        kind: SnackbarKind.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final CreatedInvite(:invite, :url, :code) = widget.created;
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.s12,
        children: [
          Text(
            Strings.inviteLink,
            style: AppText.footnoteStrong.copyWith(
              color: context.colors.textSecondary,
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.s4,
            children: [
              // The font would draw "://" as one sign with a gap.
              Text(
                url,
                style: AppText.code.copyWith(
                  fontFeatures: const [FontFeature.disable('calt')],
                ),
              ),
              Text(Strings.inviteCodeLine(code), style: AppText.code),
            ],
          ),
          SharingNote(
            Strings.inviteSummary(
              widget.days,
              invite.maxUses,
              roleLabel(invite.role),
            ),
          ),
          Row(
            spacing: AppSpacing.s12,
            children: [
              Expanded(
                child: AppButton.secondary(
                  label: Strings.copy,
                  icon: _copied ? AppIcons.check : null,
                  oneLine: true,
                  onPressed: _copy,
                ),
              ),
              Expanded(
                child: AppButton(
                  label: Strings.share,
                  oneLine: true,
                  onPressed: _share,
                ),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.s4,
            children: [
              const SharingNote(Strings.inviteOnce),
              if (invite.role == Role.operator)
                const SharingNote(Strings.inviteOperatorNote),
            ],
          ),
        ],
      ),
    );
  }
}

/// The invites that can still be used.
class _ActiveInvites extends ConsumerWidget {
  const _ActiveInvites({
    required this.serverId,
    required this.invites,
    required this.onRevoke,
  });

  final String serverId;
  final List<Invite> invites;
  final ValueChanged<Invite> onRevoke;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(
      revokeInviteProvider(serverId).select((form) => form.busy),
    );
    final now = ref.watch(clockProvider)();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppPage.hasHeaderRow(context) ? AppSpacing.s12 : AppSpacing.s16,
      children: [
        const SectionHeader(Strings.activeInvites),
        ListGroup(
          children: [
            for (final invite in invites)
              _InviteRow(
                key: ValueKey(invite.id),
                title: Strings.inviteUses(
                  roleLabel(invite.role),
                  invite.usedCount,
                  invite.maxUses,
                ),
                detail: Strings.inviteDetail(
                  invite.createdBy.displayName,
                  Strings.validUntil(formatDate(invite.expiresAt, now)),
                ),
                onRevoke: busy ? null : () => onRevoke(invite),
              ),
          ],
        ),
      ],
    );
  }
}

class _InviteRow extends StatelessWidget {
  const _InviteRow({
    super.key,
    required this.title,
    required this.detail,
    required this.onRevoke,
  });

  final String title;
  final String detail;
  final VoidCallback? onRevoke;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.s16,
      vertical: AppSpacing.s12,
    ),
    child: Row(
      spacing: AppSpacing.s12,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AppText.body.tabular),
              SharingNote(detail),
            ],
          ),
        ),
        AppIconButton(
          icon: AppIcons.trash,
          label: Strings.revokeInvite,
          danger: true,
          onPressed: onRevoke,
        ),
      ],
    ),
  );
}
