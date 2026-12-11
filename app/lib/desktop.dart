import 'package:material_ui/material_ui.dart';

import 'ai/api.dart';
import 'desktop/computer_use.dart';
import 'desktop/home.dart';
import 'desktop/sign_in.dart';
import 'desktop/splash.dart';
import 'state.dart';
import 'theme.dart';

/// The PC app: its own entry point, so the phone's push and Firebase setup stay out of it.
/// Run with: flutter run -d linux -t lib/desktop.dart --dart-define=DUOU_API=https://your.duou.server
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final signedIn = await ai.restore();
  final navigator = GlobalKey<NavigatorState>();
  // Signed out anywhere (expired, deleted, signed out in the sidebar): back to the sign-in screen.
  ai.signedIn.addListener(() {
    if (ai.signedIn.value) return;
    app.clear();
    navigator.currentState?.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const DesktopSignIn()), (_) => false);
  });
  await looks.load();
  runApp(
    LookScope(
      builder: (_) => MaterialApp(
        title: 'Duou',
        debugShowCheckedModeBanner: false,
        theme: duouTheme(),
        navigatorKey: navigator,
        home: DesktopSplash(next: signedIn ? const DesktopHome() : const DesktopSignIn()),
        builder: (context, child) => ComputerUseSign(child: child!),
      ),
    ),
  );
}
