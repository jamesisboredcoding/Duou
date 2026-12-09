import 'package:material_ui/material_ui.dart';

import '../ai/api.dart';
import '../ai/blocks.dart';
import '../components.dart';
import '../state.dart';
import '../theme.dart';
import 'secrets.dart';

/// Settings → Email: the connected accounts, and the senders whose mail Duou ignores.
class EmailSection extends StatefulWidget {
  const EmailSection({super.key});

  @override
  State<EmailSection> createState() => _EmailSectionState();
}

class _EmailSectionState extends State<EmailSection> {
  late Future<List<Map<String, dynamic>>> _list = ai.mailAccounts();

  void _reload() => setState(() => _list = ai.mailAccounts());

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SectionTitle('Email', sub: 'I check for new mail every 5 minutes and only tell you about what needs you.'),
      SectionCard(
        children: [
          FutureBuilder(
            future: _list,
            builder: (context, snap) {
              if (snap.hasError) {
                return RowTile(icon: Icons.error_outline_rounded, title: 'Couldn\'t load your accounts', subtitle: '${snap.error}');
              }
              if (snap.data == null) return const RowTile(icon: Icons.hourglass_empty_rounded, title: 'Loading…');
              return Column(
                children: [
                  for (final a in snap.data!)
                    RowTile(
                      onTap: () => _edit('${a['label']}', '${a['address']}'),
                      icon: Icons.mail_outline_rounded,
                      title: '${a['label']}',
                      subtitle: a['last_error'] != null ? 'Can\'t check it: ${a['last_error']}' : '${a['address']}',
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline_rounded, color: C.muted),
                        onPressed: () => _delete('${a['label']}'),
                      ),
                    ),
                ],
              );
            },
          ),
          RowTile(title: 'Add an email account', titleColor: C.cobalt, onTap: _add),
          RowTile(
            title: 'Muted senders',
            subtitle: app.mailBlock.isEmpty ? 'Newsletters are skipped already; add anyone else here' : '${app.mailBlock.length} muted',
            trailing: chevron,
            onTap: _muted,
          ),
        ],
      ),
    ],
  );

  Future<void> _add() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (_) => FieldsSheet(
        title: 'Add an email account',
        note:
            'Use an app password, not your normal one. For Gmail, turn on 2-step verification, then make one at '
            'myaccount.google.com/apppasswords. The servers are only needed for providers other than Gmail, iCloud and Yahoo.',
        fields: const [
          ('label', 'Name it, like Personal or School', false),
          ('address', 'Email address', false),
          ('password', 'App password', true),
          ('imap_host', 'IMAP server (optional)', false),
          ('smtp_host', 'SMTP server (optional)', false),
        ],
        onSave: (v) => ai.addMail(v),
      ),
    );
    if (saved == true) _reload();
  }

  /// Fields left empty keep their current value, the app password included.
  Future<void> _edit(String label, String address) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (_) => FieldsSheet(
        title: 'Change $label',
        note: 'Fill in only what changed. Anything left empty stays as it is. I\'ll sign in again to check it.',
        fields: [
          ('address', address, false),
          ('password', 'New app password', true),
          ('imap_host', 'IMAP server', false),
          ('smtp_host', 'SMTP server', false),
        ],
        onSave: (v) => ai.addMail({'label': label, ...v}),
      ),
    );
    if (saved == true) _reload();
  }

  Future<void> _delete(String label) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white,
        title: Text('Disconnect $label?', style: display(22)),
        content: Text('I\'ll stop checking it, and forget its app password.', style: body(15, color: C.body)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep it')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(
              'Disconnect',
              style: body(15, weight: FontWeight.w700, color: C.danger),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ai.deleteMail(label);
      _reload();
    } on Exception catch (e) {
      if (mounted) toast(context, '$e');
    }
  }

  Future<void> _muted() async {
    final c = TextEditingController(text: app.mailBlock.join('\n'));
    final save = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (s) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.viewInsetsOf(s).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Muted senders', style: display(22)),
            const SizedBox(height: 6),
            Text(
              'One address or domain per line, like news@shop.com or shop.com. Their mail never reaches a model, '
              'unless the subject sounds critical, like a failed payment or a security alert.',
              style: body(14, color: C.muted),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: c,
              autofocus: true,
              minLines: 5,
              maxLines: 10,
              autocorrect: false,
              style: body(15, weight: FontWeight.w500),
              decoration: InputDecoration(
                filled: true,
                fillColor: C.bg,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 18),
            DButton('Save', kind: ActionKind.needsYou, expand: true, onTap: () => Navigator.pop(s, true)),
          ],
        ),
      ),
    );
    if (save == true) {
      await app.set({'mail_block': c.text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList()});
      if (mounted) setState(() {});
    }
    c.dispose();
  }
}
