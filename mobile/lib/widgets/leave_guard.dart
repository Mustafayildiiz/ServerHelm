import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/strings.dart';
import 'glass/glass_dialog.dart';

/// Asks before a page with unsaved changes closes (docs/17, 13): when
/// the user goes back, or taps the current destination in the menu.
///
/// Another destination keeps the page and its changes, so it does not ask. A page that
/// closes for another reason, such as the end of the session, is not held up either.
class LeaveGuard extends StatefulWidget {
  const LeaveGuard({
    super.key,
    required this.hasChanges,
    required this.message,
    required this.onLeave,
    required this.child,
  });

  final bool hasChanges;

  /// Says what would be lost.
  final String message;

  /// Closes the page. The button of the page calls [LeaveGuardState.leave].
  final VoidCallback onLeave;
  final Widget child;

  /// Whether the pages of the destination with this [index] may close.
  static Future<bool> allowsClosing(int index) async {
    for (final guard in [..._active]) {
      if (guard._destination == index && !await guard._ask()) return false;
    }
    return true;
  }

  static final _active = <LeaveGuardState>[];

  @override
  State<LeaveGuard> createState() => LeaveGuardState();
}

class LeaveGuardState extends State<LeaveGuard> {
  /// Where the page is. It is on the screen when it opens.
  int? _destination;

  @override
  void initState() {
    super.initState();
    _destination = StatefulNavigationShell.maybeOf(context)?.currentIndex;
    LeaveGuard._active.add(this);
  }

  @override
  void dispose() {
    LeaveGuard._active.remove(this);
    super.dispose();
  }

  Future<bool> _ask() async =>
      !widget.hasChanges ||
      await showGlassDialog(
        context,
        title: Strings.leaveTitle,
        message: widget.message,
        confirmLabel: Strings.leaveWithoutSaving,
        cancelLabel: Strings.stay,
      );

  /// Closes the page, after a question if there are changes.
  Future<void> leave() async {
    if (await _ask() && mounted) widget.onLeave();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !widget.hasChanges,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) leave();
    },
    child: widget.child,
  );
}
