import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/codes.dart';
import '../../core/format.dart';
import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/app_providers.dart';
import '../../providers/member_providers.dart';
import '../../widgets/widgets.dart';
import '../labels.dart';
import 'sharing_parts.dart';

/// 25. Shows what an invite offers and joins the server. The code is typed, or comes
/// with a link.
class AcceptInviteScreen extends ConsumerStatefulWidget {
  const AcceptInviteScreen({super.key});

  @override
  ConsumerState<AcceptInviteScreen> createState() => _AcceptInviteScreenState();
}

class _AcceptInviteScreenState extends ConsumerState<AcceptInviteScreen> {
  final _code = TextEditingController();
  final _result = GlobalKey();

  /// What the typed code offers. `null` until the backend has answered.
  InvitePreview? _preview;
  bool _isMember = false;

  @override
  void initState() {
    super.initState();
    // Also for a second link while the screen is open.
    ref.listenManual(inviteCodeProvider, fireImmediately: true, (_, code) {
      if (code == null) return;
      // Providers must not change while widgets are built.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _code.text = InviteCode.format(InviteCode.clean(code));
        _forget();
        ref.read(appLinksProvider).clearInviteCode();
        _check();
      });
    });
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  /// The code without dashes, as the forms take it.
  String get _clean => InviteCode.clean(_code.text);

  /// Drops everything that belongs to the code before.
  void _forget() {
    setState(() {
      _preview = null;
      _isMember = false;
    });
    ref.read(previewInviteProvider.notifier).change(_clean, InviteFields.code);
    ref.read(acceptInviteProvider.notifier).change(_clean, InviteFields.code);
  }

  Future<void> _check() async {
    final code = _clean;
    if (!InviteCode.isComplete(code)) return;
    final form = ref.read(previewInviteProvider.notifier);
    // An older question is still open. It asks again when it sees the new code.
    if (_isBusy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    // Why joining failed the last time.
    ref.read(acceptInviteProvider.notifier).change(code, InviteFields.code);
    final known = await showFormResult(context, form.submit(code));
    if (!mounted) return;
    if (code != _clean) return _restart();
    if (!known) return;
    setState(() {
      _preview = form.preview;
      _isMember = form.preview.alreadyMember;
    });
    _showResult();
  }

  Future<void> _join() async {
    final code = _clean;
    final form = ref.read(acceptInviteProvider.notifier);
    final joined = await showFormResult(context, form.submit(code));
    if (!mounted) return;
    if (joined) {
      showGlassSnackbar(context, Strings.joined(form.server.name));
      // Another link came in meanwhile.
      if (code != _clean) {
        // A sent form stays locked.
        ref.invalidate(acceptInviteProvider);
        return _restart();
      }
      return leaveFor(context, AppRoutes.server(form.server.id));
    }
    if (code != _clean) return _restart();
    if (form.isMember) {
      setState(() => _isMember = true);
    } else if (ref.read(acceptInviteProvider).errors.isNotEmpty) {
      // The invite ended since the preview.
      setState(() => _preview = null);
    }
  }

  void _restart() {
    _forget();
    _check();
  }

  /// Below the keyboard or a large text the answer would open unseen.
  void _showResult() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_result.currentContext case final result? when mounted) {
      Scrollable.ensureVisible(
        result,
        alignment: 0.5,
        duration: AppMotion.of(context, AppMotion.enterDuration),
        curve: AppMotion.curve,
      );
    }
  });

  bool get _isBusy =>
      ref.read(previewInviteProvider).busy ||
      ref.read(acceptInviteProvider).busy;

  @override
  Widget build(BuildContext context) {
    final check = ref.watch(previewInviteProvider);
    final accept = ref.watch(acceptInviteProvider);
    final preview = _preview;
    final hasAnswer = preview != null || _isMember;
    return AppPage(
      topBar: GlassTopBar.detail(
        title: Strings.titleAcceptInvite,
        // After a login this is the first page, and `goBack` would keep it, with the
        // code, behind the menu.
        onBack: () => context.canPop()
            ? context.pop()
            : leaveFor(context, AppRoutes.home),
      ),
      builder: (context, padding) => AppPageColumns(
        padding: padding,
        leading: [
          Text(
            Strings.acceptInviteText,
            style: AppText.callout.copyWith(
              color: context.colors.textSecondary,
            ),
          ),
          AppTextField(
            label: Strings.inviteCode,
            hint: Strings.inviteCodeHint,
            controller: _code,
            enabled: !check.busy && !accept.busy,
            error:
                check.errors[InviteFields.code] ??
                accept.errors[InviteFields.code],
            // The only type without suggestions of the keyboard.
            keyboardType: TextInputType.visiblePassword,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.done,
            inputFormatters: const [CodeFormatter.invite()],
            onChanged: (_) => _forget(),
            onSubmitted: (_) {
              if (!hasAnswer) _check();
            },
          ),
          if (!hasAnswer)
            SubmitButton(
              label: Strings.continueAction,
              busy: check.busy,
              wait: check.wait,
              onPressed: InviteCode.isComplete(_code.text) ? _check : null,
            ),
        ],
        trailing: [
          if (_isMember)
            InfoBanner(
              key: _result,
              kind: BannerKind.info,
              title: Strings.alreadyMember,
              action: AppButton.secondary(
                label: Strings.goToServers,
                onPressed: () => leaveFor(context, AppRoutes.servers),
              ),
            )
          else if (preview != null) ...[
            _PreviewGroup(key: _result, preview: preview),
            if (roleDescription(preview.role) case final text?)
              SharingNote(text),
            SubmitButton(
              label: Strings.join,
              busy: accept.busy,
              wait: accept.wait,
              onPressed: _join,
            ),
            AppButton.secondary(
              label: Strings.cancel,
              onPressed: accept.busy
                  ? null
                  : () => leaveFor(context, AppRoutes.home),
            ),
          ] else if (AppPage.hasHeaderRow(context))
            // Keeps the code in its column.
            const SizedBox.shrink(),
        ],
      ),
    );
  }
}

class _PreviewGroup extends ConsumerWidget {
  const _PreviewGroup({super.key, required this.preview});

  final InvitePreview preview;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListGroup(
    children: [
      SettingRow(
        icon: AppIcons.hardDrives,
        label: Strings.inviteServer,
        value: preview.serverName,
      ),
      SettingRow(
        icon: AppIcons.shieldCheck,
        label: Strings.inviteRole,
        value: roleLabel(preview.role),
      ),
      SettingRow(
        icon: AppIcons.user,
        label: Strings.invitedBy,
        value: preview.invitedBy.displayName,
      ),
      SettingRow(
        icon: AppIcons.calendar,
        label: Strings.inviteValidity,
        value: Strings.validUntil(
          formatDate(preview.expiresAt, ref.watch(clockProvider)()),
        ),
      ),
    ],
  );
}
