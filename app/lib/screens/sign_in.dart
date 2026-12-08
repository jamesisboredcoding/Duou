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
        hintStyle: body(16, weight: FontWeight.w500, color: C.placeholder),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: C.cobalt,
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.fromLTRB(24, 48, 24, 24), children: [
            const Center(child: SizedBox(width: 150, height: 106, child: Mascot(eyeScale: 0.8, shadow: false))),
            const SizedBox(height: 24),
            Text(_create ? 'Nice to meet you' : 'Welcome back', style: display(32, color: Colors.white)),
            const SizedBox(height: 6),
            Text(
              _create ? 'Make an account with the email your Duou\'s owner added.' : 'Sign in to pick up where we left off.',
              style: body(16, color: C.rail),
            ),
            const SizedBox(height: 28),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              style: body(16, weight: FontWeight.w500),
              decoration: _field('Email'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _password,
              obscureText: true,
              autofillHints: [_create ? AutofillHints.newPassword : AutofillHints.password],
              onSubmitted: (_) => _go(),
              style: body(16, weight: FontWeight.w500),
              decoration: _field(_create ? 'Password, at least 10 characters' : 'Password'),
            ),
            if (_error case final e?) ...[
              const SizedBox(height: 14),
              Text(e, style: body(15, weight: FontWeight.w600, color: C.yellow)),
            ],
            const SizedBox(height: 22),
            DButton(_busy ? 'One moment' : (_create ? 'Make my account' : 'Sign in'), kind: ActionKind.needsYou, expand: true, onTap: _busy ? null : _go),
            const SizedBox(height: 12),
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
      );
}
