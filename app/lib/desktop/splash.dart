import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../mascot.dart';
import '../screens/splash.dart' show Star;
import '../theme.dart';
import 'window_frame.dart';

/// The PC app's opening: the blue rings swell in, Duou rises from the bottom edge, the wordmark lands
/// and the sparkles pop, then it fades into [next]. About 1.8 s, the same feel as the phone's splash.
class DesktopSplash extends StatefulWidget {
  const DesktopSplash({super.key, required this.next});

  /// What comes after, once it has loaded what it shows (the splash stays up until then).
  final Future<Widget> next;

  @override
  State<DesktopSplash> createState() => _DesktopSplashState();
}

class _DesktopSplashState extends State<DesktopSplash> with TickerProviderStateMixin {
  late final _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..forward().whenComplete(_go);
  late final _loop = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200))..repeat();

  Future<void> _go() async {
    final (next, _) = await (widget.next, Future<void>.delayed(const Duration(milliseconds: 400))).wait;
    if (!mounted) return;
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 500),
      pageBuilder: (_, _, _) => next,
      transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
    ));
  }

  @override
  void dispose() {
    _in.dispose();
    _loop.dispose();
    super.dispose();
  }

  Animation<double> _part(double from, double to, [Curve curve = Curves.easeOutCubic]) =>
      CurvedAnimation(parent: _in, curve: Interval(from, to, curve: curve));

  @override
  Widget build(BuildContext context) {
    final rings = _part(0, 0.6), rise = _part(0.15, 0.75, Curves.easeOutBack), word = _part(0.35, 0.8), tag = _part(0.55, 1), stars = _part(0.6, 1, Curves.elasticOut);
    return Scaffold(
      backgroundColor: C.panel,
      body: WindowFrame(
        child: LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth, h = box.maxHeight, s = min(w / 1280, h / 720);
          Widget ring(double cx, double cy, double d, Color c) => Positioned(
                left: cx - d / 2,
                top: cy - d / 2,
                width: d,
                height: d,
                child: ScaleTransition(scale: rings, child: ClipOval(child: ColoredBox(color: c))),
              );
          return AnimatedBuilder(
            animation: Listenable.merge([_in, _loop]),
            builder: (context, _) {
              final a = _loop.value * 2 * pi;
              return Stack(clipBehavior: Clip.hardEdge, children: [
                ring(w * 0.12, h * 0.05, 900 * s, const Color(0xFF2D4BFF)),
                ring(w * 0.92, h * 0.95, 760 * s, const Color(0xFF1C35DE)),
                // Duou rises from the bottom edge and bobs, as on the phone's splash.
                Positioned(
                  left: w / 2 - 260 * s,
                  width: 520 * s,
                  top: h * 0.62 + (1 - rise.value) * h * 0.45,
                  bottom: -60 * s - (1 - rise.value) * h * 0.45,
                  child: const Mascot(bob: true, eyeScale: 1.3),
                ),
                Align(
                  alignment: const Alignment(0, -0.38),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Opacity(
                      opacity: word.value,
                      child: Transform.translate(
                        offset: Offset(0, 24 * (1 - word.value)),
                        child: Text('duou', style: display(110 * s, color: Colors.white, height: 1.1).copyWith(letterSpacing: -3 * s)),
                      ),
                    ),
                    SizedBox(height: 10 * s),
                    Opacity(
                      opacity: tag.value,
                      child: Text('Notices things, so you don\'t have to.', style: body(20 * s, weight: FontWeight.w500, color: C.rail)),
                    ),
                  ]),
                ),
                Positioned(
                  left: w / 2 + 230 * s,
                  top: h * 0.2,
                  child: Transform.rotate(
                    angle: 12 * pi / 180 * (0.5 - 0.5 * cos(a)),
                    child: Transform.scale(scale: stars.value.clamp(0, 1.4), child: Star(56 * s, C.yellow)),
                  ),
                ),
                Positioned(
                  left: w / 2 - 300 * s,
                  top: h * 0.42,
                  child: Opacity(
                    opacity: (tag.value * (0.55 - 0.35 * cos(a))).clamp(0, 1),
                    child: Star(24 * s, Colors.white),
                  ),
                ),
              ]);
            },
          );
        }),
      ),
    );
  }
}
