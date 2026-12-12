import 'package:material_ui/material_ui.dart';

import '../components.dart';
import '../desktop/sidebar.dart';
import '../state.dart';
import '../theme.dart';
import 'chat.dart';
import 'header.dart';

/// Mid-term memory: past chats summed up into threads that fade unless kept.
class MemoryScreen extends StatefulWidget {
  const MemoryScreen({super.key, this.embedded = false});

  /// Inside the PC app's window, beside its sidebar: no back bar.
  final bool embedded;

  @override
  State<MemoryScreen> createState() => _MemoryScreenState();
}

class _MemoryScreenState extends State<MemoryScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) => Scaffold(
        body: ListenableBuilder(
          listenable: app,
          builder: (context, _) {
            final q = _q.toLowerCase();
            final shown = app.threads.where((t) => '${t.title} ${t.summary}'.toLowerCase().contains(q));
            Iterable<MemoryThread> by(ThreadStatus s) => shown.where((t) => t.status == s);
            final w = MediaQuery.sizeOf(context).width;
            final side = w > 768 ? (w - 720) / 2 : 18.0; // the header's centred column on a wide window
            return Column(children: [
              if (!widget.embedded) const NavBar(),
              Expanded(child: ListView(padding: EdgeInsets.zero, children: [
              BlueHeader(
                title: 'On my mind',
                sub: 'What we\'ve talked about lately. I keep each topic for a month, or for good if you ask.',
                bottom: Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(24)),
                  child: Row(children: [
                    const Icon(Icons.search_rounded, color: Colors.white, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        onChanged: (v) => setState(() => _q = v),
                        cursorColor: Colors.white,
                        style: body(15, weight: FontWeight.w500, color: Colors.white),
                        decoration: InputDecoration(
                          isCollapsed: true,
                          border: InputBorder.none,
                          hintText: 'Search what we talked about',
                          hintStyle: body(15, weight: FontWeight.w500, color: C.rail),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(side, 0, side, 40 + MediaQuery.paddingOf(context).bottom),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final (status, title) in [
                    (ThreadStatus.open, 'Still open'),
                    (ThreadStatus.wrapped, 'Wrapped up'),
                    (ThreadStatus.fading, 'Fading'),
                  ])
                    if (by(status).isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 24, 4, 12),
                        child: Text(title, style: display(22)),
                      ),
                      for (final t in by(status))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: ThreadCard(
                            t,
                            onKeep: () => app.keep(t).then(
                                  (_) => context.mounted ? toast(context, 'Keeping "${t.title}" for good') : null,
                                  onError: (Object e) => context.mounted ? toast(context, '$e') : null,
                                ),
                            onDone: () => app.done(t).then(
                                  (_) => context.mounted ? toast(context, 'Marked "${t.title}" done') : null,
                                  onError: (Object e) => context.mounted ? toast(context, '$e') : null,
                                ),
                            onTap: () => widget.embedded
                                ? openDesktopChat(context, chatId: t.chatId)
                                : Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(chatId: t.chatId))),
                            onLongPress: () => confirmDeleteThread(context, t.chatId, t.title),
                          ),
                        ),
                    ],
                  if (shown.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 32),
                      child: Text(q.isEmpty ? 'Nothing yet. Every chat leaves a topic here.' : 'Nothing like that.', style: body(15, color: C.muted)),
                    ),
                  const SizedBox(height: 12),
                  SectionCard(children: [
                    RowTile(
                      icon: Icons.auto_awesome_rounded,
                      title: 'What I remember for good',
                      subtitle: '${app.facts.length} facts, like ${app.facts.isEmpty ? 'nothing yet' : app.facts.first}',
                      trailing: chevron,
                      onTap: () => showFacts(context),
                    ),
                  ]),
                ]),
              ),
            ])),
            ]);
          },
        ),
      );
}

/// Long-press on a topic: deletes its chat, and with it what the Home brief says about it.
Future<void> confirmDeleteThread(BuildContext context, String chatId, String title) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Delete this thread?'),
      content: Text('"$title" and its chat go for good, and I stop bringing it up on Home.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep it')),
        TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
      ],
    ),
  );
  if (ok != true) return;
  try {
    await app.deleteThread(chatId);
    if (context.mounted) toast(context, 'Deleted "$title"');
  } on Exception catch (e) {
    if (context.mounted) toast(context, '$e');
  }
}

void showFacts(BuildContext context) => showModalBottomSheet(
      context: context,
      backgroundColor: C.surface,
      showDragHandle: true,
      builder: (_) => ListenableBuilder(
        listenable: app,
        builder: (context, _) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('For good', style: display(24)),
              const SizedBox(height: 4),
              Text('Tap one to forget it.', style: body(14, color: C.muted)),
              const SizedBox(height: 16),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final f in app.facts) FactChip(f, onTap: () => forgetFact(context, f)),
              ]),
            ]),
          ),
        ),
      ),
    );

Future<void> forgetFact(BuildContext context, String f) async {
  try {
    await app.forget(f);
    if (context.mounted) toast(context, 'Forgot "$f"', undo: () => app.remember(f));
  } on Exception catch (e) {
    if (context.mounted) toast(context, '$e');
  }
}
