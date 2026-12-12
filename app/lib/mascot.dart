import 'dart:async';
import 'dart:math';
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import 'ai/blocks.dart';
import 'theme.dart';

export 'ai/blocks.dart' show Mood;

enum Gaze { ahead, down }

/// One face, as numbers, so moods can blend into each other. Shapes come from the Expressions page in duou.jdb.
class _Face {
  const _Face({this.up = 0, this.squint = 0, this.happy = 0, this.dots = 0, this.sad = 0});
  final double up, squint, happy, dots, sad;

  static _Face of(Mood m) => switch (m) {
        Mood.neutral => const _Face(),
        Mood.thinking => const _Face(up: 1, dots: 1),
        Mood.question => const _Face(squint: 1),
        Mood.happy => const _Face(happy: 1),
        Mood.sad => const _Face(sad: 1),
      };

  static _Face lerp(_Face a, _Face b, double t) => _Face(
        up: lerpDouble(a.up, b.up, t)!,
        squint: lerpDouble(a.squint, b.squint, t)!,
        happy: lerpDouble(a.happy, b.happy, t)!,
        dots: lerpDouble(a.dots, b.dots, t)!,
        sad: lerpDouble(a.sad, b.sad, t)!,
      );
}

class _FaceTween extends Tween<_Face> {
  _FaceTween({required super.end});
  @override
  _Face lerp(double t) => _Face.lerp(begin!, end!, t);
}

/// The white dome with eyes. Fills its whole box: the dome sits at the top,
/// the rest is plain white, so a Hero between two boxes morphs it.
class Mascot extends StatefulWidget {
  const Mascot({super.key, this.gaze = Gaze.ahead, this.mood = Mood.neutral, this.eyeScale = 1, this.bob = false, this.shadow = true, this.blank = false});

  final Gaze gaze;
  final Mood mood;
  final double eyeScale;
  final bool bob;
  final bool shadow;

  /// Just the dome in [C.surface], no face: the hill Duou peeks over at night.
  final bool blank;

  @override
  State<Mascot> createState() => _MascotState();
}

class _MascotState extends State<Mascot> with TickerProviderStateMixin {
  final _rng = Random();
  late final _blink = AnimationController(vsync: this, duration: const Duration(milliseconds: 170));
  late final _think = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));
  late final _bob = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));
  Timer? _timer;

  bool get _thinking => widget.mood == Mood.thinking;

  @override
  void initState() {
    super.initState();
    _scheduleBlink();
    _sync();
  }

  @override
  void didUpdateWidget(Mascot old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    _thinking ? (_think.isAnimating ? null : _think.repeat()) : _think.stop();
    widget.bob || _thinking ? (_bob.isAnimating ? null : _bob.repeat(reverse: true)) : _bob.stop();
  }

  void _scheduleBlink() {
    _timer = Timer(Duration(milliseconds: 2200 + _rng.nextInt(3000)), () async {
      await _blink.forward();
      await _blink.reverse();
      if (_rng.nextInt(4) == 0) {
        await _blink.forward();
        await _blink.reverse();
      }
      if (mounted) _scheduleBlink();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _blink.dispose();
    _think.dispose();
    _bob.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: widget.gaze == Gaze.down ? 1 : 0),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
      builder: (context, down, _) => TweenAnimationBuilder<_Face>(
        tween: _FaceTween(end: _Face.of(widget.mood)),
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutBack,
        // Its own layer: blinking and bobbing repaint the dome only, not the chat drawn over it.
        builder: (context, face, _) => RepaintBoundary(child: AnimatedBuilder(
          animation: Listenable.merge([_blink, _think, _bob]),
          builder: (context, _) => CustomPaint(
            size: Size.infinite,
            painter: _MascotPainter(
              blink: _blink.value,
              down: down,
              face: face,
              phase: _think.value,
              bob: widget.bob || _thinking ? Curves.easeInOut.transform(_bob.value) : 0,
              eyeScale: widget.eyeScale,
              shadow: widget.shadow,
              blank: widget.blank,
            ),
          ),
        )),
      ),
    );
  }
}

class _MascotPainter extends CustomPainter {
  _MascotPainter({
    required this.blink,
    required this.down,
    required this.face,
    required this.phase,
    required this.bob,
    required this.eyeScale,
    required this.shadow,
    this.blank = false,
  });

  final double blink, down, phase, bob, eyeScale;
  final _Face face;
  final bool shadow, blank;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, k = w / 480, s = eyeScale, f = face;
    canvas.translate(0, bob * -8 * s);
    final dome = Path()
      ..moveTo(0, 340 * k)
      ..cubicTo(0, 110 * k, 110 * k, 0, 248 * k, 0)
      ..cubicTo(380 * k, 0, 480 * k, 110 * k, 480 * k, 340 * k)
      ..lineTo(w, size.height + 40)
      ..lineTo(0, size.height + 40)
      ..close();
    if (shadow) canvas.drawShadow(dome, C.navy, 18, false);
    canvas.drawPath(dome, Paint()..color = blank ? C.surface : C.dome);
    if (blank) return;

