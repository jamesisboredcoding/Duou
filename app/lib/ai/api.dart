import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:geolocator/geolocator.dart';

import 'blocks.dart';

/// What happens during one turn, from the server or the fake brain.
sealed class AiEvent {
  const AiEvent();
}

class ChatStarted extends AiEvent {
  const ChatStarted(this.chatId, this.where);
  final String? chatId;

  /// pc, cloud or fake.
  final String where;
}

class StepEvent extends AiEvent {
  const StepEvent(this.label, {this.code});
  final String label;
  final String? code;
}

class ApprovalEvent extends AiEvent {
  const ApprovalEvent(this.id, this.title, this.detail, {this.chatId = ''});
  final String id, title, detail;

  /// Set when it comes from Home rather than the chat it belongs to.
  final String chatId;
}

/// Something Duou wants done on this phone (open an app, set an alarm…); see phone.dart.
class PhoneEvent extends AiEvent {
  const PhoneEvent(this.id, this.args);
  final String id;
  final Map<String, dynamic> args;
}

class AnswerEvent extends AiEvent {
  const AnswerEvent(this.answer);
  final Answer answer;
}

class ErrorEvent extends AiEvent {
  const ErrorEvent(this.message);
  final String message;
}

/// A photo or file picked for the next message.
class Picked {
  const Picked(this.name, this.meta, this.mime, this.bytes, {this.photo = false});
  final String name, meta, mime;
  final Uint8List bytes;
  final bool photo;
}

class ApiError implements Exception {
  const ApiError(this.message);
  final String message;
  @override
  String toString() => message;
}

typedef NewsItem = ({String title, String link, String source, String topic, String reason});
/// A sentence of the Home brief, with an optional thing Duou offers to do.
typedef Sentence = ({String text, ({String label, String prompt, String? chatId})? chip});
typedef HomeData = ({
  List<ApprovalEvent> approvals,
  List<Sentence> brief,
  List<({String chatId, String done, String headline})> done,
  List<NewsItem> news,
});
typedef PastTurn = ({String prompt, Answer? answer, List<String> steps});

/// Talks to the Duou server. Swap the global [ai] for a fake in tests.
class DuouApi {
  static const base = String.fromEnvironment('DUOU_API', defaultValue: 'http://127.0.0.1:8787');
  final _http = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  final _store = const FlutterSecureStorage();
  String? _token;

  /// Flips to false when the server stops accepting this phone's sign-in.
  final signedIn = ValueNotifier(false);

  /// Flips to false after 3 calls in a row can't reach the server; the unreachable screen flips it back.
  final reachable = ValueNotifier(true);
  int _fails = 0;

  void _failed() {
    if (++_fails >= 3) reachable.value = false;
  }

  Future<bool> health() async {
    try {
      final res = await _send('GET', '/health').timeout(const Duration(seconds: 4));
      await res.drain<void>();
      if (res.statusCode == 200) _fails = 0;
      return res.statusCode == 200;
    } on Exception {
      return false;
    }
  }

  // Cloudflare answers these when the tunnel is up but the server behind it isn't.
  static bool _down(int status) => status == 502 || status == 503 || status == 504 || status == 530;

  /// Reads a saved sign-in from the phone's keystore.
  Future<bool> restore() async {
    _token = await _store.read(key: 'token');
    return signedIn.value = _token != null;
  }

  Future<void> signIn(String email, String password, {bool create = false}) async {
    final r = await _call('POST', create ? '/auth/signup' : '/auth/login', {'email': email.trim(), 'password': password});
    _token = '${r['token']}';
    await _store.write(key: 'token', value: _token);
    signedIn.value = true;
  }

  /// This phone's push token, so signing out also stops that account's notifications here.
  String? device;

  Future<void> registerDevice(String token) => _call('POST', '/device', {'token': device = token});

  Future<void> signOut() async {
    try {
      await _call('POST', '/auth/logout', {'device': device});
    } on Exception {
      // Signing out locally is what matters.
    }
    await _forget();
  }

