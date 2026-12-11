import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

/// Daytime and Nighttime colours; [Looks] picks which. Fixed brand colours stay the same in both.
abstract final class C {
  static bool night = false;
  static Color _(int day, int nite) => Color(night ? nite : day);

  static Color get cobalt => _(0xFF2340F5, 0xFF4C66FF); // buttons, links, your messages
  static Color get panel => _(0xFF2340F5, 0xFF2236C8); // the big blue panels and headers
  static const navy = Color(0xFF0E1A66); // brand navy: text on yellow, dark chips, the mascot's eyes
  static Color get ink => _(0xFF0E1A66, 0xFFECEDF1); // headings and primary text
  static Color get surface => _(0xFFFFFFFF, 0xFF1B1D23); // cards and sheets
  static const yellow = Color(0xFFFFD84D);
  static Color get paleYellow => _(0xFFFFF6CF, 0xFF2A2614);
  static Color get needsChip => _(0xFFFFEFA8, 0xFF3D3413); // yellow status chips
  static const amberDot = Color(0xFFF5B800);
  static Color get amberText => _(0xFF8A6A00, 0xFFFFD84D);
  static Color get mist => _(0xFFEEF0FF, 0xFF262932);
  static Color get bg => _(0xFFF4F5FD, 0xFF111216);
  static Color get muted => _(0xFF5D6699, 0xFFA3A7B3);
  static Color get body => _(0xFF3A4380, 0xFFC4C7D0);
  static const rail = Color(0xFFC7CEFF); // soft text on cobalt
  static Color get faint => _(0xFF8D97C9, 0xFF9196A3);
  static Color get placeholder => _(0xFF7D88C7, 0xFF8A8F9C);
  static Color get track => _(0xFFDCE0F7, 0xFF343844);
  static Color get chevron => _(0xFFA6ADD6, 0xFF6B7080);
  static Color get dome => _(0xFFFFFFFF, 0xFFE8EAF2); // the mascot, a touch dimmer at night
  static Color get danger => _(0xFFD12C3C, 0xFFFF6B78);
  static Color get dangerSoft => _(0xFFFDECEE, 0xFF3A1E24); // behind error text
}

enum Look { auto, day, night }

/// The Daytime / Nighttime choice, kept on this device. Auto follows the clock.
class Looks extends ChangeNotifier {
  static const _store = FlutterSecureStorage();
  Look look = Look.auto;
  TimeOfDay nightFrom = const TimeOfDay(hour: 19, minute: 0), dayFrom = const TimeOfDay(hour: 7, minute: 0);
  Timer? _tick;

  static int _min(TimeOfDay t) => t.hour * 60 + t.minute;
  static String hm(TimeOfDay t) => '${t.hour}:${t.minute.toString().padLeft(2, '0')}';
  static TimeOfDay? _parse(String? s) {
    final p = s?.split(':');
    return p == null || p.length != 2 ? null : TimeOfDay(hour: int.tryParse(p[0]) ?? 0, minute: int.tryParse(p[1]) ?? 0);
  }

  /// Night runs from [nightFrom] to [dayFrom], across midnight when it starts later than it ends.
  bool nightAt(DateTime now) {
    final m = now.hour * 60 + now.minute, from = _min(nightFrom), to = _min(dayFrom);
    return from > to ? (m >= from || m < to) : (m >= from && m < to);
  }

  bool get _night => switch (look) { Look.day => false, Look.night => true, Look.auto => nightAt(DateTime.now()) };

  Future<void> load() async {
    try {
      final all = await _store.readAll();
      look = Look.values.asNameMap()[all['look']] ?? Look.auto;
      nightFrom = _parse(all['look_night_from']) ?? nightFrom;
      dayFrom = _parse(all['look_day_from']) ?? dayFrom;
    } on Exception {
      // No keyring: keep the defaults.
    }
    C.night = _night;
    _tick ??= Timer.periodic(const Duration(seconds: 30), (_) => _apply());
  }

  void set({Look? look, TimeOfDay? nightFrom, TimeOfDay? dayFrom}) {
    this.look = look ?? this.look;
    this.nightFrom = nightFrom ?? this.nightFrom;
    this.dayFrom = dayFrom ?? this.dayFrom;
    _store.write(key: 'look', value: this.look.name).ignore();
    _store.write(key: 'look_night_from', value: '${this.nightFrom.hour}:${this.nightFrom.minute}').ignore();
    _store.write(key: 'look_day_from', value: '${this.dayFrom.hour}:${this.dayFrom.minute}').ignore();
    _apply(force: true);
  }

  void _apply({bool force = false}) {
    final n = _night;
    if (n == C.night && !force) return;
    C.night = n;
    notifyListeners();
  }
}

final looks = Looks();

/// Above the MaterialApp: repaints everything when Daytime and Nighttime swap, const widgets included.
class LookScope extends StatefulWidget {
  const LookScope({super.key, required this.builder});
  final WidgetBuilder builder;

  @override
  State<LookScope> createState() => _LookScopeState();
}

class _LookScopeState extends State<LookScope> {
  void _swap() {
    void rebuild(Element e) => e..markNeedsBuild()..visitChildren(rebuild);
    (context as Element).visitChildren(rebuild);
    setState(() {});
  }

  @override
  void initState() {
    super.initState();
    looks.addListener(_swap);
  }

  @override
  void dispose() {
    looks.removeListener(_swap);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

TextStyle display(double size, {Color? color, double height = 1.22}) => TextStyle(
      fontFamily: 'URWGothic',
      fontWeight: FontWeight.w600,
      fontSize: size,
      color: color ?? C.ink,
      height: height,
      letterSpacing: -size * 0.03,
    );

TextStyle body(double size, {FontWeight weight = FontWeight.w400, Color? color, double height = 1.4}) =>
    TextStyle(fontFamily: 'RedHatText', fontSize: size, fontWeight: weight, color: color ?? C.ink, height: height);

const mono = TextStyle(fontFamily: 'SourceCodePro', fontSize: 11.5, height: 1.5, color: Color(0xFFDCE0FF));

ThemeData duouTheme() => ThemeData(
      useMaterial3: true,
      fontFamily: 'RedHatText',
      scaffoldBackgroundColor: C.bg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: C.cobalt,
        brightness: C.night ? Brightness.dark : Brightness.light,
        primary: C.cobalt,
        surface: C.surface,
        onSurface: C.ink,
      ),
      textSelectionTheme: TextSelectionThemeData(cursorColor: C.cobalt),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: C.navy,
        contentTextStyle: body(15, weight: FontWeight.w600, color: Colors.white),
        actionTextColor: C.yellow,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
      }),
    );

void toast(BuildContext context, String text, {VoidCallback? undo}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(text),
      persist: false,
      duration: const Duration(seconds: 4),
      action: undo == null ? null : SnackBarAction(label: 'Undo', onPressed: undo),
    ));
}
