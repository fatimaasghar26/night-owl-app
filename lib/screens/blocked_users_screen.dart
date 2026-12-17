import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../services/app_state.dart';
import '../services/moderation_service.dart';
import '../utils/theme.dart';
import '../widgets/common.dart';

/// Profile → Blocked users: everyone you blocked, with Unblock.
class BlockedUsersScreen extends StatelessWidget {
  const BlockedUsersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AppState>().me;
    return Scaffold(
      appBar: AppBar(title: const Text('Blocked users')),
      body: StreamBuilder<List<BlockEntry>>(
        stream: ModerationService.instance.blocksStream(me.uid),
        builder: (context, snap) {
          if (snap.hasError) {
            return EmptyState(icon: Icons.error_outline, title: 'Could not load', message: '${snap.error}');
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final mine = snap.data!.where((b) => b.blockedByMe).toList();
          if (mine.isEmpty) {
            return const EmptyState(
              icon: Icons.block,
              title: 'No one is blocked',
              message: 'People you block from a walk, a chat or a match card appear here.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: mine.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final b = mine[i];
              final name = b.otherName.isEmpty ? 'Night Owl user' : b.otherName;
              return Card(
                child: ListTile(
                  leading: UserAvatar(name: name, color: AppColors.muted),
                  title: Text(name),
                  subtitle: Text(b.createdAt == null
                      ? 'Blocked'
                      : 'Blocked on ${DateFormat('d MMM yyyy').format(b.createdAt!)}'),
                  trailing: TextButton(
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (c) => AlertDialog(
                          title: Text('Unblock ${name.split(' ').first}?'),
                          content: const Text('You may be matched with each other again.'),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Unblock')),
                          ],
                        ),
                      );
                      if (ok == true && context.mounted) {
                        await runWithProgress(
                            context, () => ModerationService.instance.unblock(me, b.otherUid));
                      }
                    },
                    child: const Text('Unblock'),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