  Future<void> _forget() async {
    _token = null;
    await _store.delete(key: 'token');
    signedIn.value = false;
  }

  Future<HttpClientResponse> _send(String method, String path, [Object? body]) async {
    final req = await _http.openUrl(method, Uri.parse('$base$path'));
    req.headers.contentType = ContentType.json;
    if (_token != null) req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $_token');
    if (body != null) req.add(utf8.encode(jsonEncode(body)));
    return req.close();
  }

  /// JSON in, JSON out. Throws [ApiError] with a message fit for the screen.
  Future<Map<String, dynamic>> _call(String method, String path, [Object? body]) async {
    final HttpClientResponse res;
    try {
      res = await _send(method, path, body);
    } on IOException {
      _failed();
      throw const ApiError('Can\'t reach the Duou server. Is it running?');
    }
    if (_down(res.statusCode)) {
      _failed();
      throw const ApiError('Can\'t reach the Duou server. Is it running?');
    }
    _fails = 0;
    final text = await res.transform(utf8.decoder).join();
    final json = text.isEmpty ? <String, dynamic>{} : jsonDecode(text);
    if (res.statusCode == 401 && _token != null) await _forget();
    if (res.statusCode >= 400) throw ApiError(json is Map && json['error'] is String ? json['error'] as String : 'Server said ${res.statusCode}');
    return json as Map<String, dynamic>;
  }

  Stream<AiEvent> chat(String message, {String? chatId, List<Picked> attachments = const []}) async* {
    final HttpClientResponse res;
    try {
      res = await _send('POST', '/chat', {
        'chat_id': chatId,
        'message': message,
        'attachments': [for (final a in attachments) {'name': a.name, 'media_type': a.mime, 'data': base64Encode(a.bytes)}],
        'context': await _context(),
      });
    } on IOException {
      _failed();
      yield const ErrorEvent('Can\'t reach the Duou server. Is it running?');
      return;
    }
    if (_down(res.statusCode)) {
      _failed();
      yield const ErrorEvent('Can\'t reach the Duou server. Is it running?');
      return;
    }
    _fails = 0;
    if (res.statusCode != 200) {
      final body = await res.transform(utf8.decoder).join();
      if (res.statusCode == 401) await _forget();
      final msg = (jsonDecode(body.isEmpty ? '{}' : body) as Map)['error'];
      yield ErrorEvent(msg is String ? msg : 'Server said ${res.statusCode}');
      return;
    }
    await for (final line in res.transform(utf8.decoder).transform(const LineSplitter())) {
      if (!line.startsWith('data: ')) continue;
      final e = parseEvent(jsonDecode(line.substring(6)) as Map<String, dynamic>);
      if (e != null) yield e;
    }
  }

  /// The owner's Claude subscription limits: session and week, each {percent, resets} or null.
  /// What this Duou spent on models in the last 30 days, in US cents by brain. Owner only.
  Future<Map<String, dynamic>> spend() => _call('GET', '/spend');
  Future<Map<String, dynamic>> usage() => _call('GET', '/usage');
  Future<Map<String, dynamic>> me() => _call('GET', '/me');
  Future<Map<String, dynamic>> memory() => _call('GET', '/memory');
  Future<Map<String, dynamic>> saveSettings(Map<String, dynamic> patch) => _call('PUT', '/settings', patch);
  Future<void> forget(String fact) => _call('DELETE', '/facts', {'text': fact});
  Future<void> remember(String fact) => _call('POST', '/facts', {'text': fact});
  Future<List<Map<String, dynamic>>> secrets() async =>
      [for (final s in (await _call('GET', '/secrets'))['secrets'] as List) s as Map<String, dynamic>];
  Future<void> saveSecret(String kind, String label, Map<String, String> fields, {bool merge = false}) =>
      _call('PUT', '/secrets', {'kind': kind, 'label': label, 'fields': fields, 'merge': merge});
  Future<void> deleteSecret(String kind, String label) => _call('DELETE', '/secrets', {'kind': kind, 'label': label});
  Future<List<Map<String, dynamic>>> mailAccounts() async =>
      [for (final a in (await _call('GET', '/mail'))['accounts'] as List) a as Map<String, dynamic>];
  Future<void> addMail(Map<String, Object> account) => _call('POST', '/mail', account);
  Future<void> deleteMail(String label) => _call('DELETE', '/mail', {'label': label});
  Future<void> deleteChat(String chatId) => _call('DELETE', '/chats/$chatId');
  Future<void> keepThread(String chatId) => _call('PATCH', '/threads', {'chat_id': chatId, 'kept': true});
  Future<String> export() async => const JsonEncoder.withIndent('  ').convert(await _call('GET', '/export'));
  Future<void> deleteAccount() async {
    await _call('DELETE', '/account');
    await _forget();
  }

