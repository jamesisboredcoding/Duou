import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'ai/api.dart';
import 'push.dart';
import 'screens/sign_in.dart';
import 'screens/splash.dart';
import 'screens/unreachable.dart';
import 'state.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Colors.transparent,
  ));
  looks.load().whenComplete(() => runApp(const DuouApp()));
  // Lost the server, at launch or mid-use: the unreachable screen sits on top until it answers again.
  ai.reachable.addListener(() {
    if (!ai.reachable.value) navigator.currentState?.push(MaterialPageRoute(builder: (_) => const UnreachableScreen()));
  });
  // Signed out anywhere (expired, deleted, signed out in Settings): back to the sign-in screen.
  ai.signedIn.addListener(() {
    if (ai.signedIn.value) {
      setupPush();
      return;
    }
    app.clear();
    navigator.currentState?.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const SignInScreen()), (_) => false);
  });
}

class DuouApp extends StatelessWidget {
  const DuouApp({super.key});

  @override
  Widget build(BuildContext context) => LookScope(
        builder: (_) => MaterialApp(
          title: 'Duou',
          debugShowCheckedModeBanner: false,
          theme: duouTheme(),
          navigatorKey: navigator,
          home: const SplashScreen(),
          // Android's buttons: no white scrim behind them, and icons that read on what's under them,
          // the white dome by day and the dark hill at night.
          builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness: Brightness.light,
              systemNavigationBarColor: Colors.transparent,
              systemNavigationBarDividerColor: Colors.transparent,
              systemNavigationBarContrastEnforced: false,
              systemNavigationBarIconBrightness: C.night ? Brightness.light : Brightness.dark,
            ),
            child: child!,
          ),
        ),
      );
}