    // Thinking: eyes drift up and to the right, wandering a little.
    final drift = sin(phase * 2 * pi) * 2.5 * f.up;
    final look = Offset((7.6 + drift) * f.up, down * 6 - 11.5 * f.up) * s;
    final navy = Paint()..color = C.navy;
    final centers = <Offset>[];
    for (final (i, dx, tilt) in [(0, -34.0, 0.10), (1, 34.0, 0.06)]) {
      // Question: left eye squints and drops a touch, right eye opens wider.
      final sy = (i == 0 ? 1 - 0.31 * f.squint : 1 + 0.07 * f.squint) * (1 - 0.07 * f.up) * (1 - 0.15 * f.sad);
      final sx = (i == 0 ? 1 : 1 + 0.07 * f.squint) * (1 - 0.04 * f.up);
      final c = Offset(w * 0.5 + 4 * k + dx * s, 74 * s + (i == 0 ? 3 * f.squint * s : 0) + 8 * f.sad * s) + look;
      centers.add(c);
      final open = (1 - blink * 0.92) * (1 - f.happy);
      if (open <= 0.01) continue;
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(tilt);
      canvas.scale(sx, sy * open);
      canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: 37 * s, height: 54 * s), navy);
      canvas.drawOval(Rect.fromCenter(center: Offset(7 * s, -13 * s), width: 11 * s, height: 12 * s), Paint()..color = Colors.white);
      canvas.restore();
    }
    final (l, r) = (centers[0], centers[1]);
    Paint line(double width, double alpha) => Paint()
      ..color = C.navy.withValues(alpha: alpha.clamp(0, 1))
      ..style = PaintingStyle.stroke
      ..strokeWidth = width * s
      ..strokeCap = StrokeCap.round;

    if (f.squint > 0.01) {
      final lift = (1 - f.squint) * 6 * s;
      canvas.drawPath(
          Path()
            ..moveTo(l.dx - 18.5 * s, l.dy - 24 * s + lift)
            ..quadraticBezierTo(l.dx + 2 * s, l.dy - 25.5 * s + lift, l.dx + 18.5 * s, l.dy - 20.4 * s + lift),
          line(6.4, f.squint));
      canvas.drawPath(
          Path()
            ..moveTo(r.dx - 18.5 * s, r.dy - 28 * s + lift)
            ..quadraticBezierTo(r.dx + 0.6 * s, r.dy - 48.5 * s + lift, r.dx + 25 * s, r.dy - 38 * s + lift),
          line(6.4, f.squint));
    }
    if (f.sad > 0.01) {
      // Sad: brows tilt up toward the middle.
      canvas.drawLine(l + Offset(-18, -26) * s, l + Offset(16, -38) * s, line(6.4, f.sad));
      canvas.drawLine(r + Offset(-16, -38) * s, r + Offset(18, -26) * s, line(6.4, f.sad));
    }
    if (f.happy > 0.01) {
      for (final c in centers) {
        canvas.drawPath(
            Path()
              ..moveTo(c.dx - 17.9 * s, c.dy + 6.4 * s)
              ..quadraticBezierTo(c.dx - 0.6 * s, c.dy - 25.5 * s, c.dx + 16.6 * s, c.dy + 6.4 * s),
            line(9.6, f.happy));
      }
      final cheek = Paint()..color = C.yellow.withValues(alpha: 0.8 * f.happy.clamp(0, 1));
      canvas.drawOval(Rect.fromCenter(center: l + Offset(-24, 23) * s, width: 24 * s, height: 13 * s), cheek);
      canvas.drawOval(Rect.fromCenter(center: r + Offset(28, 23) * s, width: 24 * s, height: 13 * s), cheek);
    }
    if (f.dots > 0.01) {
      // Thought dots pop in one after another, then reset.
      final t = (phase * 2) % 1;
      for (final (i, o, rad) in [(0, const Offset(56, -40), 4.5), (1, const Offset(72, -56), 6.4), (2, const Offset(93, -71), 8.3)]) {
        final pop = Curves.easeOutBack.transform(((t * 4 - i).clamp(0.0, 1.0)));
        if (pop <= 0) continue;
        canvas.drawCircle(r + o * s, rad * s * pop * f.dots.clamp(0, 1), Paint()..color = C.yellow);
      }
    }
  }

  @override
  bool shouldRepaint(_MascotPainter o) =>
      o.blank != blank ||
      o.blink != blink ||
      o.down != down ||
      o.face != face ||
      o.phase != phase ||
      o.bob != bob ||
      o.eyeScale != eyeScale ||
      o.shadow != shadow;
}

/// Nighttime: a dark hill with a small Duou peeking over it, so dark screens stay dark. One piece, so it flies
/// between Home and a chat as one (as the Hero 'dome') instead of the small Duou fading out on its own.
class NightHill extends StatelessWidget {
  const NightHill({super.key, this.gaze = Gaze.ahead, this.mood = Mood.neutral});
  final Gaze gaze;
  final Mood mood;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => Stack(clipBehavior: Clip.none, children: [
          Positioned(
            top: -62,
            left: box.maxWidth / 2 - 85,
            width: 170,
            height: 120,
            child: Mascot(gaze: gaze, mood: mood, eyeScale: 0.45, shadow: false),
          ),
          Positioned.fill(child: Mascot(gaze: gaze, mood: mood, blank: true)),
        ]),
      );
}
