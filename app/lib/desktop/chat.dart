import 'package:material_ui/material_ui.dart';

import '../screens/chat.dart';
import '../state.dart';
import '../theme.dart';
import 'sidebar.dart';
import 'window_frame.dart';

/// A chat on PC: the sidebar, and the phone's chat screen in the main panel, told the panel is its whole screen.
class DesktopChat extends StatefulWidget {
  const DesktopChat({super.key, this.chatId, this.prompt});
  static const route = 'desktop-chat';
  final String? chatId, prompt;

  @override
  State<DesktopChat> createState() => _DesktopChatState();
}

class _DesktopChatState extends State<DesktopChat> {
  @override
  void dispose() {
    app.load().ignore(); // a new chat's topic shows up in the sidebar
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DesktopPage(
    sidebar: DesktopSidebar(chatId: widget.chatId),
    // No dome flight between chats: it flies across the whole window, over the sidebar.
    child: HeroMode(enabled: false, child: ChatScreen(chatId: widget.chatId, prompt: widget.prompt, embedded: true)),
  );
}

/// The sidebar, and a phone screen in the main panel, told the panel is its whole screen.
class DesktopPage extends StatelessWidget {
  const DesktopPage({super.key, required this.sidebar, required this.child});
  final Widget sidebar, child;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: C.bg,
    body: WindowFrame(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: 248, child: sidebar),
          Expanded(
            // Flush with the window's top, right and bottom, so the window buttons sit cleanly on the cobalt.
            child: ClipRRect(
              borderRadius: const BorderRadius.horizontal(left: Radius.circular(28)),
              child: LayoutBuilder(
                builder: (context, box) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(size: box.biggest, padding: EdgeInsets.zero),
                  child: child,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
