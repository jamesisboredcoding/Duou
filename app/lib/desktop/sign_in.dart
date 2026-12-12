import 'package:material_ui/material_ui.dart';

import '../ai/api.dart';
import '../ai/blocks.dart';
import '../components.dart';
import '../mascot.dart';
import '../state.dart';
import '../theme.dart';
import 'home.dart';
import 'window_frame.dart';

/// Desktop sign-in, after the Desktop page in duou.jdb: the form on the left, the mascot rising on the right.
class DesktopSignIn extends StatefulWidget {
  const DesktopSignIn({super.key});

  @override
  State<DesktopSignIn> createState() => _DesktopSignInState();
}

class _DesktopSignInState extends State<DesktopSignIn> {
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
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ai.signIn(_email.text, _password.text, create: _create);
      await app.load();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const DesktopHome()), (_) => false);
    } on ApiError catch (e) {
      setState(() => _error = e.message);
    } on Exception {
      setState(() => _error = 'I can\'t reach my server right now. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  InputDecoration _field(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: body(16, weight: FontWeight.w500, color: const Color(0xFF7D88C7)), // the fields stay white at night
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
  );

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 900;
    return Scaffold(
      backgroundColor: C.panel,
      body: WindowFrame(
        child: Stack(
          children: [
            if (wide)
              Positioned(
                left: size.width * 0.53,
                top: size.height * 0.28,
                bottom: 0,
                width: size.width * 0.62, // runs off the right edge, like the design
                child: const Mascot(eyeScale: 1.4),
              ),
            Positioned(
              top: 36,
              left: 48,
              child: Text('duou', style: display(28, color: Colors.white)),
            ),
            Align(
              alignment: wide ? const Alignment(-0.62, -0.1) : Alignment.center,
              child: SizedBox(
                width: 440,
                child: AutofillGroup(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(_create ? 'Nice to meet you' : 'Welcome back', style: display(52, color: Colors.white)),
                      const SizedBox(height: 10),
                      Text(
                        _create
                            ? 'Make an account with the email your Duou\'s owner added.'
                            : 'Sign in, and I\'ll pick up right where your phone left off.',
                        style: body(17, weight: FontWeight.w500, color: C.rail),
                      ),
                      const SizedBox(height: 32),
                      TextField(
                        controller: _email,
                        autofocus: true,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        textInputAction: TextInputAction.next,
                        style: body(16, weight: FontWeight.w500, color: C.navy),
                        cursorColor: C.navy,
                        decoration: _field('Email'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _password,
                        obscureText: true,
                        autofillHints: [_create ? AutofillHints.newPassword : AutofillHints.password],
                        onSubmitted: (_) => _go(),
                        style: body(16, weight: FontWeight.w500, color: C.navy),
                        cursorColor: C.navy,
                        decoration: _field(_create ? 'Password, at least 10 characters' : 'Password'),
                      ),
                      const SizedBox(height: 18),
                      if (_error case final e?) ...[
                        Text(
                          e,
                          style: body(15, weight: FontWeight.w600, color: C.yellow),
                        ),
                        const SizedBox(height: 14),
                      ],
                      DButton(
                        _busy ? 'One moment' : (_create ? 'Make my account' : 'Sign in'),
                        kind: ActionKind.needsYou,
                        expand: true,
                        onTap: _busy ? null : _go,
                      ),
                      const SizedBox(height: 10),
                      Center(
                        child: TextButton(
                          onPressed: () => setState(() {
                            _create = !_create;
                            _error = null;
                          }),
                          child: Text(
                            _create ? 'I already have an account' : 'New here? Make an account',
                            style: body(15, weight: FontWeight.w600, color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
