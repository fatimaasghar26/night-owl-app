import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/app_notification.dart';
import '../services/app_state.dart';
import '../services/user_service.dart';
import '../utils/theme.dart';
import '../widgets/common.dart';
import 'notification_router.dart';

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  static IconData _icon(String type) => switch (type) {
        NotificationType.matchFound => Icons.travel_explore,
        NotificationType.matchRequest => Icons.handshake_outlined,
        NotificationType.matchAccepted => Icons.celebration_outlined,
        NotificationType.matchDeclined => Icons.event_busy,
        NotificationType.message => Icons.chat_bubble_outline,
        NotificationType.walkStarted => Icons.directions_walk,
        NotificationType.arrived => Icons.home_rounded,
        NotificationType.sos => Icons.emergency_share,
        NotificationType.overdue => Icons.timer_off_outlined,
        _ => Icons.notifications_outlined,
      };

  static Color _color(String type) => switch (type) {
        NotificationType.sos || NotificationType.overdue => AppColors.danger,
        NotificationType.arrived => AppColors.safe,
        _ => AppColors.primary,
      };

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AppState>().me;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            onPressed: () => UserService.instance.markAllRead(me.uid),
            child: const Text('Mark all read'),
          ),
        ],
      ),
      body: StreamBuilder<List<AppNotification>>(
        stream: UserService.instance.notificationsStream(me.uid),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final items = snap.data!;
          if (items.isEmpty) {
            return const EmptyState(
              icon: Icons.notifications_none,
              title: 'No notifications',
              message: 'Matches, messages and safety alerts will appear here.',
            );
          }
          return ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, _) => const Divider(height: 1, indent: 72),
            itemBuilder: (context, i) {
              final n = items[i];
              final color = _color(n.type);
              return ListTile(
                tileColor: n.read ? null : color.withValues(alpha: 0.06),
                leading: CircleAvatar(
                  backgroundColor: color.withValues(alpha: 0.15),
                  child: Icon(_icon(n.type), color: color),
                ),
                title: Text(n.title,
                    style: TextStyle(fontWeight: n.read ? FontWeight.normal : FontWeight.w700)),
                subtitle: Text(n.body, maxLines: 2, overflow: TextOverflow.ellipsis),
                trailing: Text(
                  n.createdAt == null ? '' : DateFormat('d MMM\nh:mm a').format(n.createdAt!),
                  textAlign: TextAlign.right,
                  style: TextStyle(fontSize: 11, color: AppColors.muted),
                ),
                onTap: () {
                  if (!n.read) UserService.instance.markRead(me.uid, n.id);
                  openNotificationTarget(Navigator.of(context), n.toPayload());
                },
              );
            },
          );
        },
      ),
    );
  }
}
