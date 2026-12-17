import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../utils/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/owl_logo.dart';
import 'otp_screen.dart';
import 'register_screen.dart';

/// Login / Register entry: university email + password, or phone OTP.
class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
              children: [
                Center(child: OwlLogo(size: 88, showTitle: true)),
                SizedBox(height: 36),
                TabBar(
                  dividerColor: Colors.transparent,
                  tabs: [
                    Tab(icon: Icon(Icons.school_outlined), text: 'University email'),
                    Tab(icon: Icon(Icons.phone_iphone), text: 'Phone'),
                  ],
                ),
                SizedBox(height: 24),
                SizedBox(
                  height: 360,
                  child: TabBarView(children: [_EmailLogin(), _PhoneLogin()]),
                ),
              ],
            ),
          ),
        ),
      );
}

class _EmailLogin extends StatefulWidget {
  const _EmailLogin();

  @override
  State<_EmailLogin> createState() => _EmailLoginState();
}

class _EmailLoginState extends State<_EmailLogin> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _obscure = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await AuthService.instance.signInWithEmail(_email.text, _password.text);
    } on AuthFailure catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgotPassword() async {
    if (_email.text.trim().isEmpty) {
      showSnack(context, 'Enter your email first.');
      return;
    }
    try {
      await AuthService.instance.sendPasswordReset(_email.text);
      if (mounted) showSnack(context, 'Password reset link sent to ${_email.text.trim()}.');
    } on AuthFailure catch (e) {
      if (mounted) showSnack(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) => Form(
        key: _form,
        child: Column(children: [
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            decoration: const InputDecoration(
                labelText: 'Email', prefixIcon: Icon(Icons.alternate_email)),
            validator: (v) => (v ?? '').contains('@') ? null : 'Enter a valid email',
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _password,
            obscureText: _obscure,
            autofillHints: const [AutofillHints.password],
            decoration: InputDecoration(
              labelText: 'Password',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
            validator: (v) => (v ?? '').length >= 6 ? null : 'At least 6 characters',
            onFieldSubmitted: (_) => _login(),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(onPressed: _forgotPassword, child: const Text('Forgot password?')),
          ),
          FilledButton(
            onPressed: _busy ? null : _login,
            child: _busy
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Log in'),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const RegisterScreen())),
            child: Text.rich(TextSpan(children: [
              TextSpan(text: 'New here? ', style: TextStyle(color: AppColors.muted)),
              TextSpan(text: 'Create an account'),
            ])),
          ),
        ]),
      );
}

class _PhoneLogin extends StatefulWidget {
  const _PhoneLogin();

  @override
  State<_PhoneLogin> createState() => _PhoneLoginState();
}

class _PhoneLoginState extends State<_PhoneLogin> {
  final _phone = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    final digits = _phone.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 10) {
      showSnack(context, 'Enter a valid mobile number, e.g. 0300 1234567.');
      return;
    }
    setState(() => _busy = true);
    await AuthService.instance.verifyPhone(
      phone: _phone.text,
      onCodeSent: (verificationId, resendToken) {
        if (!mounted) return;
        setState(() => _busy = false);
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => OtpScreen(
              phone: _phone.text,
              verificationId: verificationId,
              resendToken: resendToken,
            ),
          ),
        );
      },
      onError: (message) {
        if (!mounted) return;
        setState(() => _busy = false);
        showSnack(context, message);
      },
      onAutoVerified: () {},
    );
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          autofillHints: const [AutofillHints.telephoneNumber],
          decoration: const InputDecoration(
            labelText: 'Mobile number',
            hintText: '0300 1234567',
            prefixIcon: Icon(Icons.phone),
            helperText: 'We will text you a 6-digit verification code.',
          ),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _busy ? null : _sendCode,
          child: _busy
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Send code'),
        ),
        const SizedBox(height: 16),
        Text(
          'New and returning users sign in the same way. Your number is only shared with your trusted circle.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted, fontSize: 12),
        ),
      ]);
}
