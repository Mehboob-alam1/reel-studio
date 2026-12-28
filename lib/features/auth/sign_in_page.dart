import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'auth_repository.dart';
import 'google_sign_in_button.dart';

class SignInPage extends StatefulWidget {
  const SignInPage({super.key, this.auth});

  final AuthRepository? auth;

  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  late final AuthRepository auth = widget.auth ?? AuthRepository();
  final email = TextEditingController();
  final password = TextEditingController();
  StreamSubscription<GoogleSignInAuthenticationEvent>? googleSub;
  bool busy = false;
  bool creating = false;
  String? error;
  String? info;
  bool googleReady = false;

  @override
  void initState() {
    super.initState();
    _prepareGoogle();
  }

  Future<void> _prepareGoogle() async {
    if (!auth.isReady) return;
    if (kIsWeb && googleClientId.isEmpty) return;
    try {
      await auth.initializeGoogle();
      googleSub = GoogleSignIn.instance.authenticationEvents.listen((event) {
        if (event is GoogleSignInAuthenticationEventSignIn) {
          _run(() => auth.signInWithGoogleAccount(event.user));
        }
      });
      if (mounted) setState(() => googleReady = true);
    } catch (err) {
      if (mounted) setState(() => error = '$err');
    }
  }

  @override
  void dispose() {
    googleSub?.cancel();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      busy = true;
      error = null;
      info = null;
    });
    try {
      await action();
    } catch (err) {
      if (mounted) setState(() => error = '$err');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final apple = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Reel Studio',
                  style: Theme.of(context).textTheme.headlineMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  creating ? 'Create an account' : 'Sign in',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                if (!auth.isReady)
                  const Text(
                    'Firebase is not initialized. Start the app after the local emulator is running.',
                  ),
                TextField(
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: password,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Password'),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: busy || !auth.isReady
                      ? null
                      : () => _run(() async {
                            if (creating) {
                              await auth.register(
                                email.text.trim(),
                                password.text,
                              );
                            } else {
                              await auth.signInWithEmail(
                                email.text.trim(),
                                password.text,
                              );
                            }
                          }),
                  child: Text(creating ? 'Create account' : 'Sign in'),
                ),
                TextButton(
                  onPressed: busy
                      ? null
                      : () => setState(() => creating = !creating),
                  child: Text(
                    creating
                        ? 'Already have an account? Sign in'
                        : 'Need an account? Create one',
                  ),
                ),
                TextButton(
                  onPressed: busy || !auth.isReady
                      ? null
                      : () => _run(() async {
                            await auth.sendPasswordReset(email.text.trim());
                            setState(() {
                              info =
                                  'If that email is registered, a reset message was created. On the emulator, the reset link is printed in the emulator log.';
                            });
                          }),
                  child: const Text('Forgot password'),
                ),
                const SizedBox(height: 8),
                if (googleReady && auth.googleSupportsAuthenticate)
                  OutlinedButton(
                    onPressed: busy ? null : () => _run(auth.signInWithGoogle),
                    child: const Text('Continue with Google'),
                  ),
                if (googleReady && kIsWeb) ...[
                  const SizedBox(height: 8),
                  if (googleClientId.isEmpty)
                    const Text(
                      'Google sign-in on the web needs a GOOGLE_CLIENT_ID dart-define and the Google button.',
                      textAlign: TextAlign.center,
                    )
                  else
                    Center(child: googleSignInButton()),
                ],
                if (apple) ...[
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: busy ? null : () => _run(auth.signInWithApple),
                    child: const Text('Continue with Apple'),
                  ),
                ],
                if (error != null) ...[
                  const SizedBox(height: 12),
                  Text(error!, style: const TextStyle(color: Colors.redAccent)),
                ],
                if (info != null) ...[
                  const SizedBox(height: 12),
                  Text(info!),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
