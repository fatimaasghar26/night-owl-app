import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/app_user.dart';
import '../models/trusted_contact.dart';
import '../models/walk_request.dart';
import '../models/walk_session.dart';
import '../services/app_state.dart';
import '../services/user_service.dart';
import '../services/walk_service.dart';
import '../utils/theme.dart';
import '../widgets/animations.dart';
import '../widgets/common.dart';
import '../widgets/sos_button.dart';
import 'matches_screen.dart';
import 'notifications_screen.dart';
import 'sos_screen.dart';
import 'start_walk_screen.dart';
import 'walk_screen.dart';

/// Build with --dart-define=ASSIGNMENT_STAGES=true to step through how the
/// dashboard was built (long-press the AppBar title for the next stage).
const _showStages = bool.fromEnvironment('ASSIGNMENT_STAGES');

/// Home / Dashboard: start a walk, SOS, safety stats, features, incoming
/// requests and ongoing walks.
class HomeScreen extends StatefulWidget {
  final VoidCallback onOpenContacts;
  final VoidCallback onOpenHistory;
  const HomeScreen({super.key, required this.onOpenContacts, required this.onOpenHistory});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  /// 1 Scaffold + AppBar · 2 featured Container · 3 Image · 4 stats & features Rows · 5 full dashboard
  int _stage = _showStages ? 1 : 5;

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 5 || h >= 21) return 'Good night';
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AppState>().me;
    return Scaffold(
      appBar: AppBar(
        leading: const Padding(
          padding: EdgeInsets.only(left: 12),
          child: Icon(Icons.nights_stay_rounded, size: 30),
        ),
        titleSpacing: 8,
        title: GestureDetector(
          onLongPress: _showStages ? () => setState(() => _stage = _stage % 5 + 1) : null,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Night Owl'),
            Text('${_greeting()}, ${me.firstName}',
                style: const TextStyle(fontSize: 13, color: Colors.white70)),
          ]),
        ),
        actions: [_NotificationBell(uid: me.uid), const SizedBox(width: 8)],
      ),
      body: StreamBuilder<List<WalkSession>>(
        stream: WalkService.instance.mySessionsStream(me.uid),
        builder: (context, snap) {
          final sessions = snap.data ?? const <WalkSession>[];
          final ongoing = sessions.where((s) => s.isOngoing).toList();
          final incoming =
              sessions.where((s) => s.isProposed && s.proposedBy != me.uid).toList();
          final outgoing =
              sessions.where((s) => s.isProposed && s.proposedBy == me.uid).toList();
          final companions = sessions
              .where((s) => s.status == 'completed')
              .map((s) => s.partnerOf(me.uid)?.uid)
              .whereType<String>()
              .toSet()
              .length;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            // Cards fade and slide in one after another.
            children: staggered([
              if (_stage >= 2)
                _HeroCard(me: me, hasOngoing: ongoing.isNotEmpty, showImage: _stage >= 3),
              if (_stage >= 4) ...[
                const _SectionHeading('Your safety at a glance'),
                _StatsRow(me: me, companions: companions),
                const _SectionHeading('Features'),
                _FeaturesRow(
                  onStartWalk: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => const StartWalkScreen())),
                  onOpenContacts: widget.onOpenContacts,
                  onOpenHistory: widget.onOpenHistory,
                ),
              ],
              if (_stage >= 5) ...[
                _CircleReminder(uid: me.uid, onOpenContacts: widget.onOpenContacts),
                if (ongoing.isNotEmpty) ...[
                  const SectionTitle('Your walk'),
                  for (final s in ongoing) _OngoingTile(session: s, me: me),
                ],
                if (incoming.isNotEmpty) ...[
                  const SectionTitle('Walk requests for you'),
                  for (final s in incoming) _IncomingTile(session: s, me: me),
                ],
                _OpenRequests(me: me),
                if (outgoing.isNotEmpty) ...[
                  const SectionTitle('Waiting for a reply'),
                  for (final s in outgoing) _OutgoingTile(session: s, me: me),
                ],
              ],
            ]),
          );
        },
      ),
    );
  }
}

class _NotificationBell extends StatelessWidget {
  final String uid;
  const _NotificationBell({required this.uid});

