import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/app_state.dart';
import '../services/auth_service.dart';
import '../services/safety_service.dart';
import '../services/user_service.dart';
import 'appearance_screen.dart';
import 'blocked_users_screen.dart';
import '../utils/cnic.dart';
import '../utils/constants.dart';
import '../utils/theme.dart';
import '../widgets/common.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<void> _editName(BuildContext context, String uid, String current, String org) async {
    final name = TextEditingController(text: current);
    final organization = TextEditingController(text: org);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Edit profile'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Full name')),
          const SizedBox(height: 12),
          TextField(
              controller: organization,
              decoration: const InputDecoration(labelText: 'University / workplace')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok == true && name.text.trim().length >= 3) {
      await UserService.instance.updateProfile(uid, name: name.text, organization: organization.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AppState>().me;
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(children: [
              UserAvatar(name: me.name, radius: 40, color: AppColors.primary),
              const SizedBox(height: 12),
              Text(me.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              if (me.organization.isNotEmpty)
                Text(me.organization, style: TextStyle(color: AppColors.muted)),
              const SizedBox(height: 10),
              if (me.verified) VerifiedBadge(via: me.verifiedVia),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () => _editName(context, me.uid, me.name, me.organization),
                icon: const Icon(Icons.edit, size: 18),
                label: const Text('Edit profile'),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Column(children: [
            if (me.email.isNotEmpty)
              ListTile(leading: const Icon(Icons.alternate_email), title: const Text('Email'), subtitle: Text(me.email)),
            if (me.phone.isNotEmpty)
              ListTile(leading: const Icon(Icons.phone), title: const Text('Phone'), subtitle: Text(me.phone)),
            ListTile(
              leading: Icon(me.gender == Cnic.female ? Icons.woman : Icons.man),
              title: const Text('Matching'),
              subtitle: Text(me.gender == Cnic.female
                  ? 'Women only (from your CNIC)'
                  : 'Men only (from your CNIC)'),
              trailing: Icon(Icons.lock_outline, size: 18, color: AppColors.muted),
            ),
            if (me.cnicLast4.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.badge_outlined),
                title: const Text('CNIC'),
                subtitle: Text(Cnic.masked(me.cnicLast4)),
              ),
            ListTile(
              leading: const Icon(Icons.directions_walk),
              title: const Text('Safe walks completed'),
              trailing: Text('${me.walksCompleted}',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.primary)),
            ),
          ]),
        ),
        const SectionTitle('Settings'),
        Card(
          child: ListTile(
            leading: const Icon(Icons.palette_outlined),
            title: const Text('Appearance'),
            subtitle: const Text('Theme and text size'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const AppearanceScreen())),
          ),
        ),
        const SectionTitle('Safety & privacy'),
        Card(
          child: Column(children: [
            ListTile(
              leading: const Icon(Icons.block),
              title: const Text('Blocked users'),
              subtitle: const Text('People you will never be matched with'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const BlockedUsersScreen())),
            ),
            const ListTile(
              leading: Icon(Icons.lock_outline),
              title: Text('Your email, phone and CNIC are private'),
              subtitle: Text('Other users only see your name and verified badge.'),
            ),
          ]),
        ),
        const SectionTitle('Emergency helplines'),
        Card(
          child: Column(children: [
            for (final h in Helpline.all)
              ListTile(
                leading: Icon(Icons.local_phone, color: AppColors.danger),
                title: Text(h.name),
                subtitle: Text(h.number),
                trailing: const Icon(Icons.call),
                onTap: () => SafetyService.instance.call(h.number),
              ),
          ]),
        ),
        const SectionTitle('Safety tips'),
        const Card(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              '• Meet your companion at a busy, well-lit spot.\n'
              '• Check their name matches the verified profile before walking.\n'
              '• Keep your phone charged and location on during the walk.\n'
              '• Hold the SOS button for 1 second if you ever feel unsafe.',
              style: TextStyle(height: 1.6),
            ),
          ),
        ),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
          onPressed: AuthService.instance.signOut,
          icon: const Icon(Icons.logout),
          label: const Text('Sign out'),
        ),
        const SizedBox(height: 12),
        Center(
          child: Text('Night Owl v1.0 · COMSATS Wah · CSC303',
              style: TextStyle(color: AppColors.muted, fontSize: 12)),
        ),
      ]),
    );
  }
}
