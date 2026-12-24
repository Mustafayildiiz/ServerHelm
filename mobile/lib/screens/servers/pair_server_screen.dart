import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/pairing_code.dart';
import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../core/wait.dart';
import '../../providers/app_providers.dart';
import '../../providers/server_providers.dart';
import '../../widgets/widgets.dart';
import 'qr_viewfinder.dart';

/// 5, step 2. Connects the agent with the code it shows, scanned or typed.
class PairServerScreen extends ConsumerStatefulWidget {
  const PairServerScreen({super.key, required this.serverId});

  final String serverId;

  @override
  ConsumerState<PairServerScreen> createState() => _PairServerScreenState();
}

class _PairServerScreenState extends ConsumerState<PairServerScreen> {
  /// Time between two messages about the same foreign QR code (docs/17, 5).
  static const _foreignPause = Duration(seconds: 3);

  final _code = TextEditingController();

  /// The code that was sent because the camera saw it. It is sent once: an expired one
  /// may stay in front of the camera, and the button is there for another try.
  String? _scanned;

  /// Foreign QR codes that a message was shown for.
  final _foreign = <String, Wait>{};

  @override
  void initState() {
    super.initState();
    _code.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  bool get _complete =>
      PairingCode.clean(_code.text).length == PairingCode.length;

  Future<void> _pair() async {
    if (!_complete) return;
    final paired = await showFormResult(
      context,
      ref
          .read(pairServerProvider(widget.serverId).notifier)
          .submit(PairingCode.clean(_code.text)),
    );
    if (!paired || !mounted) return;
    showGlassSnackbar(context, Strings.paired);
    _leave();
  }

  /// The detail of the server is below this screen.
  void _leave() => goBack(context, fallback: AppRoutes.server(widget.serverId));

  void _read(String content) {
    final now = ref.read(clockProvider)();
    final code = PairingCode.fromQr(content);
    if (code == null) {
      if (_foreign[content]?.isOver(now) ?? true) {
        _foreign[content] = Wait(now, _foreignPause);
        showGlassSnackbar(context, Strings.foreignQr, kind: SnackbarKind.error);
      }
      return;
    }
    final form = ref.read(pairServerProvider(widget.serverId));
    if (code == _scanned || form.busy || !(form.wait?.isOver(now) ?? true)) {
      return;
    }
    _scanned = code;
    HapticFeedback.vibrate();
    _code.text = PairingCode.format(code);
    _pair();
  }

  @override
  Widget build(BuildContext context) {
    final form = ref.watch(pairServerProvider(widget.serverId));
    return AppPage(
      topBar: GlassTopBar.detail(
        title: Strings.titlePairServer,
        onBack: _leave,
      ),
      builder: (context, padding) => AppPageColumns(
        padding: padding,
        leading: [
          const _PairCommand(),
          QrViewfinder(onRead: _read),
        ],
        trailing: [
          const SectionHeader(Strings.enterCode),
          AppTextField(
            label: Strings.pairingCode,
            hint: Strings.pairingCodeHint,
            controller: _code,
            enabled: !form.busy,
            error: form.errors[ServerFields.code],
            // The only type without suggestions of the keyboard.
            keyboardType: TextInputType.visiblePassword,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.done,
            inputFormatters: const [PairingCodeFormatter()],
            onChanged: (code) => ref
                .read(pairServerProvider(widget.serverId).notifier)
                .change(PairingCode.clean(code), ServerFields.code),
            onSubmitted: (_) => _pair(),
          ),
          Text(
            Strings.pairingCodeText,
            style: AppText.callout.copyWith(
              color: context.colors.textSecondary,
            ),
          ),
          SubmitButton(
            label: Strings.pair,
            busy: form.busy,
            wait: form.wait,
            onPressed: _complete ? _pair : null,
          ),
        ],
      ),
    );
  }
}

/// The command that makes the agent show a code, with a button that copies it.
class _PairCommand extends StatefulWidget {
  const _PairCommand();

  @override
  State<_PairCommand> createState() => _PairCommandState();
}

class _PairCommandState extends State<_PairCommand> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(const ClipboardData(text: Strings.pairCommand));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      child: Row(
        spacing: AppSpacing.s12,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.s4,
              children: [
                Text(
                  Strings.pairCommandText,
                  style: AppText.callout.copyWith(
                    color: context.colors.textSecondary,
                  ),
                ),
                const Text(Strings.pairCommand, style: AppText.code),
              ],
            ),
          ),
          AppIconButton(
            icon: _copied ? AppIcons.check : AppIcons.copy,
            label: Strings.copy,
            onPressed: _copy,
          ),
        ],
      ),
    );
  }
}
