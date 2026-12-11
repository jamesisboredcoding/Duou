import 'package:material_ui/material_ui.dart';

import '../ai/api.dart';
import '../components.dart';
import '../state.dart';
import '../theme.dart';
import '../screens/memory.dart';
import '../screens/settings.dart';
import 'chat.dart';

/// Opens a chat beside the sidebar: an earlier one by [chatId], or a new one, sending [prompt] if given.
/// From another chat it takes that one's place, so Back always leads home.
Future<void> openDesktopChat(BuildContext context, {String? chatId, String? prompt}) {
  final inChat = ModalRoute.of(context)?.settings.name == DesktopChat.route;
  final route = PageRouteBuilder<void>(
    settings: const RouteSettings(name: DesktopChat.route),
    pageBuilder: (_, _, _) => DesktopChat(chatId: chatId, prompt: prompt),
    // Thread to thread swaps at once: the sidebar stays put, so a fade only blinks the panel.
    transitionDuration: inChat ? Duration.zero : const Duration(milliseconds: 300),
    transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
  );
  return inChat ? Navigator.of(context).pushReplacement(route) : Navigator.of(context).push(route);
}

/// Settings beside the sidebar.
void openDesktopSettings(BuildContext context) => _open(
  context,
  const DesktopPage(sidebar: DesktopSidebar(settings: true), child: SettingsScreen(embedded: true)),
);

/// On my mind beside the sidebar.
void openDesktopMemory(BuildContext context) => _open(
  context,
  const DesktopPage(sidebar: DesktopSidebar(memory: true), child: MemoryScreen(embedded: true)),
);

void _open(BuildContext context, Widget page) => Navigator.of(context).push(
  PageRouteBuilder<void>(
    pageBuilder: (_, _, _) => page,
    transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
  ),
);

/// The left column on every signed-in screen. [chatId] marks the open chat; [home] and [settings] mark theirs.
class DesktopSidebar extends StatelessWidget {
  const DesktopSidebar({super.key, this.home = false, this.settings = false, this.memory = false, this.chatId});
  final bool home, settings, memory;
  final String? chatId;


  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) => Padding(
      padding: const EdgeInsets.fromLTRB(14, 24, 14, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Text('duou', style: display(28, color: C.cobalt)),
          ),
          const SizedBox(height: 20),
          Tappable(
            color: C.cobalt,
            radius: 14,
            onTap: () => openDesktopChat(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  const Icon(Icons.add_rounded, color: Colors.white, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    'New thread',
                    style: body(15, weight: FontWeight.w600, color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          _Nav(
            Icons.home_outlined,
            'Home',
            selected: home,
            onTap: () => Navigator.of(context).popUntil((r) => r.isFirst),
          ),
          _Nav(Icons.auto_awesome_outlined, 'Memory', selected: memory, onTap: () => memory ? null : openDesktopMemory(context)),
          _Nav(Icons.tune_rounded, 'Settings', selected: settings, onTap: () => settings ? null : openDesktopSettings(context)),
          const SizedBox(height: 22),
          Padding(
            padding: const EdgeInsets.only(left: 12, bottom: 6),
            child: Text(
              'RECENT THREADS',
              style: body(11, weight: FontWeight.w700, color: C.faint).copyWith(letterSpacing: 1),
            ),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                for (final t in app.threads.take(12)) _ThreadRow(t.chatId, t.title, t.when, open: t.chatId == chatId),
              ],
            ),
          ),
          // Room between the scrolling chats and the account, so the list doesn't run into it.
          Divider(height: 25, thickness: 1, color: C.track),
          Row(
            children: [
              CircleAvatar(
                radius: 17,
                backgroundColor: C.yellow,
                child: Text(app.email.isEmpty ? '?' : app.email[0].toUpperCase(), style: display(16, color: C.navy)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      app.email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: body(14, weight: FontWeight.w600),
                    ),
                    Text(app.owner ? 'Owner' : 'Member', style: body(12, color: C.muted)),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Sign out',
                onPressed: () => ai.signOut(),
                icon: Icon(Icons.logout_rounded, size: 18, color: C.muted),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _Nav extends StatelessWidget {
  const _Nav(this.icon, this.label, {this.selected = false, required this.onTap});
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tappable(
    color: selected ? C.surface : Colors.transparent,
    radius: 12,
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Icon(icon, size: 19, color: selected ? C.cobalt : C.muted),
          const SizedBox(width: 12),
          Text(
            label,
            style: body(15, weight: selected ? FontWeight.w600 : FontWeight.w500, color: selected ? C.cobalt : C.body),
          ),
        ],
      ),
    ),
  );
}

/// A recent thread. Hovering swaps its time for a delete button, which asks first.
class _ThreadRow extends StatefulWidget {
  const _ThreadRow(this.chatId, this.title, this.when, {required this.open});
  final String chatId, title, when;
  final bool open;

  @override
  State<_ThreadRow> createState() => _ThreadRowState();
}

class _ThreadRowState extends State<_ThreadRow> {
  bool _hover = false;

  Future<void> _delete() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this thread?'),
        content: Text('"${widget.title}" and everything in it goes for good.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text('Delete', style: TextStyle(color: C.danger))),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final nav = Navigator.of(context);
    await app.deleteThread(widget.chatId);
    if (widget.open) nav.popUntil((r) => r.isFirst); // it was on screen: back to Home
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hover = true),
    onExit: (_) => setState(() => _hover = false),
    child: Tappable(
      radius: 10,
      color: widget.open ? C.surface : Colors.transparent,
      onTap: widget.open ? null : () => openDesktopChat(context, chatId: widget.chatId),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 4, 0),
        child: SizedBox(
          height: 36,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: widget.open ? body(14, weight: FontWeight.w600, color: C.cobalt) : body(14, weight: FontWeight.w500),
                ),
              ),
              const SizedBox(width: 8),
              if (_hover)
                IconButton(
                  tooltip: 'Delete thread',
                  visualDensity: VisualDensity.compact,
                  iconSize: 17,
                  onPressed: _delete,
                  icon: Icon(Icons.delete_outline_rounded, color: C.muted),
                )
              else
                Padding(padding: const EdgeInsets.only(right: 8), child: Text(widget.when, style: body(12, color: C.faint))),
            ],
          ),
        ),
      ),
    ),
  );
}