  /// Unanswered after a few minutes, the server counts it as a no.
  /// Ends a chat's running turn on the server, like when the chat is closed mid-task.
  Future<void> stopChat(String chatId) => _call('POST', '/chat/stop', {'chat_id': chatId});

  Future<void> approve(String chatId, String id, bool allow) => _call('POST', '/approve', {'chat_id': chatId, 'id': id, 'allow': allow});

  /// Tells the server what came of a [PhoneEvent].
  Future<void> phoneResult(String chatId, String id, bool ok, String text) =>
      _call('POST', '/phone', {'chat_id': chatId, 'id': id, 'ok': ok, 'text': text});


  Future<List<PastTurn>> history(String chatId) async {
    final r = await _call('GET', '/chats/$chatId');
    return [
      for (final t in (r['turns'] as List).cast<Map<String, dynamic>>())
        (
          prompt: _s(t['prompt']),
          answer: t['answer'] is Map<String, dynamic> ? answerFromJson(t['answer'] as Map<String, dynamic>) : null,
          steps: [for (final s in (t['steps'] as List? ?? const [])) '$s'],
        ),
    ];
  }

  Future<HomeData> home() async {
    final r = await _call('GET', '/home');
    List<Map<String, dynamic>> list(String k) => (r[k] as List? ?? const []).cast<Map<String, dynamic>>();
    return (
      approvals: [for (final a in list('approvals')) ApprovalEvent(_s(a['id']), _s(a['title']), _s(a['detail']), chatId: _s(a['chat_id']))],
      brief: [
        for (final s in list('brief'))
          (
            text: _s(s['text']),
            chip: s['chip'] is Map<String, dynamic>
                ? (label: _s(s['chip']['label']), prompt: _s(s['chip']['prompt']), chatId: _o(s['chip']['chat_id']))
                : null,
          ),
      ],
      done: [for (final t in list('done')) (chatId: _s(t['chat_id']), done: _s(t['done']), headline: _s(t['headline']))],
      news: [for (final m in list('news')) _news(m)],
    );
  }

  static NewsItem _news(Map<String, dynamic> m) =>
      (title: _s(m['title']), link: _s(m['link']), source: _s(m['source']), topic: _s(m['topic']), reason: _s(m['reason']));

  Future<Map<String, Object?>> _context() async {
    final now = DateTime.now(), off = now.timeZoneOffset;
    final sign = off.isNegative ? '-' : '+';
    final hh = off.inHours.abs().toString().padLeft(2, '0'), mm = (off.inMinutes.abs() % 60).toString().padLeft(2, '0');
    final pos = await _where();
    return {
      'now': '${now.toIso8601String().split('.').first}$sign$hh:$mm',
      'timezone': now.timeZoneName,
      if (pos != null) 'location': {'lat': pos.latitude, 'lon': pos.longitude, 'accuracy_m': pos.accuracy.round()},
    };
  }

  Position? _pos;
  DateTime? _posAt;

