import 'package:material_ui/material_ui.dart';

import '../ai/api.dart';
import '../mascot.dart';
import '../theme.dart';
import 'home.dart';
import 'sign_in.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    final signedIn = ai.restore();
    Future.delayed(const Duration(milliseconds: 1800), () async {
      final home = await signedIn;
      if (!mounted) return;
      Navigator.of(context).pushReplacement(PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 500),
        pageBuilder: (_, _, _) => home ? const HomeScreen() : const SignInScreen(),
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      ));
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: C.cobalt,
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(width: 220, height: 156, child: Mascot(bob: true, eyeScale: 1.15, shadow: false)),
            const SizedBox(height: 28),
            Text('duou', style: display(40, color: Colors.white)),
          ]),
        ),
      );
}
