import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/customization_provider.dart';
import '../../providers/server_providers.dart';
import '../../providers/terminal_provider.dart';
import '../../services/api_exception.dart';
import '../../services/secure_screen.dart';
import '../../widgets/widgets.dart';
import '../auth/auth_fields.dart';
import '../labels.dart';
import 'terminal_keys.dart';
import 'terminal_output.dart';

/// 31. A shell on the server (docs/20). Asks for the password first, also to connect
/// again.
class TerminalScreen extends ConsumerStatefulWidget {
  const TerminalScreen({super.key, required this.serverId});

  final String serverId;

  @override
  ConsumerState<TerminalScreen> createState() => _TerminalScreenState();
}

class _TerminalScreenState extends ConsumerState<TerminalScreen> {
  final _password = TextEditingController();
  final _focus = FocusNode();
  bool _isAsking = false;

  String get _id => widget.serverId;

  @override
  void initState() {
    super.initState();
    unawaited(const SecureScreen().set(secure: true));
  }

  @override
  void dispose() {
    unawaited(const SecureScreen().set(secure: false));
    _password.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _goBack() => goBack(context, fallback: AppRoutes.server(_id));

  Future<void> _leave() async {
    if (ref.read(terminalProvider(_id)).isRunning) {
      final confirmed = await showGlassDialog(
        context,
        title: Strings.closeTerminalTitle,
        message: Strings.closeTerminalText,
        confirmLabel: Strings.closeSheet,
      );
      if (!confirmed || !mounted) return;
      ref.read(terminalProvider(_id).notifier).close();
    }
    _goBack();
  }

  /// Opens the sheet for the password. Without a terminal to look at, closing it leaves
  /// the screen.
  Future<void> _ask(String serverName) async {
    if (_isAsking) return;
    _isAsking = true;
    await showGlassSheet<void>(
      context,
      title: Strings.openTerminal,
      content: (sheet) => Consumer(
        builder: (_, ref, _) {
          final form = ref.watch(openTerminalProvider(_id));
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.s16,
            children: [
              Text(
                Strings.openTerminalText(serverName),
                style: AppText.callout.copyWith(
                  color: sheet.colors.textSecondary,
                ),
              ),
              PasswordField.current(
                label: Strings.password,
                hint: null,
                controller: _password,
                autofocus: true,
                enabled: !form.busy,
                error: form.errors[TerminalOpener.password],
                textInputAction: TextInputAction.done,
                onChanged: () => ref
                    .read(openTerminalProvider(_id).notifier)
                    .change(_password.text, TerminalOpener.password),
                onSubmitted: () => _connect(sheet),
              ),
            ],
          );
        },
      ),
      actions: (sheet) => [
        ListenableBuilder(
          listenable: _password,
          builder: (_, _) => Consumer(
            builder: (_, ref, _) {
              final form = ref.watch(openTerminalProvider(_id));
              return SubmitButton(
                label: Strings.connect,
                busy: form.busy,
                wait: form.wait,
                onPressed: _password.text.isEmpty
                    ? null
                    : () => _connect(sheet),
              );
            },
          ),
        ),
      ],
    );
    if (!mounted) return;
    _password.clear();
    final status = ref.read(terminalProvider(_id));
    // Does not ask again while the page slides away.
    if (status.phase == TerminalPhase.none) return _goBack();
    _isAsking = false;
    if (status.isRunning) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
  }

