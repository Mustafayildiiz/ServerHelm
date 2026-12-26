import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/console_command.dart';
import '../../core/format.dart';
import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/console_provider.dart';
import '../../providers/server_providers.dart';
import '../../providers/service_providers.dart';
import '../../widgets/keyboard_space.dart';
import '../../widgets/widgets.dart';
import '../labels.dart';
import '../services/service_commands.dart';
import 'console_lines.dart';

/// 26. The commands of screen 9 as typed lines. Not a shell, see `console_command.dart`.
class ConsoleScreen extends ConsumerStatefulWidget {
  const ConsoleScreen({super.key, required this.serverId});

  final String serverId;

  @override
  ConsumerState<ConsoleScreen> createState() => _ConsoleScreenState();
}

class _ConsoleScreenState extends ConsumerState<ConsoleScreen> {
  final _input = TextEditingController();
  final _focus = FocusNode();

  /// Per service, see [serviceStatusDelay].
  final _lateReloads = <String, Timer>{};

  String get _id => widget.serverId;
  ConsoleNotifier get _console => ref.read(consoleProvider(_id).notifier);

  @override
  void dispose() {
    for (final timer in _lateReloads.values) {
      timer.cancel();
    }
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  // Input.

  Future<void> _run(String line) async {
    final typed = _input.text;
    final isDone = await _console.run(line);
    if (!mounted) return;
    // The question takes the place of the input.
    if (ref.read(consoleProvider(_id)).question != null) _focus.unfocus();
    if (isDone && _input.text == typed) _input.clear();
  }

  void _write(String line) => _input.value = TextEditingValue(
    text: line,
    selection: TextSelection.collapsed(offset: line.length),
  );

  void _confirm() {
    _input.clear();
    _console.confirm();
  }

  void _goBack() => ref.read(consoleProvider(_id)).question != null
      ? _console.cancel()
      : goBack(context, fallback: AppRoutes.server(_id));

  // Commands.

  Future<void> _ended(CommandLane lane, Command command) async {
    await _console.ended(lane, command);
    if (!mounted || lane.isLog) return;
    final service = lane.serviceId;
    _lateReloads[service]?.cancel();
    _lateReloads[service] = Timer(
      serviceStatusDelay,
      () => _console.settled(service).ignore(),
    );
  }

  // Page.

  /// What is left of the screen above a keyboard of this height, for the panel beside
  /// the output.
  _Room _roomFor(double keyboard) {
    if (keyboard == 0 ||
        MediaQuery.orientationOf(context) == Orientation.portrait) {
      return _Room.full;
    }
    final height =
        MediaQuery.sizeOf(context).height -
        MediaQuery.viewPaddingOf(context).top -
        keyboard;
    return height < AppSizes.pageTopLandscape + AppSizes.consolePanelLow
        ? _Room.withoutTopBar
        : _Room.low;
  }

  @override
  Widget build(BuildContext context) {
    // Alive as long as the screen.
    ref
      ..listen(consoleProvider(_id), (_, _) {})
      // Also while a question takes the place of the suggestions.
      ..listen(
        servicesProvider((serverId: _id, query: allServices)),
        (_, _) {},
      );
    final name = ref.watch(
      serverProvider(_id).select((server) => server.value?.name),
    );
    final isAsking = ref.watch(
      consoleProvider(_id).select((console) => console.question != null),
    );
    return PopScope(
      canPop: !isAsking,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _console.cancel();
      },
      child: KeyboardSelect(
        select: _roomFor,
        builder: (context, room) => AppPage(
          showsTabBar: false,
          topBar: room == _Room.withoutTopBar
              ? null
              : GlassTopBar.detail(
                  title: Strings.titleConsole,
                  subtitle: name,
                  onBack: _goBack,
                  button: (
                    icon: AppIcons.eraser,
                    label: Strings.clearScreen,
                    onPressed: _console.clear,
                  ),
                ),
          tool: name == null ? null : PageNote(name, maxLines: 1),
          builder: (context, padding) => Repeat(
            every: null,
            onTick: () => _console.reload().ignore(),
            child: Consumer(
              builder: (context, ref, _) => DataView(
                value: ref.watch(serverProvider(_id)),
                errorTitle: Strings.serverFailed,
                onRetry: () => ref.invalidate(serverProvider(_id)),
                frame: (state) =>
                    AppPageColumns(padding: padding, leading: [state]),
                builder: (context, _) => _content(padding, room),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(EdgeInsets padding, _Room room) {
    final system = MediaQuery.viewPaddingOf(context);
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    // Without the top bar nothing covers what scrolls behind the clock.
    final clock = room == _Room.withoutTopBar ? system.top : 0.0;
    final top = room == _Room.withoutTopBar ? AppSpacing.s4 : padding.top;
    return Stack(
      children: [
        Positioned.fill(
          // The same widgets in both directions, so that nothing typed is lost.
          child: Flex(
            direction: landscape ? Axis.horizontal : Axis.vertical,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Padding(
                  // The rows have the space at the edge of the screen themselves.
                  padding: EdgeInsets.only(
                    left: padding.left - AppSpacing.edge,
                    top: clock,
                    right: landscape ? 0 : padding.right - AppSpacing.edge,
                  ),
                  child: _Output(serverId: _id, top: top, onRepeat: _write),
                ),
              ),
              Padding(
                padding: landscape
                    ? EdgeInsets.only(
                        top: clock + top,
                        right: padding.right,
                        bottom: room == _Room.full
                            ? system.bottom + AppSpacing.s16
                            : AppSpacing.s4,
                      )
                    : EdgeInsets.zero,
                child: _panel(room, landscape: landscape),
              ),
            ],
          ),
        ),
        _Followed(serverId: _id, onEnded: _ended),
      ],
    );
  }

  Widget _panel(_Room room, {required bool landscape}) => Consumer(
    builder: (context, ref, _) {
      final question = ref.watch(
        consoleProvider(_id).select((console) => console.question),
      );
      final place = !landscape
          ? ConsolePanelPlace.below
          : room == _Room.full
          ? ConsolePanelPlace.beside
          : ConsolePanelPlace.besideLow;
      if (question != null) {
        final asked = questionFor(question.action, question.service.name)!;
        return ConsolePanel(
          place: place,
          content: ConsoleQuestionText(title: asked.title, text: asked.text),
          controls: ConfirmButtons(
            label: actionLabel(question.action),
            danger: asked.danger,
            onCancel: _console.cancel,
            onConfirm: _confirm,
          ),
        );
      }
      return ConsolePanel(
        place: place,
        content: _Suggestions(
          serverId: _id,
          input: _input,
          inOneLine: place != ConsolePanelPlace.beside,
          onRun: _run,
          onWrite: _write,
        ),
        controls: ConsoleInput(
          controller: _input,
          focusNode: _focus,
          onSend: () => _run(_input.text),
        ),
      );
    },
  );
}

/// How much the keyboard leaves of a screen in landscape.
enum _Room { full, low, withoutTopBar }

class _Output extends ConsumerStatefulWidget {
  const _Output({
    required this.serverId,
    required this.top,
    required this.onRepeat,
  });

  final String serverId;

  /// Where the text starts.
  final double top;
  final ValueChanged<String> onRepeat;

  @override
  ConsumerState<_Output> createState() => _OutputState();
}

class _OutputState extends ConsumerState<_Output> {
  /// What is shown for an entry. Most of them do not change any more.
  Map<ConsoleEntry, ConsoleBlock> _blocks = Map.identity();
  List<ConsoleEntry>? _entries;
  List<ConsoleBlock> _shown = const [];

  void _update(List<ConsoleEntry> entries) {
    if (identical(entries, _entries)) return;
    _entries = entries;
    final known = _blocks;
    _blocks = Map.identity();
    for (final entry in entries) {
      _blocks[entry] =
          known[entry] ??
          (
            id: entry.id,
            command: entry.line,
            time: formatClock(entry.time),
            lines: consoleLines(entry.result),
          );
    }
    _shown = _blocks.values.toList();
  }

  @override
  Widget build(BuildContext context) {
    _update(
      ref.watch(
        consoleProvider(widget.serverId).select((console) => console.entries),
      ),
    );
    if (_shown.isEmpty) {
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.edge,
          widget.top,
          AppSpacing.edge,
          AppSpacing.s16,
        ),
        child: const PageNote(Strings.consoleEmpty),
      );
    }
    return ConsoleOutput(
      blocks: _shown,
      onRepeat: widget.onRepeat,
      // The first heading starts with the space between two commands.
      top: math.max(0, widget.top - AppSpacing.s24),
    );
  }
}

class _Suggestions extends ConsumerWidget {
  const _Suggestions({
    required this.serverId,
    required this.input,
    required this.inOneLine,
    required this.onRun,
    required this.onWrite,
  });

  final String serverId;
  final TextEditingController input;
  final bool inOneLine;
  final ValueChanged<String> onRun;
  final ValueChanged<String> onWrite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final services =
        ref
            .watch(servicesProvider((serverId: serverId, query: allServices)))
            .value ??
        const [];
    final active = {
      for (final service in services)
        if (_isActive(ref, service)) service.id,
    };
    return ValueListenableBuilder(
      valueListenable: input,
      builder: (context, value, _) {
        final suggestions = suggestFor(
          value.text,
          services,
          isActive: (service) => active.contains(service.id),
        );
        return ConsoleSuggestions(
          hint: suggestions.hint,
          inOneLine: inOneLine,
          chips: [
            for (final item in suggestions.items)
              CommandChip(
                label: item.label,
                onTap: () => item.runs ? onRun(item.line) : onWrite(item.line),
              ),
          ],
        );
      },
    );
  }

  static bool _isActive(WidgetRef ref, Service service) {
    final lane = (serviceId: service.id, isLog: false);
    final isSending = ref.watch(
      sendCommandProvider(lane).select((form) => form.busy),
    );
    return ref.watch(followedCommandProvider(lane)).activeOf(service) != null ||
        isSending;
  }
}

/// Asks how the commands of the console are getting on. Not part of the output, because
/// it only builds what is visible.
class _Followed extends ConsumerWidget {
  const _Followed({required this.serverId, required this.onEnded});

  final String serverId;
  final Future<void> Function(CommandLane lane, Command command) onEnded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lanes = ref.watch(
      consoleProvider(serverId).select((console) => console.lanes),
    );
    return Stack(
      children: [
        for (final lane in lanes)
          CommandPoll(
            key: ValueKey(lane),
            lane: lane,
            commandId: ref.watch(
              followedCommandProvider(lane)
                  .select((followed) => followed.command?.id),
            ),
            onEnded: (command) => onEnded(lane, command),
            onUnreadable: () =>
                ref.read(consoleProvider(serverId).notifier).lost(lane),
            child: const SizedBox.shrink(),
          ),
      ],
    );
  }
}
