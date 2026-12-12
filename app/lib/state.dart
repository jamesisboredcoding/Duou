import 'package:material_ui/material_ui.dart';

import 'ai/api.dart';

enum ThreadStatus { open, wrapped, fading }

/// A topic in "On my mind": one per chat, summed up by Duou.
class MemoryThread {
  MemoryThread(this.chatId, this.title, this.when, this.summary, this.note, this.status);
  final String chatId, title, when, summary, note;
  final ThreadStatus status;

  /// Topics fade a month after they were last touched, unless kept.
  factory MemoryThread.fromJson(Map<String, dynamic> j, {DateTime? now}) {
    now ??= DateTime.now();
    final updated = DateTime.tryParse('${j['updated_at']}')?.toLocal() ?? now;
    final left = 30 - now.difference(updated).inDays;
    final loose = j['loose_end'] is String && (j['loose_end'] as String).isNotEmpty ? j['loose_end'] as String : null;
    final (status, note) = j['kept'] == true
        ? (ThreadStatus.wrapped, 'Kept for good')
        : loose != null && left > 7
            ? (ThreadStatus.open, loose)
            : left <= 7
                ? (ThreadStatus.fading, left <= 1 ? 'Fades tomorrow' : 'Fades in $left days')
                : (ThreadStatus.wrapped, 'Wrapped up');
    return MemoryThread('${j['chat_id']}', '${j['title']}', relativeDay(updated, now), '${j['summary']}', note, status);
  }
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

/// "Today", "Yesterday", "Tuesday" within the week, else "12 Nov".
String relativeDay(DateTime d, DateTime now) {
  final days = DateTime(now.year, now.month, now.day).difference(DateTime(d.year, d.month, d.day)).inDays;
  if (days <= 0) return 'Today';
  if (days == 1) return 'Yesterday';
  if (days < 7) return _days[d.weekday - 1];
  return '${d.day} ${_months[d.month - 1]}';
}

enum Permission { justDoIt, askFirst, never }

const permissionWire = {Permission.justDoIt: 'just_do_it', Permission.askFirst: 'ask_first', Permission.never: 'never'};

/// What Duou knows about you, as the server keeps it. Load after sign-in; every change goes to the server first.
class AppState extends ChangeNotifier {
  List<String> facts = [];
  List<MemoryThread> threads = [];
  Map<String, dynamic> settings = {};
  String email = '';
  bool owner = false, gpt = false, loaded = false;

  Future<void> load() async {
    final (mem, me) = (await ai.memory(), await ai.me());
    facts = [for (final f in (mem['facts'] as List? ?? const [])) '${(f as Map)['text']}'];
    threads = [for (final t in (mem['threads'] as List? ?? const [])) MemoryThread.fromJson(t as Map<String, dynamic>)];
    settings = Map.of(me['settings'] as Map<String, dynamic>? ?? const {});
    email = '${me['email'] ?? ''}';
    owner = me['owner'] == true;
    gpt = me['gpt'] == true;
    loaded = true;
    notifyListeners();
  }

  Map<String, dynamic> get jobs => Map.of(settings['jobs'] as Map<String, dynamic>? ?? const {});
  String get brain => '${settings['brain'] ?? 'claude_api'}';
  String get computer => '${settings['computer'] ?? 'claude'}';
  int get computerSteps => (settings['computer_steps'] as num?)?.toInt() ?? 80;


  bool get learn => settings['learn'] != false;
  bool get sounds => settings['sounds'] != false;
  String get humor => '${settings['humor'] ?? 'light'}';
  String get personality => '${settings['personality'] ?? ''}';
  List<String> get mailBlock => [for (final s in settings['mail_block'] as List? ?? const []) '$s'];
  bool get paused => settings['paused'] == true;
  int get spendingLimit => (settings['spending_limit'] as num?)?.toInt() ?? 50;
  Map<String, Permission> get permissions => {
        for (final MapEntry(:key, :value) in (settings['permissions'] as Map? ?? const {}).entries)
          '$key': permissionWire.entries.firstWhere((e) => e.value == value, orElse: () => permissionWire.entries.elementAt(1)).key,
      };

  /// Saves one or more settings; the screen updates right away and rolls back if the server says no.
  Future<void> set(Map<String, dynamic> patch) async {
    final before = Map.of(settings);
    settings.addAll(patch);
    notifyListeners();
    try {
      settings = Map.of(await ai.saveSettings(patch));
    } on Exception {
      settings = before;
      rethrow;
    } finally {
      notifyListeners();
    }
  }

  Future<void> setPermission(String what, Permission p) =>
      set({'permissions': {...settings['permissions'] as Map? ?? const {}, what: permissionWire[p]}});

  Future<void> forget(String fact) async {
    await ai.forget(fact);
    facts.remove(fact);
    notifyListeners();
  }

  Future<void> remember(String fact) async {
    await ai.remember(fact);
    if (!facts.contains(fact)) facts.insert(0, fact);
    notifyListeners();
  }

  Future<void> keep(MemoryThread t) async {
    await ai.keepThread(t.chatId);
    await load();
  }

  /// Marks a still-open topic done by hand: it moves to Wrapped up and Home stops bringing it up.
  Future<void> done(MemoryThread t) async {
    await ai.doneThread(t.chatId);
    await load();
  }

  /// Deletes the chat behind a topic, with its turns; the Home brief drops it on its next load.
  Future<void> deleteThread(String chatId) async {
    await ai.deleteChat(chatId);
    threads.removeWhere((t) => t.chatId == chatId);
    notifyListeners();
  }

  void clear() {
    facts = [];
    threads = [];
    settings = {};
    email = '';
    loaded = false;
    notifyListeners();
  }
}

final app = AppState();
