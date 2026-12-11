import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../ai/api.dart';
import '../components.dart';
import '../theme.dart';

/// While Duou uses this computer: a yellow ring round the window and a banner to stop it. Esc stops it too.
class ComputerUseSign extends StatefulWidget {
  const ComputerUseSign({super.key, required this.child});
  final Widget child;

  @override
  State<ComputerUseSign> createState() => _ComputerUseSignState();
}

class _ComputerUseSignState extends State<ComputerUseSign> {
  bool _esc(KeyEvent e) {
    if (!ai.computerUse.value || e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.escape) return false;
    _stop();
    return true;
  }

  void _stop() => ai.stopComputerUse().catchError((Object _) {}); // stopped here either way

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_esc);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_esc);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: ai.computerUse,
    builder: (context, on, child) => Stack(
      children: [
        child!,
        if (on) ...[
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(border: Border.all(color: C.yellow, width: 5)),
              child: const SizedBox.expand(),
            ),
          ),
          Positioned(
            top: 12,
            left: 0,
            right: 0,
            child: Center(
              child: Material(
                color: C.navy,
                shape: const StadiumBorder(),
                elevation: 8,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 6, 6, 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.mouse_rounded, color: C.yellow, size: 18),
                      const SizedBox(width: 10),
                      Text('Duou is using your computer', style: body(15, weight: FontWeight.w600, color: Colors.white)),
                      const SizedBox(width: 16),
                      Tappable(
                        color: C.yellow,
                        radius: 18,
                        onTap: _stop,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                          child: Text('Stop   Esc', style: body(14, weight: FontWeight.w700, color: C.navy)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    ),
    child: widget.child,
  );
}
