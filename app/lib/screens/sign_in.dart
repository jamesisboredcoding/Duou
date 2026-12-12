import 'package:material_ui/material_ui.dart';

import '../ai/api.dart';
import '../ai/blocks.dart';
import '../components.dart';
import '../mascot.dart';
import '../state.dart';
import '../theme.dart';
import 'home.dart';

/// Email and password, on this Duou's own server. Only emails its owner allowed can make an account.
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _email = TextEditingController(), _password = TextEditingController();
  bool _create = false, _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ai.signIn(_email.text, _password.text, create: _create);
      await app.load();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const HomeScreen()), (_) => false);
    } on ApiError catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  InputDecoration _field(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: body(16, weight: FontWeight.w500, color: const Color(0xFF7D88C7)), // the fields stay white at night
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
      );

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    // Duou peeks up from the bottom edge, as on the splash; it steps aside while the keyboard is up.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      backgroundColor: C.panel,
      body: Stack(children: [
        AnimatedPositioned(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          left: size.width * 0.12,
          width: size.width * 0.76,
          top: keyboard ? size.height : size.height * 0.72,
          height: size.width * 0.76,
          child: const Mascot(eyeScale: 1.1),
        ),
        SafeArea(
          child: AutofillGroup(
            child: ListView(padding: const EdgeInsets.fromLTRB(24, 20, 24, 24), children: [
              Text('duou', style: display(28, color: Colors.white)),
              SizedBox(height: keyboard ? 24 : size.height * 0.07),
              Text(_create ? 'Nice to meet you' : 'Welcome back', style: display(38, color: Colors.white, height: 1.1)),
              const SizedBox(height: 8),
              Text(
                _create ? 'Make an account with the email your Duou\'s owner added.' : 'Sign in to pick up where we left off.',
                style: body(16, weight: FontWeight.w500, color: C.rail),
              ),
              const SizedBox(height: 28),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                textInputAction: TextInputAction.next,
                style: body(16, weight: FontWeight.w500, color: C.navy),
                cursorColor: C.navy,
                decoration: _field('Email'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _password,
                obscureText: true,
                autofillHints: [_create ? AutofillHints.newPassword : AutofillHints.password],
                onSubmitted: (_) => _go(),
                style: body(16, weight: FontWeight.w500, color: C.navy),
                cursorColor: C.navy,
                decoration: _field(_create ? 'Password, at least 10 characters' : 'Password'),
              ),
              if (_error case final e?) ...[
                const SizedBox(height: 14),
                Text(e, style: body(15, weight: FontWeight.w600, color: C.yellow)),
              ],
              const SizedBox(height: 22),
              DButton(_busy ? 'One moment' : (_create ? 'Make my account' : 'Sign in'), kind: ActionKind.needsYou, expand: true, onTap: _busy ? null : _go),
              const SizedBox(height: 8),
              Center(
                child: TextButton(
                  onPressed: () => setState(() {
                    _create = !_create;
                    _error = null;
                  }),
                  child: Text(_create ? 'I already have an account' : 'New here? Make an account',
                      style: body(15, weight: FontWeight.w600, color: Colors.white)),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
