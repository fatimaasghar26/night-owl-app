import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../services/db.dart';
import '../../utils/theme.dart';
import '../../widgets/common.dart';

/// Enter the 6-digit SMS code sent by Firebase phone authentication.
class OtpScreen extends StatefulWidget {
  final String phone;
  final String verificationId;
  final int? resendToken;

  const OtpScreen({
    super.key,
    required this.phone,
    required this.verificationId,
    this.resendToken,
  });

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final _code = TextEditingController();
  late String _verificationId = widget.verificationId;
  late int? _resendToken = widget.resendToken;
  bool _busy = false;
  int _cooldown = 60;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startCooldown();
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _cooldown = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_cooldown <= 1) t.cancel();
      if (mounted) setState(() => _cooldown--);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_code.text.trim().length != 6) {
      showSnack(context, 'Enter the 6-digit code.');
      return;
    }
    setState(() => _busy = true);
    try {
      await AuthService.instance.confirmOtp(_verificationId, _code.text);
      // AuthGate takes over once signed in.
    } on AuthFailure catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    await AuthService.instance.verifyPhone(
      phone: widget.phone,
      resendToken: _resendToken,
      onCodeSent: (id, token) {
        _verificationId = id;
        _resendToken = token;
        if (mounted) showSnack(context, 'A new code has been sent.');
      },
      onError: (m) {
        if (mounted) showSnack(context, m);
      },
      onAutoVerified: () {},
    );
    _startCooldown();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Verify phone')),
        body: ListView(padding: const EdgeInsets.all(24), children: [
          Text('Enter the code sent to ${normalizePhone(widget.phone)}',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 24),
          TextField(
            controller: _code,
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            textAlign: TextAlign.center,
            autofillHints: const [AutofillHints.oneTimeCode],
            style: const TextStyle(fontSize: 28, letterSpacing: 12, fontWeight: FontWeight.bold),
            decoration: const InputDecoration(counterText: '', hintText: '------'),
            onChanged: (v) {
              if (v.length == 6) _verify();
            },
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _busy ? null : _verify,
            child: _busy
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Verify & continue'),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: _cooldown > 0 ? null : _resend,
            child: Text(_cooldown > 0 ? 'Resend code in $_cooldown s' : 'Resend code',
                style: TextStyle(color: _cooldown > 0 ? AppColors.muted : null)),
          ),
        ]),
      );
}
