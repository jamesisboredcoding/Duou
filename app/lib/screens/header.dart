import 'package:material_ui/material_ui.dart';

import '../theme.dart';

class BlueHeader extends StatelessWidget {
  const BlueHeader({super.key, required this.title, required this.sub, this.bottom, this.peek});
  final String title, sub;
  final Widget? bottom, peek;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final wide = w > 768; // the PC panel: line up with the page's centred column
    return Container(
        clipBehavior: Clip.hardEdge,
        decoration: BoxDecoration(color: C.panel),
        child: Stack(children: [
          if (peek != null) Positioned(right: -10, bottom: 0, width: 140, height: 74, child: peek!),
          Padding(
            padding: wide ? EdgeInsets.fromLTRB((w - 720) / 2 - 4, 36, (w - 720) / 2 - 4, 32) : const EdgeInsets.fromLTRB(16, 14, 24, 28),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: display(42, color: Colors.white, height: 1.1)),
                  const SizedBox(height: 10),
                  Padding(
                    padding: EdgeInsets.only(right: peek != null ? 110 : 0),
                    child: Text(sub, style: body(15, weight: FontWeight.w500, color: C.rail)),
                  ),
                  if (bottom != null) ...[const SizedBox(height: 16), bottom!],
                ]),
              ),
            ]),
          ),
        ]),
      );
  }
}

/// Stays put while the page scrolls under it.
class NavBar extends StatelessWidget {
  const NavBar({super.key});

  @override
  Widget build(BuildContext context) => Container(
        color: C.panel,
        padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 8, 24, 4),
        alignment: Alignment.centerLeft,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.pop(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.chevron_left_rounded, color: Colors.white, size: 30),
              Text('duou', style: display(24, color: Colors.white)),
            ]),
          ),
        ),
      );
}
