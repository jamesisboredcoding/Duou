import 'package:material_ui/material_ui.dart';

abstract final class C {
  static const cobalt = Color(0xFF2340F5);
  static const navy = Color(0xFF0E1A66);
  static const yellow = Color(0xFFFFD84D);
  static const paleYellow = Color(0xFFFFF6CF);
  static const amberDot = Color(0xFFF5B800);
  static const amberText = Color(0xFF8A6A00);
  static const mist = Color(0xFFEEF0FF);
  static const bg = Color(0xFFF4F5FD);
  static const muted = Color(0xFF5D6699);
  static const body = Color(0xFF3A4380);
  static const rail = Color(0xFFC7CEFF);
  static const faint = Color(0xFF8D97C9);
  static const placeholder = Color(0xFF7D88C7);
  static const track = Color(0xFFDCE0F7);
  static const chevron = Color(0xFFA6ADD6);
  static const danger = Color(0xFFD12C3C);
}

TextStyle display(double size, {Color color = C.navy, double height = 1.22}) => TextStyle(
      fontFamily: 'URWGothic',
      fontWeight: FontWeight.w600,
      fontSize: size,
      color: color,
      height: height,
      letterSpacing: -size * 0.03,
    );

TextStyle body(double size, {FontWeight weight = FontWeight.w400, Color color = C.navy, double height = 1.4}) =>
    TextStyle(fontFamily: 'RedHatText', fontSize: size, fontWeight: weight, color: color, height: height);

const mono = TextStyle(fontFamily: 'SourceCodePro', fontSize: 11.5, height: 1.5, color: Color(0xFFDCE0FF));

ThemeData duouTheme() => ThemeData(
      useMaterial3: true,
      fontFamily: 'RedHatText',
      scaffoldBackgroundColor: C.bg,
      colorScheme: ColorScheme.fromSeed(seedColor: C.cobalt, primary: C.cobalt, surface: Colors.white),
      textSelectionTheme: const TextSelectionThemeData(cursorColor: C.cobalt),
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
