import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/strings.dart';
import '../core/theme/theme.dart';
import '../providers/app_providers.dart';
import '../providers/server_providers.dart';

/// Covers [child] while the app starts (docs/17, Açılış ekranı).
///
/// It goes on from the picture that Android shows before the first frame
/// (`drawable/opening_mark.xml`). The app works below it all the time, and as soon as
/// the first screen has something to show, the cover leaves, finished or not.
class OpeningScreen extends ConsumerStatefulWidget {
  const OpeningScreen({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<OpeningScreen> createState() => _OpeningScreenState();
}

class _OpeningScreenState extends ConsumerState<OpeningScreen>
    with TickerProviderStateMixin {
  late final _play = AnimationController(
    vsync: this,
    duration: AppMotion.opening,
  );
  late final _leave = AnimationController(
    vsync: this,
    duration: AppMotion.openingExit,
  );
  late final _opacity = ReverseAnimation(
    CurvedAnimation(parent: _leave, curve: Curves.easeInCubic),
  );
  ProviderSubscription<Object?>? _servers;
  bool _isOpen = true;

  @override
  void initState() {
    super.initState();
    _play.addStatusListener((status) {
      if (status.isCompleted) _close();
    });
    _leave.addStatusListener((status) {
      if (status.isCompleted) setState(() => _isOpen = false);
    });
    // The first frame takes longest. The movement starts after it.
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  void _start() {
    if (!mounted || !_isOpen) return;
    _play.forward();
    // Only the overview has to load something first.
    if (!(ref.read(currentUserProvider)?.emailVerified ?? false)) {
      return _close();
    }
    final servers = ref.listenManual(
      serversProvider(allServers),
      (_, servers) => _closeWhenLoaded(servers),
    );
    _servers = servers;
    _closeWhenLoaded(servers.read());
  }

  void _closeWhenLoaded(AsyncValue<Object?> servers) {
    if (servers.hasValue || servers.hasError) _close();
  }

  void _close() {
    if (_leave.isAnimating || _leave.isCompleted) return;
    _servers?.close();
    _leave.forward();
    setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) _isOpen = false;
  }

  @override
  void dispose() {
    _play.dispose();
    _leave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      widget.child,
      if (_isOpen)
        // Nobody can tap what is still covered.
        IgnorePointer(
          ignoring: _leave.isAnimating,
          child: ExcludeSemantics(
            child: FadeTransition(
              opacity: _opacity,
              child: AnimatedBuilder(
                animation: _play,
                builder: (context, _) =>
                    _Opening(_play.value * AppMotion.opening.inMilliseconds),
              ),
            ),
          ),
        ),
    ],
  );
}

/// Share of a movement between the milliseconds [from] and [to].
double _share(double time, double from, double to) =>
    Curves.easeOutCubic.transform(((time - from) / (to - from)).clamp(0, 1));

/// One moment of the opening, [time] milliseconds after its start.
class _Opening extends StatelessWidget {
  const _Opening(this.time);

  /// The same size as in `opening_mark.xml`.
  static const double _markSize = 132;
  static const double _nameOffset = 104;
  static const double _nameRise = 10;

  final double time;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final name = _share(time, 320, 620);
    return ColoredBox(
      color: colors.canvas,
      child: CustomPaint(
        painter: _GlowPainter(colors.success, _share(time, 60, 700)),
        child: Stack(
          alignment: Alignment.center,
          children: [
            CustomPaint(
              size: const Size.square(_markSize),
              painter: _ServersPainter(colors, time),
            ),
            Transform.translate(
              offset: Offset(0, _nameOffset + _nameRise * (1 - name)),
              child: Opacity(
                opacity: name,
                // Part of the picture, so it does not follow the text size.
                child: Text(
                  Strings.appName,
                  textScaler: TextScaler.noScaling,
                  style: AppText.largeTitle.copyWith(
                    color: colors.textPrimary,
                    // No page is around it that would set this.
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GlowPainter extends CustomPainter {
  const _GlowPainter(this.color, this.strength);

  final Color color;
  final double strength;

  @override
  void paint(Canvas canvas, Size size) {
    final circle = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: size.shortestSide * (0.45 + 0.35 * strength),
    );
    canvas.drawOval(
      circle,
      Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: 0.16 * strength),
            color.withValues(alpha: 0),
          ],
        ).createShader(circle),
    );
  }

  @override
  bool shouldRepaint(_GlowPainter old) =>
      old.strength != strength || old.color != color;
}

/// The mark of the app icon: two servers whose lights go on one after the other.
class _ServersPainter extends CustomPainter {
  const _ServersPainter(this.colors, this.time);

  /// The drawing has the units of the icon.
  static const double _units = 256;
  static const double _light = 12;

  final AppColors colors;
  final double time;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / _units);
    for (final (top, start, load) in const [
      (40.0, 80.0, 60.0),
      (136.0, 230.0, 38.0),
    ]) {
      final on = _share(time, start, start + 250);
      final ring = _share(time, start, start + 540);
      final middle = top + 40;
      final box = RRect.fromLTRBR(
        32,
        top,
        224,
        top + 80,
        const Radius.circular(20),
      );
      final line = Paint()
        ..strokeWidth = 12
        ..strokeCap = StrokeCap.round;
      final light = Offset(182, middle);
      canvas
        ..drawRRect(box, Paint()..color = colors.surface)
        ..drawRRect(
          box.deflate(7),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 14
            ..color = colors.textPrimary,
        )
        ..drawLine(
          Offset(68, middle),
          Offset(128, middle),
          line..color = colors.raised,
        );
      if (on > 0) {
        canvas.drawLine(
          Offset(68, middle),
          Offset(68 + load * on, middle),
          line..color = colors.textSecondary,
        );
      }
      if (ring > 0 && ring < 1) {
        canvas.drawCircle(
          light,
          _light + 34 * ring,
          Paint()..color = colors.success.withValues(alpha: 0.35 * (1 - ring)),
        );
      }
      canvas.drawCircle(
        light,
        _light,
        Paint()..color = Color.lerp(colors.textTertiary, colors.success, on)!,
      );
    }
  }

  @override
  bool shouldRepaint(_ServersPainter old) =>
      old.time != time || old.colors != colors;
}
