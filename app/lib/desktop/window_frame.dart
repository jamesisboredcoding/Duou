import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../theme.dart';
import 'pc_prefs.dart';

/// Our own title bar, the system one being off (linux/runner/my_application.cc), so each screen's colour
/// runs to the top edge: a strip along the top that drags the window (double-click maximises),
/// window buttons on the right, and resize handles on every edge. Each screen wraps itself in one;
/// [light] when what's under the buttons is light, so they turn navy.
class WindowFrame extends StatelessWidget {
  const WindowFrame({super.key, required this.child, this.light = false});
  final Widget child;
  final bool light;

  @override
  Widget build(BuildContext context) {
    Window? window() => WindowManager.instance.getCurrent();
    final ink = light ? C.ink : Colors.white;
    return DragToResizeArea(
      child: Stack(
        children: [
          child,
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 44,
            child: Row(
              children: [
                Expanded(child: DragToMoveArea(child: const SizedBox.expand())),
                _WindowButton(Icons.remove_rounded, 'Minimise', ink, () => window()?.minimize()),
                _WindowButton(Icons.crop_square_rounded, 'Maximise', ink, () {
                  final w = window();
                  if (w == null) return;
                  w.isMaximized ? w.unmaximize() : w.maximize();
                }),
                _WindowButton(Icons.close_rounded, 'Close', ink, pcPrefs.close, hover: C.danger),
                const SizedBox(width: 10),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WindowButton extends StatelessWidget {
  const _WindowButton(this.icon, this.label, this.ink, this.onTap, {this.hover});
  final IconData icon;
  final String label;
  final Color ink;
  final VoidCallback onTap;
  final Color? hover;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 6),
    child: IconButton(
      icon: Icon(icon, size: 16, color: ink),
      tooltip: label,
      onPressed: onTap,
      constraints: const BoxConstraints.tightFor(width: 28, height: 28),
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(
        backgroundColor: ink.withValues(alpha: 0.1),
        hoverColor: hover ?? ink.withValues(alpha: 0.16),
      ),
    ),
  );
}