  @override
  Widget build(BuildContext context) => StreamBuilder<int>(
        stream: UserService.instance.unreadCount(uid),
        builder: (context, snap) {
          final count = snap.data ?? 0;
          return IconButton(
            tooltip: 'Notifications',
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const NotificationsScreen())),
            icon: Badge(
              isLabelVisible: count > 0,
              backgroundColor: AppColors.danger,
              label: Text(count > 9 ? '9+' : '$count'),
              child: const Icon(Icons.notifications_outlined),
            ),
          );
        },
      );
}

/// Section heading styled from the global theme (Theme.of(context).textTheme).
class _SectionHeading extends StatelessWidget {
  final String text;
  const _SectionHeading(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
        child: Text(text, style: Theme.of(context).textTheme.titleMedium),
      );
}

/// Featured section: illustration, heading, paragraph, Start Walk and SOS.
class _HeroCard extends StatelessWidget {
  final AppUser me;
  final bool hasOngoing;
  final bool showImage;
  const _HeroCard({required this.me, required this.hasOngoing, required this.showImage});

  static TextStyle get _headingStyle => TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.bold,
    color: AppColors.olive,
  );
  static TextStyle get _paragraphStyle => TextStyle(
    fontSize: 16,
    height: 1.4,
    color: AppColors.muted,
  );

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 4),
        decoration: BoxDecoration(
          color: AppColors.beige,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.khaki),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (showImage)
            Image.asset(
              'assets/images/night_walk.png',
              height: 150,
              fit: BoxFit.cover,
              semanticLabel: 'Two women walking home together at night',
            ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Walking home tonight?', style: _headingStyle),
              const SizedBox(height: 8),
              Text(
                'Get matched with a verified person heading your way and share your live location.',
                style: _paragraphStyle,
              ),
              const SizedBox(height: 18),
              Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                Expanded(
                  child: FilledButton.icon(
                    icon: const Icon(Icons.directions_walk),
                    label: Text(hasOngoing ? 'Plan another walk' : 'Start Walk'),
                    onPressed: () => Navigator.push(
                        context, MaterialPageRoute(builder: (_) => const StartWalkScreen())),
                  ),
                ),
                const SizedBox(width: 14),
                SosButton(size: 56, onTriggered: () => runSos(context, me)),
              ]),
            ]),
          ),
        ]),
      );
}

/// Row of safety statistics.
class _StatsRow extends StatelessWidget {
  final AppUser me;
  final int companions;
  const _StatsRow({required this.me, required this.companions});

  @override
  Widget build(BuildContext context) => StreamBuilder<List<TrustedContact>>(
        stream: UserService.instance.contactsStream(me.uid),
        builder: (context, snap) => Row(children: [
          Expanded(
            child: _StatTile(
                icon: Icons.verified_user_outlined, value: me.walksCompleted, label: 'Safe walks'),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _StatTile(
                icon: Icons.shield_outlined, value: snap.data?.length ?? 0, label: 'Trusted circle'),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _StatTile(icon: Icons.people_alt_outlined, value: companions, label: 'Companions'),
          ),
        ]),
      );
}

class _StatTile extends StatelessWidget {
  final IconData icon;
  final int value;
  final String label;
  const _StatTile({required this.icon, required this.value, required this.label});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: AppColors.olive,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(children: [
          Icon(icon, color: AppColors.khaki, size: 26),
          const SizedBox(height: 6),
          CountUpText(value,
              style: TextStyle(color: AppColors.cream, fontSize: 22, fontWeight: FontWeight.w800)),
          Text(label, style: TextStyle(color: AppColors.beige, fontSize: 12)),
        ]),
      );
}

/// Row of the app's main services with Material icons.
class _FeaturesRow extends StatelessWidget {
  final VoidCallback onStartWalk;
  final VoidCallback onOpenContacts;
  final VoidCallback onOpenHistory;
  const _FeaturesRow({
    required this.onStartWalk,
    required this.onOpenContacts,
    required this.onOpenHistory,
  });

  @override
  Widget build(BuildContext context) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Feature(icon: Icons.share_location, label: 'Live\nTracking', onTap: onStartWalk),
          _Feature(
            icon: Icons.sos,
            label: 'SOS\nAlerts',
            onTap: () => showSnack(context, 'Press and hold the red SOS button to alert your circle.'),
          ),
          _Feature(icon: Icons.shield_outlined, label: 'Trusted\nCircle', onTap: onOpenContacts),
          _Feature(icon: Icons.history, label: 'Walk\nHistory', onTap: onOpenHistory),
        ],
      );
}

