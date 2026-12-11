import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../ai/api.dart';
import '../mascot.dart';
import '../theme.dart';
import 'home.dart';
import 'sign_in.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  // One loop for the stars, as on the "Splash (animated)" frame in duou.jdb.
  late final _t = AnimationController(vsync: this, duration: const Duration(milliseconds: 6400))..repeat();

  @override
  void initState() {
    super.initState();
    final signedIn = ai.restore();
    Future.delayed(const Duration(milliseconds: 1800), () async {
      final home = await signedIn;
      var up = false;
      for (var i = 0; i < 3 && !up; i++) {
        up = await ai.health();
        if (!up) await Future<void>.delayed(const Duration(seconds: 1));
      }
      if (!up) {
        ai.reachable.value = false;
        while (!ai.reachable.value) {
          await Future<void>.delayed(const Duration(milliseconds: 300));
        }
      }
      if (!mounted) return;
      Navigator.of(context).pushReplacement(PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 500),
        pageBuilder: (_, _, _) => home ? const HomeScreen() : const SignInScreen(),
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      ));
    });
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  // Laid out on the design's 390 x 844 frame, stretched to the screen.
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: C.panel,
        body: LayoutBuilder(builder: (context, box) {
          final x = box.maxWidth / 390, y = box.maxHeight / 844;
          Widget circle(double l, double t, double d, Color c) => Positioned(
              left: l * x, top: t * y, width: d * x, height: d * x, child: DecoratedBox(decoration: BoxDecoration(color: c, shape: BoxShape.circle)));
          return Stack(clipBehavior: Clip.hardEdge, children: [
            circle(-180, -120, 520, const Color(0xFF2D4BFF)),
            circle(200, 200, 420, const Color(0xFF1C35DE)),
            Positioned(
              left: 45 * x,
              top: 236 * y,
              right: 24,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('duou', style: display(64, color: Colors.white, height: 1.2).copyWith(letterSpacing: -2)),
                const SizedBox(height: 8),
                Text('Notices things, so you don\'t have to.', style: body(16, weight: FontWeight.w500, color: const Color(0xFFC7CEFF))),
              ]),
            ),
            AnimatedBuilder(
              animation: _t,
              builder: (context, _) {
                final a = _t.value * 2 * pi;
                // Big star: a slow tilt and a little pop now and then; small one twinkles.
                final pop = 1 + 0.17 * max(0, sin(a * 4)) * (sin(a * 4) > 0.9 ? 1 : 0.4);
                return Stack(children: [
                  Positioned(
                    left: 296 * x,
                    top: 418 * y,
                    child: Transform.rotate(
                        angle: 12 * pi / 180 * (0.5 - 0.5 * cos(a * 2)),
                        child: Transform.scale(scale: pop, child: const Star(46, C.yellow))),
                  ),
                  Positioned(
                    left: 64 * x,
                    top: 150 * y,
                    child: Opacity(opacity: 0.55 - 0.35 * cos(a * 2), child: const Star(20, Colors.white)),
                  ),
                ]);
              },
            ),
            Positioned(
              left: -14 * x,
              width: 418 * x,
              top: 520 * y,
              bottom: -40,
              child: const Mascot(bob: true, eyeScale: 1.2),
            ),
          ]);
        }),
      );
}

/// A four-pointed sparkle.
class Star extends StatelessWidget {
  const Star(this.size, this.color, {super.key});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _StarPainter(color));
}

class _StarPainter extends CustomPainter {
  const _StarPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), r = size.width / 2, inner = r * 0.3;
    final path = Path();
    for (var i = 0; i < 8; i++) {
      final d = i.isEven ? r : inner, ang = -pi / 2 + i * pi / 4;
      final p = c + Offset(cos(ang), sin(ang)) * d;
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path..close(), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_StarPainter o) => o.color != color;
}
