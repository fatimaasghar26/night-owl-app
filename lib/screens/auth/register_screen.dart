import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../utils/constants.dart';
import '../../utils/theme.dart';
import '../../widgets/common.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _email, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _register() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await AuthService.instance.registerWithEmail(
        name: _name.text,
        email: _email.text,
        password: _password.text,
      );
      // AuthGate moves on to the email verification screen.
    } on AuthFailure catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Create account')),
        body: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.all(24), children: [
            Text(
              'Sign up with your university email. We send a verification link so '
              'everyone you walk with is a real, verified person.',
              style: TextStyle(color: AppColors.muted, height: 1.4),
            ),
            const SizedBox(height: 24),
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                  labelText: 'Full name', prefixIcon: Icon(Icons.person_outline)),
              validator: (v) => (v ?? '').trim().length >= 3 ? null : 'Enter your full name',
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                labelText: 'University email',
                hintText: 'name@students.cuiwah.edu.pk',
                prefixIcon: const Icon(Icons.school_outlined),
                helperText: AppConfig.requireUniversityEmail
                    ? 'Must end with ${AppConfig.universityEmailSuffixes.join(' or ')}'
                    : null,
              ),
              validator: (v) {
                final email = (v ?? '').trim();
                if (!email.contains('@')) return 'Enter a valid email';
                if (AppConfig.requireUniversityEmail && !AuthService.isUniversityEmail(email)) {
                  return 'Please use your university email';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(
                  labelText: 'Password', prefixIcon: Icon(Icons.lock_outline)),
              validator: (v) => (v ?? '').length >= 6 ? null : 'At least 6 characters',
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _confirm,
              obscureText: true,
              decoration: const InputDecoration(
                  labelText: 'Confirm password', prefixIcon: Icon(Icons.lock_outline)),
              validator: (v) => v == _password.text ? null : 'Passwords do not match',
            ),
            const SizedBox(height: 28),
            FilledButton(
              onPressed: _busy ? null : _register,
              child: _busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Create account'),
            ),
          ]),
        ),
      );
}