class _Feature extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _Feature({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Column(children: [
            Container(
              width: 58,
              height: 58,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.beige,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.khaki, width: 1.5),
              ),
              child: Icon(icon, color: AppColors.olive, size: 28),
            ),
            const SizedBox(height: 6),
            Text(label,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, height: 1.2, color: AppColors.ink)),
          ]),
        ),
      );
}

class _CircleReminder extends StatelessWidget {
  final String uid;
  final VoidCallback onOpenContacts;
  const _CircleReminder({required this.uid, required this.onOpenContacts});

  @override
  Widget build(BuildContext context) => StreamBuilder<List<TrustedContact>>(
        stream: UserService.instance.contactsStream(uid),
        builder: (context, snap) {
          if (!snap.hasData || snap.data!.isNotEmpty) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Card(
              color: AppColors.primary.withValues(alpha: 0.12),
              child: ListTile(
                leading: Icon(Icons.shield_outlined, color: AppColors.primary),
                title: const Text('Add your trusted circle'),
                subtitle: const Text('They receive your live location, SOS and arrival alerts.'),
                trailing: const Icon(Icons.chevron_right),
                onTap: onOpenContacts,
              ),
            ),
          );
        },
      );
}

class _OngoingTile extends StatelessWidget {
  final WalkSession session;
  final AppUser me;
  const _OngoingTile({required this.session, required this.me});

  @override
  Widget build(BuildContext context) {
    final partner = session.partnerOf(me.uid);
    final mine = session.me(me.uid);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          leading: UserAvatar(name: partner?.name ?? '?', color: AppColors.primary),
          title: Text('Walk with ${partner?.name ?? 'companion'}'),
          subtitle: Text(
            mine?.arrived ?? false
                ? 'You have arrived'
                : 'To ${mine?.destination.label ?? ''}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: StatusChip.forStatus(session.status),
          onTap: () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => WalkScreen(sessionId: session.id))),
        ),
      ),
    );
  }
}

class _IncomingTile extends StatelessWidget {
  final WalkSession session;
  final AppUser me;
  const _IncomingTile({required this.session, required this.me});

  @override
  Widget build(BuildContext context) {
    final partner = session.partnerOf(me.uid);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              UserAvatar(name: partner?.name ?? '?'),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(partner?.name ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(
                    'Leaving ${DateFormat.jm().format(session.departAt)} · to ${partner?.destination.label ?? ''}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                ]),
              ),
              const VerifiedBadge(),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () =>
                      runWithProgress(context, () => WalkService.instance.declineProposal(session, me)),
                  child: const Text('Decline'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: () async {
                    final ok = await runWithProgress(context, () async {
                      await WalkService.instance.acceptProposal(session, me);
                      return true;
                    });
                    if (ok == true && context.mounted) {
                      Navigator.push(context,
                          MaterialPageRoute(builder: (_) => WalkScreen(sessionId: session.id)));
                    }
                  },
                  child: const Text('Accept'),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _OutgoingTile extends StatelessWidget {
  final WalkSession session;
  final AppUser me;
  const _OutgoingTile({required this.session, required this.me});

  @override
  Widget build(BuildContext context) {
    final partner = session.partnerOf(me.uid);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: ListTile(
          leading: UserAvatar(name: partner?.name ?? '?'),
          title: Text(partner?.name ?? ''),
          subtitle: const Text('Waiting for them to accept…'),
          trailing: TextButton(
            onPressed: () =>
                runWithProgress(context, () => WalkService.instance.cancelSession(session, me)),
            child: const Text('Withdraw'),
          ),
        ),
      ),
    );
  }
}

class _OpenRequests extends StatelessWidget {
  final AppUser me;
  const _OpenRequests({required this.me});

  @override
  Widget build(BuildContext context) => StreamBuilder<List<WalkRequest>>(
        stream: WalkService.instance.openRequestsStream(me.uid),
        builder: (context, snap) {
          final requests = snap.data ?? const <WalkRequest>[];
          if (requests.isEmpty) return const SizedBox.shrink();
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SectionTitle('Looking for a companion'),
            for (final r in requests)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    leading: CircleAvatar(
                      backgroundColor: AppColors.cardHigh,
                      child: Icon(Icons.travel_explore, color: AppColors.primary),
                    ),
                    title: Text('To ${r.destination.label}',
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text('Leaving ${DateFormat('EEE, h:mm a').format(r.departAt)}'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => MatchesScreen(requestId: r.id))),
                  ),
                ),
              ),
          ]);
        },
      );
}
