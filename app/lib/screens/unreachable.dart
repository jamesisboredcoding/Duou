import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../ai/api.dart';
import '../mascot.dart';
import '../theme.dart';

/// Shown over everything while the server can't be reached. Checks every 5 seconds and steps aside once it answers.
class UnreachableScreen extends StatefulWidget {
  const UnreachableScreen({super.key});

  @override
  State<UnreachableScreen> createState() => _UnreachableScreenState();
}

class _UnreachableScreenState extends State<UnreachableScreen> {
  late final Timer _timer;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _check());
  }

  Future<void> _check() async {
    if (_checking) return;
    _checking = true;
    final up = await ai.health();
    _checking = false;
    if (!up || !mounted) return;
    _timer.cancel();
    ai.reachable.value = true;
    Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        // Same layout as the splash: words up top, the big dome along the bottom (its white runs under the nav bar).
        child: Scaffold(
          backgroundColor: C.cobalt,
          body: LayoutBuilder(builder: (context, box) {
            final x = box.maxWidth / 390, y = box.maxHeight / 844;
            return Stack(clipBehavior: Clip.hardEdge, children: [
              Positioned(
                left: 45 * x,
                top: 200 * y,
                right: 24,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Server unreachable', style: display(40, color: Colors.white, height: 1.1).copyWith(letterSpacing: -1)),
                  const SizedBox(height: 10),
                  Text('Can\'t reach your Duou server. Trying again every few seconds.',
                      style: body(16, weight: FontWeight.w500, color: const Color(0xFFC7CEFF))),
                ]),
              ),
              Positioned(
                left: -14 * x,
                width: 418 * x,
                top: 520 * y,
                bottom: -40,
                child: const Mascot(mood: Mood.sad, eyeScale: 1.2),
              ),
            ]);
          }),
        ),
      );
}
