import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../ai/api.dart';
import '../components.dart';
import '../mascot.dart';
import '../state.dart';
import '../theme.dart';
import 'header.dart';
import 'memory.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  /// Saves a change; the server can say no (then it snaps back and says why).
  static Future<void> _save(BuildContext context, Future<void> Function() change) async {
    try {
      await change();
    } on Exception catch (e) {
      if (context.mounted) toast(context, '$e');
    }
  }

  static String _hm(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  static TimeOfDay _parse(String? s, TimeOfDay fallback) {
    final p = s?.split(':');
    return p == null || p.length != 2 ? fallback : TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1]));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final s = app.settings;
          final brief = s['morning_brief'] as String?;
          final (quietFrom, quietTo) = (s['quiet_from'] as String?, s['quiet_to'] as String?);
          return Column(children: [
            const NavBar(),
            Expanded(
              child: ListView(padding: EdgeInsets.zero, children: [
                const BlueHeader(
                  title: 'Settings',
                  sub: 'What I remember, what I\'m allowed to do, and when I speak up.',
                  peek: Mascot(eyeScale: 0.55, shadow: false),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const SectionTitle('Account'),
                    SectionCard(children: [
                      RowTile(icon: Icons.person_outline_rounded, title: app.email, subtitle: app.owner ? 'Owner of this Duou' : 'Member'),
                      if (app.owner)
                        RowTile(
                          icon: Icons.desktop_windows_outlined,
                          title: 'Your PC',
                          subtitle: app.pcOnline
                              ? 'Connected. New chats run there.'
                              : 'Not connected. Run "npm run pc" on it to let me use it.',
                        ),
                      RowTile(title: 'Sign out', titleColor: C.cobalt, onTap: () => ai.signOut()),
                    ]),
                    const SectionTitle('Permissions', sub: 'What I do on my own, and what waits for your OK.'),
                    SectionCard(children: [
                      for (final e in app.permissions.entries)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(e.key, style: body(16, weight: FontWeight.w600)),
                            const SizedBox(height: 8),
                            PermissionChoice(value: e.value, onChanged: (p) => _save(context, () => app.setPermission(e.key, p))),
                          ]),
                        ),
                      RowTile(
                        title: 'Spending limit',
                        subtitle: 'Even when I\'m allowed, I\'ll ask above this.',
                        trailing: Container(
                          decoration: BoxDecoration(color: C.bg, borderRadius: BorderRadius.circular(18)),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: 'Lower',
                              icon: const Icon(Icons.remove_rounded, size: 18, color: C.navy),
                              onPressed: () => _save(context, () => app.set({'spending_limit': (app.spendingLimit - 10).clamp(0, 1000)})),
                            ),
                            Text('€${app.spendingLimit}', style: body(15, weight: FontWeight.w700)),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: 'Raise',
                              icon: const Icon(Icons.add_rounded, size: 18, color: C.navy),
                              onPressed: () => _save(context, () => app.set({'spending_limit': (app.spendingLimit + 10).clamp(0, 1000)})),
                            ),
                          ]),
                        ),
                      ),
                    ]),
                    const SectionTitle('Memory', sub: 'Things I\'ve picked up. Tap one to forget it.'),
                    SectionCard(children: [
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: app.facts.isEmpty
                            ? Text('Nothing yet. Tell me things worth remembering, like who\'s vegan.', style: body(15, color: C.muted))
                            : Wrap(spacing: 8, runSpacing: 8, children: [
                                for (final f in app.facts.take(5)) FactChip(f, onTap: () => forgetFact(context, f)),
                                if (app.facts.length > 5) SuggestionChip('See all ${app.facts.length}', onTap: () => showFacts(context)),
                              ]),
                      ),
                      RowTile(
                        title: 'On my mind',
                        subtitle: '${app.threads.length} recent topics, kept about a month',
                        trailing: chevron,
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MemoryScreen())),
                      ),
                      RowTile(
                        title: 'Learn from my messages',
                        subtitle: 'Off means I only remember what you tell me to',
                        trailing: DSwitch(value: app.learn, onChanged: (v) => _save(context, () => app.set({'learn': v}))),
                      ),
                    ]),
                    const SectionTitle('When I speak up'),
                    SectionCard(children: [
                      RowTile(
                        title: 'Morning brief',
                        subtitle: 'What\'s still open and new on your feeds',
                        trailing: valueText(brief ?? 'Off'),
                        onTap: () async {
                          final t = await showTimePicker(
                            context: context,
                            initialTime: _parse(brief, const TimeOfDay(hour: 7, minute: 30)),
                            helpText: 'Brief me at',
                            cancelText: brief == null ? 'Cancel' : 'Turn off',
                          );
                          if (!context.mounted) return;
                          if (t == null && brief == null) return;
                          await _save(context, () => app.set({'morning_brief': t == null ? null : _hm(t)}));
                        },
                      ),
                      RowTile(
                        title: 'Quiet hours',
                        subtitle: 'Only reminders and requests for your OK come through',
                        trailing: valueText(quietFrom == null || quietTo == null ? 'Off' : '$quietFrom to $quietTo'),
                        onTap: () async {
                          final from = await showTimePicker(
                              context: context, initialTime: _parse(quietFrom, const TimeOfDay(hour: 22, minute: 0)), helpText: 'Quiet from');
                          if (from == null || !context.mounted) return;
                          final to = await showTimePicker(
                              context: context, initialTime: _parse(quietTo, const TimeOfDay(hour: 7, minute: 0)), helpText: 'Until');
                          if (to == null || !context.mounted) return;
                          await _save(context, () => app.set({'quiet_from': _hm(from), 'quiet_to': _hm(to)}));
                        },
                      ),
                    ]),
                    const SectionTitle('Privacy and data'),
                    SectionCard(children: [
                      RowTile(
                        title: 'Pause Duou',
                        subtitle: 'No notifications except reminders and requests for your OK',
                        trailing: DSwitch(value: app.paused, onChanged: (v) => _save(context, () => app.set({'paused': v}))),
                      ),
                      RowTile(
                        title: 'Download everything I know',
                        titleColor: C.cobalt,
                        onTap: () => _save(context, () async {
                          final json = await ai.export();
                          await SharePlus.instance.share(ShareParams(
                            files: [XFile.fromData(utf8.encode(json), mimeType: 'application/json', name: 'duou-export.json')],
                            fileNameOverrides: const ['duou-export.json'],
                          ));
                        }),
                      ),
                      RowTile(title: 'Delete my account', titleColor: C.danger, onTap: () => _confirmDelete(context)),
                    ]),
                    const SizedBox(height: 28),
                    Text('Duou 0.2', textAlign: TextAlign.center, style: body(13, color: C.faint)),
                  ]),
                ),
              ]),
            ),
          ]);
        },
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white,
        title: Text('Delete your account?', style: display(22)),
        content: Text(
            'I\'ll forget every fact, topic, chat and reminder, and sign you out. This can\'t be undone. '
            'The raw chat sessions stay in the Claude Console until this Duou\'s owner deletes them there.',
            style: body(15, color: C.body)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep it')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text('Delete', style: body(15, weight: FontWeight.w700, color: C.danger)),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) await _save(context, ai.deleteAccount);
  }
}
