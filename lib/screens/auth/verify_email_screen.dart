import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../utils/theme.dart';
import '../../widgets/common.dart';

/// Blocks access until the user clicks the link in the verification email.
class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen({super.key});

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    // Picks up the verification automatically once the link is clicked.
    _poll = Timer.periodic(const Duration(seconds: 5), (_) => AuthService.instance.refreshEmailVerified());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    final ok = await AuthService.instance.refreshEmailVerified();
    if (!ok && mounted) showSnack(context, 'Not verified yet. Check your inbox (and spam folder).');
  }

  @override
  Widget build(BuildContext context) {
    final email = AuthService.instance.currentUser?.email ?? 'your email';
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(24), children: [
          const SizedBox(height: 48),
          Icon(Icons.mark_email_unread_outlined, size: 80, color: AppColors.primary),
          const SizedBox(height: 24),
          Text('Verify your email',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Text(
            'We sent a verification link to\n$email\n\nOpen it to confirm your identity. '
            'Only verified users can be matched for walks.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted, height: 1.5),
          ),
          const SizedBox(height: 32),
          FilledButton(onPressed: _check, child: const Text("I've verified my email")),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () async {
              await AuthService.instance.resendVerificationEmail();
              if (context.mounted) showSnack(context, 'Verification email sent again.');
            },
            child: const Text('Resend email'),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: AuthService.instance.signOut,
            child: const Text('Use a different account'),
          ),
        ]),
      ),
    );
  }
}
