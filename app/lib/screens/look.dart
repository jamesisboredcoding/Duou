import 'package:material_ui/material_ui.dart';

import '../components.dart';
import '../theme.dart';

/// Settings: Daytime, Nighttime, or Auto by the clock. Kept on this device.
class LookSection extends StatelessWidget {
  const LookSection({super.key});

  Future<void> _pick(BuildContext context, {required bool night}) async {
    final t = await showTimePicker(
      context: context,
      initialTime: night ? looks.nightFrom : looks.dayFrom,
      helpText: night ? 'Nighttime from' : 'Daytime from',
    );
    if (t != null) night ? looks.set(nightFrom: t) : looks.set(dayFrom: t);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: looks,
        builder: (context, _) {
          final auto = looks.look == Look.auto;
          final nightNow = looks.nightAt(DateTime.now());
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SectionTitle('Look', sub: 'Daytime or Nighttime. Auto picks for you by the time of day.'),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(20)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final (look, title, sub) in const [
                  (Look.auto, 'Auto', 'Follows the clock'),
                  (Look.day, 'Daytime', 'Always light'),
                  (Look.night, 'Nighttime', 'Always dark'),
                ]) ...[
                  if (look != Look.auto) const SizedBox(width: 10),
                  Expanded(child: _Choice(look, title, sub, on: looks.look == look, onTap: () => looks.set(look: look))),
                ],
              ]),
            ),
            if (auto) ...[
              const SectionTitle('Auto', sub: 'When it\'s evening I switch to Nighttime, and back in the morning.'),
              SectionCard(children: [
                RowTile(
                  icon: Icons.dark_mode_outlined,
                  title: 'Nighttime from',
                  subtitle: 'Evenings and nights',
                  trailing: valueText(Looks.hm(looks.nightFrom)),
                  onTap: () => _pick(context, night: true),
                ),
                RowTile(
                  icon: Icons.light_mode_outlined,
                  title: 'Daytime from',
                  subtitle: 'Mornings and afternoons',
                  trailing: valueText(Looks.hm(looks.dayFrom)),
                  onTap: () => _pick(context, night: false),
                ),
                RowTile(
                  icon: Icons.schedule_rounded,
                  title: 'Right now',
                  subtitle: nightNow
                      ? 'Nighttime. I\'ll switch to Daytime at ${Looks.hm(looks.dayFrom)}.'
                      : 'Daytime. I\'ll switch to Nighttime at ${Looks.hm(looks.nightFrom)}.',
                ),
              ]),
            ],
          ]);
        },
      );
}

class _Choice extends StatelessWidget {
  const _Choice(this.look, this.title, this.sub, {required this.on, required this.onTap});
  final Look look;
  final String title, sub;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tappable(
        radius: 14,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AspectRatio(
              aspectRatio: 148 / 92,
              child: Container(
                foregroundDecoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: on ? C.cobalt : C.track, width: on ? 2.5 : 1),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: switch (look) {
                    Look.day => const _Mini(night: false),
                    Look.night => const _Mini(night: true),
                    Look.auto => const Stack(fit: StackFit.expand, children: [
                        _Mini(night: false),
                        ClipRect(clipper: _RightHalf(), child: _Mini(night: true)),
                      ]),
                  },
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(title, style: body(15, weight: FontWeight.w600)),
            Text(sub, style: body(13, color: C.muted)),
          ]),
        ),
      );
}

class _RightHalf extends CustomClipper<Rect> {
  const _RightHalf();
  @override
  Rect getClip(Size size) => Rect.fromLTRB(size.width / 2, 0, size.width, size.height);
  @override
  bool shouldReclip(_RightHalf oldClipper) => false;
}

/// A tiny Duou window in one look's own colours, whichever look is on.
class _Mini extends StatelessWidget {
  const _Mini({required this.night});
  final bool night;

  @override
  Widget build(BuildContext context) {
    final line = Color(night ? 0xFF9196A3 : 0xFF8D97C9);
    return Container(
      color: Color(night ? 0xFF111216 : 0xFFF4F5FD),
      child: LayoutBuilder(builder: (context, box) {
        final u = box.maxWidth / 148;
        Widget bar(double x, double y, double w, Color c) =>
            Positioned(left: x * u, top: y * u, width: w * u, height: 3 * u, child: ColoredBox(color: c));
        return Stack(children: [
          for (final (y, w) in const [(12.0, 20.0), (22.0, 16.0), (30.0, 18.0), (38.0, 14.0)]) bar(8, y, w, line),
          Positioned(
            left: 34 * u,
            top: 8 * u,
            right: 8 * u,
            bottom: 8 * u,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8 * u),
              child: ColoredBox(
                color: Color(night ? 0xFF2236C8 : 0xFF2340F5),
                child: Stack(children: [
                  bar(8, 9, 52, Colors.white70),
                  bar(8, 16, 40, Colors.white70),
                  Positioned(
                    left: 16 * u,
                    top: 38 * u,
                    width: 74 * u,
                    height: 90 * u,
                    child: ClipOval(child: ColoredBox(color: Color(night ? 0xFFE8EAF2 : 0xFFFFFFFF))),
                  ),
                  for (final (x, y) in const [(44.0, 49.0), (54.0, 48.0)])
                    Positioned(
                      left: x * u,
                      top: y * u,
                      width: 5 * u,
                      height: 8 * u,
                      child: const ClipOval(child: ColoredBox(color: C.navy)),
                    ),
                ]),
              ),
            ),
          ),
        ]);
      }),
    );
  }
}
