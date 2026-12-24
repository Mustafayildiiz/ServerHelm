import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../providers/server_providers.dart';
import '../../widgets/widgets.dart';

/// Viewfinder of screen 5. The camera starts when the user asks for it, and runs only
/// while this widget can be seen.
class QrViewfinder extends ConsumerStatefulWidget {
  const QrViewfinder({super.key, required this.onRead});

  /// Gets the content of a QR code again and again while the camera sees it.
  final ValueChanged<String> onRead;

  @override
  ConsumerState<QrViewfinder> createState() => _QrViewfinderState();
}

class _QrViewfinderState extends ConsumerState<QrViewfinder> {
  late final AppLifecycleListener _lifecycle;
  bool _inFront = true;
  bool _asking = false;

  /// `null` until the user has opened the camera.
  bool? _allowed;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onInactive: () => setState(() => _inFront = false),
      onResume: _resume,
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    if (_asking) return;
    _asking = true;
    final allowed = await ref.read(qrScannerProvider).askPermission();
    _asking = false;
    if (mounted) setState(() => _allowed = allowed);
  }

  Future<void> _resume() async {
    setState(() => _inFront = true);
    if (_allowed == null) return;
    // Maybe the user comes from the settings.
    final allowed = await ref.read(qrScannerProvider).isAllowed();
    if (mounted) setState(() => _allowed = allowed);
  }

  @override
  Widget build(BuildContext context) {
    final scanner = ref.watch(qrScannerProvider);
    final allowed = _allowed ?? false;
    final denied = _allowed == false;
    // Off below another page and while another destination is selected.
    final visible = _inFront && TickerMode.valuesOf(context).enabled;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.s16,
      children: [
        Center(
          child: Container(
            width: AppSizes.viewfinderWidth,
            constraints: const BoxConstraints(
              minHeight: AppSizes.viewfinderHeight,
            ),
            decoration: BoxDecoration(
              color: context.colors.raised,
              borderRadius: AppRadii.r24,
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (allowed)
                  SizedBox(
                    height: AppSizes.viewfinderHeight,
                    child: visible
                        ? scanner.preview(onRead: widget.onRead)
                        : null,
                  )
                else
                  _Hint(denied ? Strings.cameraDenied : Strings.qrHint),
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _CornerPainter(context.colors.accent),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (allowed)
          Text(
            Strings.qrHint,
            textAlign: TextAlign.center,
            style: AppText.callout.copyWith(
              color: context.colors.textSecondary,
            ),
          )
        else if (denied)
          AppButton.secondary(
            label: Strings.openSettings,
            onPressed: scanner.openSettings,
          )
        else
          AppButton.secondary(label: Strings.openCamera, onPressed: _open),
      ],
    );
  }
}

/// Icon and text while there is no picture.
class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final color = context.colors.textSecondary;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s40 + AppSpacing.s24,
        vertical: AppSpacing.s40,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.s12,
        children: [
          Icon(AppIcons.camera, size: AppSizes.iconLarge, color: color),
          Semantics(
            liveRegion: true,
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: AppText.callout.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// The four corners around the place for the QR code.
class _CornerPainter extends CustomPainter {
  const _CornerPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const margin = EdgeInsets.symmetric(
      horizontal: AppSpacing.s40,
      vertical: AppSpacing.s20,
    );
    const length = AppSizes.viewfinderCorner;
    final frame = margin.deflateRect(Offset.zero & size);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = AppSizes.viewfinderLine;

    for (final (corner, x, y) in [
      (frame.topLeft, 1, 1),
      (frame.topRight, -1, 1),
      (frame.bottomRight, -1, -1),
      (frame.bottomLeft, 1, -1),
    ]) {
      final radius = AppRadii.r12.topLeft;
      canvas.drawPath(
        Path()
          ..moveTo(corner.dx, corner.dy + y * length)
          ..lineTo(corner.dx, corner.dy + y * radius.y)
          ..arcToPoint(
            corner + Offset(x * radius.x, 0),
            radius: radius,
            clockwise: x == y,
          )
          ..lineTo(corner.dx + x * length, corner.dy),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_CornerPainter oldDelegate) => oldDelegate.color != color;
}