  Future<void> _connect(BuildContext sheet) async {
    if (_password.text.isEmpty) return;
    // Every error is shown at the field, so none is thrown.
    final connected = await ref
        .read(openTerminalProvider(_id).notifier)
        .submit(_password.text);
    if (!sheet.mounted) return;
    if (connected) {
      Navigator.of(sheet).pop();
    } else {
      showFirstError(sheet);
    }
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text case final text? when text.isNotEmpty && mounted) {
      ref.read(terminalProvider(_id).notifier).paste(text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(terminalProvider(_id));
    // Only needed until the first connection; later for the name.
    final server = ref.watch(serverProvider(_id));
    final name = server.value?.name ?? '';
    if (status.terminal != null) return _running(status, name);

    final view = switch (server.value) {
      final loaded?
          when !loaded.can(Capability.terminalOpen) ||
              loaded.terminal == null =>
        AsyncError<Server>(
          const ApiException(ApiErrorCode.forbidden, Strings.errorForbidden),
          StackTrace.empty,
        ),
      _ => server,
    };
    if (DataView.shows(view) &&
        view.requireValue.terminal == TerminalAvailability.ready) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _ask(name);
      });
      return _frame(name, children: const []);
    }
    return AppPage(
      topBar: GlassTopBar.detail(
        title: Strings.titleTerminal,
        subtitle: name.isEmpty ? null : name,
        onBack: _goBack,
      ),
      showsTabBar: false,
      builder: (context, padding) => AutoRefresh(
        edgeOffset: padding.top,
        // Somebody may be enabling it right now.
        every: const Duration(seconds: 10),
        onRefresh: () => ref.refresh(serverProvider(_id).future),
        child: DataView(
          value: view,
          errorTitle: Strings.terminalFailed,
          onRetry: () => ref.invalidate(serverProvider(_id)),
          frame: (state) => AppPageColumns(padding: padding, leading: [state]),
          builder: (_, server) => _Unavailable(
            padding: padding,
            isDisabled: server.terminal == TerminalAvailability.disabled,
          ),
        ),
      ),
    );
  }

  /// The whole screen without a menu, below the top bar.
  Widget _frame(
    String name, {
    bool showsTopBar = true,
    TopBarButton? button,
    required List<Widget> children,
  }) {
    final system = MediaQuery.viewPaddingOf(context);
    return Scaffold(
      backgroundColor: context.colors.canvas,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: system.top),
          if (showsTopBar)
            Padding(
              padding: EdgeInsets.only(
                left: AppSpacing.s12 + system.left,
                right: AppSpacing.s12 + system.right,
              ),
              child: GlassTopBar.detail(
                title: name,
                subtitle: Strings.titleTerminal,
                onBack: _leave,
                button: button,
              ),
            ),
          ...children,
        ],
      ),
    );
  }

  Widget _running(TerminalStatus status, String name) {
    final system = MediaQuery.viewPaddingOf(context);
    final hasKeyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    // Hardly any line would be left beside the top bar.
    final isCramped = isLandscape && hasKeyboard;
    final session = ref.read(terminalProvider(_id).notifier);
    final custom = ref.watch(customizationProvider);
    // The keyboard covers the system bar.
    final below = hasKeyboard ? 0.0 : system.bottom;

    return PopScope(
      canPop: !status.isRunning,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: _frame(
        name,
        showsTopBar: !isCramped,
        button: status.isRunning
            ? (
                icon: AppIcons.clipboard,
                label: Strings.paste,
                onPressed: _paste,
              )
            : null,
        children: [
          Expanded(
            // The package adds the insets of the phone again.
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              removeBottom: true,
              removeLeft: true,
              removeRight: true,
              child: ClipRect(
                child: TerminalOutputView(
                  // A new one begins with its own selection.
                  key: ObjectKey(status.terminal),
                  terminal: status.terminal!,
                  focusNode: _focus,
                  isRunning: status.isRunning,
                  fontSize: custom.terminalSize.fontSize,
                  colors: custom.terminalColors,
                  padding: EdgeInsets.fromLTRB(
                    AppSpacing.s12 + system.left,
                    isCramped ? 0 : AppSpacing.s8,
                    AppSpacing.s12 + system.right,
                    isCramped ? 0 : AppSpacing.s8,
                  ),
                ),
              ),
            ),
          ),
          if (status.isRunning)
            ColoredBox(
              color: context.colors.surface,
              child: Padding(
                padding: EdgeInsets.only(
                  left: system.left,
                  right: system.right,
                  bottom: below,
                ),
                child: TerminalKeys(
                  session: session,
                  ctrl: status.ctrl,
                  oneRow: isLandscape,
                ),
              ),
            )
          else
            _Ended(
              reason: terminalEndText(status.reason),
              padding: EdgeInsets.fromLTRB(
                AppSpacing.s16 + system.left,
                AppSpacing.s16,
                AppSpacing.s16 + system.right,
                AppSpacing.s16 + below,
              ),
              onConnect: () => _ask(name),
            ),
        ],
      ),
    );
  }
}

/// Why the terminal has ended, below its last output.
class _Ended extends StatelessWidget {
  const _Ended({
    required this.reason,
    required this.padding,
    required this.onConnect,
  });

  final String reason;
  final EdgeInsets padding;
  final VoidCallback onConnect;

  @override
  Widget build(BuildContext context) {
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final text = Semantics(
      liveRegion: true,
      child: Text(reason, style: AppText.body),
    );
    final button = AppButton(
      label: Strings.connectAgain,
      expand: !isLandscape,
      onPressed: onConnect,
    );
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: AppRadii.r24Top,
      ),
      child: isLandscape
          ? Row(
              spacing: AppSpacing.s12,
              children: [
                Expanded(child: text),
                button,
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.s12,
              children: [text, button],
            ),
    );
  }
}

/// The server does not offer a terminal now. It can only be enabled there.
class _Unavailable extends StatelessWidget {
  const _Unavailable({required this.padding, required this.isDisabled});

  final EdgeInsets padding;
  final bool isDisabled;

  @override
  Widget build(BuildContext context) => isDisabled
      ? AppPageColumns(
          padding: padding,
          leading: const [
            InfoBanner(
              kind: BannerKind.info,
              title: Strings.terminalDisabled,
              message: Strings.terminalDisabledText,
            ),
            InfoBanner(
              kind: BannerKind.warning,
              title: Strings.terminalRisk,
              message: Strings.terminalRiskText,
            ),
          ],
          trailing: const [
            SectionHeader(Strings.enableTerminal),
            CommandCard(command: Strings.enableTerminalCommand),
            PageNote(Strings.terminalRefreshes),
          ],
        )
      : AppPageColumns(
          padding: padding,
          leading: const [
            InfoBanner(
              kind: BannerKind.warning,
              title: Strings.terminalOffline,
              message: Strings.terminalOfflineText,
            ),
            PageNote(Strings.terminalReconnects),
          ],
        );
}
