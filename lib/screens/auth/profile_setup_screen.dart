import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/app_state.dart';
import '../../services/auth_service.dart';
import '../../services/user_service.dart';
import '../../utils/cnic.dart';
import '../../utils/theme.dart';
import '../../widgets/common.dart';

/// First-run profile: name, workplace and CNIC.
///
/// The CNIC's last digit gives the user's gender, which Night Owl uses to
/// match women with women and men with men. Only the last four digits are
/// saved, and gender cannot be changed later.
class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({super.key});

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _org = TextEditingController();
  final _cnic = TextEditingController();
  bool _confirmed = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    _name.text = state.profile?.name.isNotEmpty == true
        ? state.profile!.name
        : (state.authUser?.displayName ?? '');
    _org.text = state.profile?.organization ?? '';
    _cnic.addListener(() => setState(() => _confirmed = false));
  }

  @override
  void dispose() {
    _name.dispose();
    _org.dispose();
    _cnic.dispose();
    super.dispose();
  }

  bool get _needsCnic => !(context.read<AppState>().profile?.hasGender ?? false);

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_needsCnic && !_confirmed) {
      showSnack(context, 'Please confirm that the CNIC and gender shown are correct.');
      return;
    }
    final user = context.read<AppState>().authUser;
    if (user == null) return;
    setState(() => _busy = true);
    try {
      await user.updateDisplayName(_name.text.trim());
      await UserService.instance.updateProfile(
        user.uid,
        name: _name.text,
        organization: _org.text,
        gender: _needsCnic ? Cnic.genderOf(_cnic.text) : null,
        cnicLast4: _needsCnic ? Cnic.last4(_cnic.text) : null,
      );
    } catch (e) {
      if (mounted) showSnack(context, 'Could not save profile: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final gender = Cnic.genderOf(_cnic.text);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Your profile'),
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            onPressed: AuthService.instance.signOut,
            child: const Text('Sign out'),
          ),
        ],
      ),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(24), children: [
          Text(
            'Your walking companions see your name so they can recognise you at the meeting point.',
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
            controller: _org,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'University / workplace (optional)',
              prefixIcon: Icon(Icons.apartment_outlined),
            ),
          ),
          if (_needsCnic) ...[
            const SizedBox(height: 14),
            TextFormField(
              controller: _cnic,
              keyboardType: TextInputType.number,
              inputFormatters: [CnicInputFormatter()],
              decoration: const InputDecoration(
                labelText: 'CNIC number',
                hintText: '12345-1234567-1',
                prefixIcon: Icon(Icons.badge_outlined),
                helperText: 'Used only to match you with walkers of the same gender.\n'
                    'We store just the last 4 digits.',
                helperMaxLines: 2,
              ),
              validator: Cnic.validate,
            ),
            if (gender != null) ...[
              const SizedBox(height: 14),
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Icon(gender == Cnic.female ? Icons.woman : Icons.man,
                          color: AppColors.primary, size: 30),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Gender from CNIC: ${Cnic.genderLabel(gender)}',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 6),
                    Text(
                      gender == Cnic.female
                          ? 'You will only be matched with other women.'
                          : 'You will only be matched with other men.',
                      style: TextStyle(color: AppColors.muted),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _confirmed,
                      onChanged: (v) => setState(() => _confirmed = v ?? false),
                      title: const Text('This is my CNIC and the gender is correct. '
                          'I understand it cannot be changed later.'),
                    ),
                  ]),
                ),
              ),
            ],
          ],
          const SizedBox(height: 28),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: _busy
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Continue'),
          ),
        ]),
      ),
    );
  }
}
