import 'package:material_ui/material_ui.dart';

import '../ai/api.dart';
import '../components.dart';
import '../mascot.dart';
import '../push.dart';
import '../state.dart';
import '../theme.dart';
import 'chat.dart';
import 'settings.dart';

const _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  HomeData? _home;
  String? _error;
  late final _life = AppLifecycleListener(onResume: _load);

  @override
  void initState() {
    super.initState();
    _life;
    _load();
    WidgetsBinding.instance.addPostFrameCallback((_) => openLaunchNotification());
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final home = await ai.home();
      await app.load();
      if (mounted) {
        setState(() {
          _home = home;
          _error = null;
        });
      }
    } on Exception catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  void _openChat(String chatId) => Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(chatId: chatId)));

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final greet = now.hour < 12 ? 'Morning' : (now.hour < 18 ? 'Afternoon' : 'Evening');
    final text = display(30, color: Colors.white, height: 1.38);
    final pad = MediaQuery.paddingOf(context);
    final h = _home;
    final quiet = h != null && h.open.isEmpty && h.done.isEmpty && h.news.isEmpty;

    final domeH = (MediaQuery.sizeOf(context).height * 0.26).clamp(170.0, 250.0) + pad.bottom;

    return Scaffold(
      backgroundColor: C.cobalt,
      body: Column(children: [
        Padding(
          padding: EdgeInsets.fromLTRB(24, pad.top + 12, 24, 0),
          child: SizedBox(
            height: 40,
            child: Row(children: [
              GestureDetector(
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())).then((_) => _load()),
                child: Text('duou', style: display(28, color: Colors.white)),
              ),
              const Spacer(),
              if (h != null && h.done.isNotEmpty)
                Tappable(
                  color: Colors.white.withValues(alpha: 0.14),
                  radius: 16,
                  onTap: () => _whileAway(context, h),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    child: Row(children: [
                      const Icon(Icons.check_rounded, size: 16, color: C.yellow),
                      const SizedBox(width: 6),
                      Text('${h.done.length} done while you were away',
                          style: body(14, weight: FontWeight.w600, color: Colors.white)),
                    ]),
                  ),
                ),
            ]),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 22, 24, 28),
              children: [
                Text('${_days[now.weekday - 1]}, ${now.day} ${_months[now.month - 1]}',
                    style: body(15, weight: FontWeight.w500, color: const Color(0xFFA9B4FF))),
                const SizedBox(height: 12),
                Text(
                  _error != null
                      ? '$greet. I can\'t reach my server right now.'
                      : h == null
                          ? '$greet.'
                          : quiet
                              ? '$greet. Nothing is waiting on you.'
                              : '$greet. Here\'s where things stand.',
                  style: text,
                ),
                if (_error case final e?) ...[
                  const SizedBox(height: 8),
                  Text(e, style: body(15, color: C.rail)),
                ],
                for (final t in h?.open ?? const <({String chatId, String title, String looseEnd})>[]) ...[
                  const SizedBox(height: 18),
                  Text.rich(TextSpan(style: text, children: [
                    TextSpan(text: '${t.title}: ${t.looseEnd.replaceFirst(RegExp(r'\.$'), '')}. '),
                    _chip(_InlineChip('pick it up', onTap: () => _openChat(t.chatId))),
                  ])),
                ],
                if (h != null && h.news.isNotEmpty) ...[
                  const SizedBox(height: 30),
                  Text('From your feeds', style: body(15, weight: FontWeight.w500, color: const Color(0xFFA9B4FF))),
                  const SizedBox(height: 10),
                  for (final n in h.news) _NewsTile(n),
                ],
              ],
            ),
          ),
        ),
        SizedBox(
          height: domeH,
          child: GestureDetector(
            onTap: () => openChat(context).then((_) => _load()),
            onVerticalDragEnd: (d) => (d.primaryVelocity ?? 0) < -200 ? openChat(context).then((_) => _load()) : null,
            child: Stack(children: [
              const Positioned.fill(child: Hero(tag: 'dome', child: Mascot())),
              Positioned(
                left: 0,
                right: 0,
                bottom: domeH * 0.2 + pad.bottom * 0.6,
                child: Text('Ask me to handle something',
                    textAlign: TextAlign.center, style: body(15, weight: FontWeight.w500, color: C.placeholder)),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  WidgetSpan _chip(Widget w) => WidgetSpan(alignment: PlaceholderAlignment.middle, child: w);

  void _whileAway(BuildContext context, HomeData h) => showModalBottomSheet(
        context: context,
        backgroundColor: Colors.white,
        showDragHandle: true,
        builder: (sheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.fromLTRB(8, 0, 8, 8), child: Text('Done while you were away', style: display(24))),
              for (final d in h.done)
                RowTile(
                  icon: Icons.check_circle_outline_rounded,
                  title: d.done,
                  subtitle: d.headline,
                  trailing: chevron,
                  onTap: () {
                    Navigator.pop(sheet);
                    _openChat(d.chatId);
                  },
                ),
            ]),
          ),
        ),
      );
}

class _InlineChip extends StatelessWidget {
  const _InlineChip(this.text, {this.onTap});
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Tappable(
          color: C.yellow,
          radius: 20,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Text(text, style: display(28, height: 1.2)),
          ),
        ),
      );
}

class _NewsTile extends StatelessWidget {
  const _NewsTile(this.item);
  final NewsItem item;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Tappable(
          color: Colors.white.withValues(alpha: 0.12),
          radius: 18,
          onTap: () => openChat(context, prompt: 'Tell me more about this: ${item.title} (${item.link})'),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(item.title, style: body(16, weight: FontWeight.w600, color: Colors.white, height: 1.3)),
              const SizedBox(height: 5),
              Text('${item.source}. ${item.reason}', style: body(13, color: const Color(0xFFC7CEFF))),
            ]),
          ),
        ),
      );
}
