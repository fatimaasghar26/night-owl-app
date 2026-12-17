import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/trusted_contact.dart';
import '../services/app_state.dart';
import '../services/safety_service.dart';
import '../services/user_service.dart';
import '../utils/theme.dart';
import '../widgets/animations.dart';
import '../widgets/common.dart';

/// Emergency Contacts / Trusted Circle: add, edit and delete.
class ContactsScreen extends StatelessWidget {
  const ContactsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AppState>().me;
    return Scaffold(
      appBar: AppBar(title: const Text('Trusted circle')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showContactEditor(context, me.uid),
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Add contact'),
      ),
      body: StreamBuilder<List<TrustedContact>>(
        stream: UserService.instance.contactsStream(me.uid),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final contacts = snap.data!;
          return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 96), children: staggered([
            Card(
              color: AppColors.secondary.withValues(alpha: 0.12),
              child: const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Your trusted circle receives your live-location link when you start a walk, '
                  'an alert if you press SOS, and an automatic alert if you don\'t mark '
                  '"Arrived safely" in time. Contacts who also use Night Owl get instant push '
                  'alerts and can watch your walk live in the app.',
                  style: TextStyle(height: 1.4),
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (contacts.isEmpty)
              const EmptyState(
                icon: Icons.group_add_outlined,
                title: 'No trusted contacts yet',
                message: 'Add family members or close friends who should know you got home safely.',
              ),
            for (final c in contacts)
              Padding(
                key: ValueKey(c.id),
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
                    leading: UserAvatar(name: c.name, color: AppColors.primary),
                    title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text([c.relation, c.phone].where((s) => s.isNotEmpty).join(' · ')),
                      if (c.linkedUid != null)
                        Padding(
                          padding: EdgeInsets.only(top: 4),
                          child: Text('On Night Owl · gets push alerts',
                              style: TextStyle(color: AppColors.safe, fontSize: 12)),
                        ),
                    ]),
                    trailing: PopupMenuButton<String>(
                      onSelected: (v) async {
                        switch (v) {
                          case 'call':
                            SafetyService.instance.call(c.phone);
                          case 'edit':
                            showContactEditor(context, me.uid, existing: c);
                          case 'delete':
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (d) => AlertDialog(
                                title: Text('Remove ${c.name}?'),
                                content: const Text('They will no longer receive your alerts.'),
                                actions: [
                                  TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
                                  FilledButton(
                                    style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
                                    onPressed: () => Navigator.pop(d, true),
                                    child: const Text('Remove'),
                                  ),
                                ],
                              ),
                            );
                            if (ok == true) await UserService.instance.deleteContact(me.uid, c.id);
                        }
                      },
                      itemBuilder: (_) => [
                        if (c.phone.isNotEmpty)
                          const PopupMenuItem(value: 'call', child: ListTile(leading: Icon(Icons.call), title: Text('Call'))),
                        const PopupMenuItem(value: 'edit', child: ListTile(leading: Icon(Icons.edit), title: Text('Edit'))),
                        const PopupMenuItem(
                            value: 'delete', child: ListTile(leading: Icon(Icons.delete_outline), title: Text('Delete'))),
                      ],
                    ),
                  ),
                ),
              ),
          ]));
        },
      ),
    );
  }
}

const _relations = ['Parent', 'Sibling', 'Spouse', 'Friend', 'Roommate', 'Other'];

Future<void> showContactEditor(BuildContext context, String uid, {TrustedContact? existing}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ContactEditor(uid: uid, existing: existing),
    );

class _ContactEditor extends StatefulWidget {
  final String uid;
  final TrustedContact? existing;
  const _ContactEditor({required this.uid, this.existing});

  @override
  State<_ContactEditor> createState() => _ContactEditorState();
}

class _ContactEditorState extends State<_ContactEditor> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _phone = TextEditingController(text: widget.existing?.phone);
  late final _email = TextEditingController(text: widget.existing?.email);
  late String _relation = widget.existing?.relation.isNotEmpty == true ? widget.existing!.relation : 'Parent';
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await UserService.instance.saveContact(
        widget.uid,
        TrustedContact(
          id: widget.existing?.id ?? '',
          name: _name.text,
          phone: _phone.text,
          email: _email.text,
          relation: _relation,
        ),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) showSnack(context, 'Could not save contact: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(widget.existing == null ? 'Add trusted contact' : 'Edit contact',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Name', prefixIcon: Icon(Icons.person_outline)),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Enter a name' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                  labelText: 'Mobile number', hintText: '0300 1234567', prefixIcon: Icon(Icons.phone)),
              validator: (v) {
                final digits = (v ?? '').replaceAll(RegExp(r'\D'), '');
                if (digits.isEmpty && _email.text.trim().isEmpty) return 'Enter a phone number or email';
                if (digits.isNotEmpty && digits.length < 10) return 'Enter a valid number';
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Email (optional)',
                prefixIcon: Icon(Icons.alternate_email),
                helperText: 'Used to link them if they also use Night Owl',
              ),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final r in _relations)
                ChoiceChip(
                  label: Text(r),
                  selected: _relation == r,
                  onSelected: (_) => setState(() => _relation = r),
                ),
            ]),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Save'),
            ),
          ]),
        ),
      );
}
