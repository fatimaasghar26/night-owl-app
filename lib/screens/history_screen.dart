import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/walk_session.dart';
import '../services/app_state.dart';
import '../services/walk_service.dart';
import '../utils/theme.dart';
import '../widgets/animations.dart';
import '../widgets/common.dart';
import 'walk_screen.dart';

/// Walk history with a small summary.
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AppState>().me;
    return Scaffold(
      appBar: AppBar(title: const Text('Walk history')),
      body: StreamBuilder<List<WalkSession>>(
        stream: WalkService.instance.mySessionsStream(me.uid),
        builder: (context, snap) {
          if (snap.hasError) {
            return EmptyState(icon: Icons.error_outline, title: 'Could not load history', message: '${snap.error}');
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final sessions = snap.data!.where((s) => !s.isProposed).toList();
          final companions = sessions
              .where((s) => s.status == 'completed')
              .map((s) => s.partnerOf(me.uid)?.uid)
              .whereType<String>()
              .toSet()
              .length;
          return ListView(padding: const EdgeInsets.all(16), children: staggered([
            Row(children: [
              Expanded(child: _StatCard(value: me.walksCompleted, label: 'Safe arrivals', icon: Icons.home_rounded)),
              const SizedBox(width: 12),
              Expanded(child: _StatCard(value: companions, label: 'Companions', icon: Icons.people_outline)),
            ]),
            const SectionTitle('Recent walks'),
            if (sessions.isEmpty)
              const EmptyState(
                icon: Icons.directions_walk,
                title: 'No walks yet',
                message: 'Your completed and cancelled walks will show up here.',
              ),
            for (final s in sessions)
              Padding(
                key: ValueKey(s.id),
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    leading: heroAvatar('history-avatar-${s.id}', UserAvatar(name: s.partnerOf(me.uid)?.name ?? '?')),
                    title: Text('With ${s.partnerOf(me.uid)?.name ?? 'companion'}'),
                    subtitle: Text(
                      '${DateFormat('d MMM, h:mm a').format(s.createdAt ?? s.departAt)}\n'
                      'To ${s.me(me.uid)?.destination.label ?? ''}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    isThreeLine: true,
                    trailing: StatusChip.forStatus(s.status),
                    onTap: () => Navigator.push(
                        context, MaterialPageRoute(
                            builder: (_) => WalkScreen(
                                sessionId: s.id, initial: s, avatarHeroTag: 'history-avatar-${s.id}'))),
                  ),
                ),
              ),
          ]));
        },
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final int value;
  final String label;
  final IconData icon;
  const _StatCard({required this.value, required this.label, required this.icon});

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Icon(icon, color: AppColors.primary, size: 28),
            const SizedBox(width: 12),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CountUpText(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              Text(label, style: TextStyle(color: AppColors.muted, fontSize: 12)),
            ]),
          ]),
        ),
      );
}