  /// The phone's position, at most 10 minutes old. Null if location is off or refused; asks once.
  Future<Position?> _where() async {
    if (_pos != null && DateTime.now().difference(_posAt!) < const Duration(minutes: 10)) return _pos;
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return null;
      Position? p;
      try {
        p = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 4)));
      } on Exception {
        p = await Geolocator.getLastKnownPosition(); // timed out indoors, or location services off
      }
      if (p != null) {
        _pos = p;
        _posAt = DateTime.now();
      }
      return _pos;
    } on Exception {
      return _pos;
    }
  }
}

DuouApi ai = DuouApi();

String _s(Object? v) => v is String ? v : (v?.toString() ?? '');
String? _o(Object? v) => v is String && v.isNotEmpty ? v : null;

AiEvent? parseEvent(Map<String, dynamic> m) => switch (m['type']) {
      'chat' => ChatStarted(_o(m['chat_id']), _s(m['where'])),
      'step' => StepEvent(_s(m['label']), code: _o(m['code'])),
      'approval' => ApprovalEvent(_s(m['id']), _s(m['title']), _s(m['detail'])),
      'phone' => PhoneEvent(_s(m['id']), m),
      'answer' => AnswerEvent(answerFromJson(m)),
      'error' => ErrorEvent(_s(m['message'])),
      _ => null,
    };

Answer answerFromJson(Map<String, dynamic> m) {
  final thread = m['thread'];
  return Answer(
    done: _o(m['done']) ?? 'Done',
    headline: _s(m['headline']),
    mood: Mood.values.asNameMap()[m['mood']] ?? (_s(m['headline']).trim().endsWith('?') ? Mood.question : Mood.neutral),
    recall: _o(m['recall']),
    blocks: [
      if (m['blocks'] case final List bs)
        for (final b in bs.whereType<Map<String, dynamic>>()) ?blockFromJson(b),
    ],
    thread: thread is Map<String, dynamic> && _o(thread['title']) != null
        ? (_s(thread['title']), _s(thread['summary']), _o(thread['loose_end']))
        : null,
  );
}

Block? blockFromJson(Map<String, dynamic> j) {
  List<Map<String, dynamic>> list(Object? v) => v is List ? v.whereType<Map<String, dynamic>>().toList() : const [];
  return switch (j['type']) {
    'text' => TextBlock(_s(j['text'])),
    'steps' => StepsBlock([
        for (final x in list(j['steps']))
          StepData(_s(x['time']), _s(x['title']),
              detail: _o(x['detail']), kind: StepKind.values.asNameMap()[x['kind']] ?? StepKind.stop, line: _o(x['line'])),
      ]),
    'rows' => RowsBlock([
        for (final x in list(j['rows']))
          RowData(RowIcon.values.asNameMap()[x['icon']] ?? RowIcon.star, _s(x['title']), _s(x['subtitle']),
              value: _o(x['value']), button: _o(x['button'])),
      ]),
    'table' => TableBlock(_s(j['title']), [
        for (final x in list(j['rows']))
          GradeRow(_s(x['label']), _s(x['values']), _s(x['total']), isNew: x['highlight'] == true),
      ]),
    'stat' => StatBlock(_s(j['label']), _s(j['value']), _s(j['note'])),
    'reminder' => ReminderBlock(_s(j['month']), _s(j['day']), _s(j['title']), _s(j['subtitle'])),
    'actions' => ActionsBlock([
        for (final x in list(j['actions']))
          ActionData(_s(x['label']),
              kind: switch (x['kind']) {
                'primary' => ActionKind.primary,
                'needs_you' => ActionKind.needsYou,
                _ => ActionKind.secondary,
              },
              send: _o(x['send'])),
      ]),
    'learned' => _o(j['fact']) == null ? null : LearnedBlock(_s(j['fact'])),
    'sources' => SourcesBlock([
        for (final x in list(j['sources']))
          if (_o(x['name']) case final name?) (name[0].toUpperCase(), name, _s(x['meta'])),
      ]),
    _ => null,
  };
}
