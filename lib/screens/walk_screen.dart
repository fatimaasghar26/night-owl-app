import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/app_user.dart';
import '../models/place_point.dart';
import '../models/walk_session.dart';
import '../services/app_state.dart';
import '../services/safety_service.dart';
import '../services/walk_service.dart';
import '../services/walk_tracker.dart';
import '../utils/geo.dart';
import '../utils/theme.dart';
import '../widgets/animations.dart';
import '../widgets/common.dart';
import '../widgets/map_utils.dart';
import '../widgets/sos_button.dart';
import '../widgets/safety_actions.dart';
import 'chat_screen.dart';
import 'sos_screen.dart';

/// A walk session in every state: request → matched (chat, start) →
/// active (live map, ETA, SOS, "Arrived safely") → completed.
class WalkScreen extends StatelessWidget {
  final String sessionId;

  /// The walk as the previous screen already knows it. Shown straight away
  /// (instead of a spinner) while the live copy loads, so the avatar
  /// [Hero] animation has somewhere to land.
  final WalkSession? initial;

  /// When set, the partner's avatar flies in from the previous screen.
  final String? avatarHeroTag;

  const WalkScreen({super.key, required this.sessionId, this.initial, this.avatarHeroTag});

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AppState>().me;
    return StreamBuilder<WalkSession?>(
      stream: WalkService.instance.sessionStream(sessionId),
      initialData: initial,
      builder: (context, snap) {
        if (!snap.hasData) {
          return Scaffold(
            appBar: AppBar(),
            body: snap.connectionState == ConnectionState.waiting
                ? const Center(child: CircularProgressIndicator())
                : EmptyState(
                    icon: Icons.search_off, title: 'Walk not found', message: 'It may have been removed.'),
          );
        }
        final session = snap.data!;
        final partner = session.partnerOf(me.uid);
        return Scaffold(
          appBar: AppBar(
            title: Text(partner == null ? 'Walk' : 'Walk with ${partner.name.split(' ').first}'),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Center(child: StatusChip.forStatus(session.status, onDark: true)),
              ),
              if (partner != null)
                IconButton(
                  tooltip: 'Report or block',
                  icon: const Icon(Icons.more_vert),
                  onPressed: () async {
                    final blocked = await showSafetyActions(context,
                        me: me, otherUid: partner.uid, otherName: partner.name, sessionId: session.id);
                    if (blocked && context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
                  },
                ),
            ],
          ),
          body: _WalkBody(session: session, me: me, avatarHeroTag: avatarHeroTag),
        );
      },
    );
  }
}

class _WalkBody extends StatefulWidget {
  final WalkSession session;
  final AppUser me;
  final String? avatarHeroTag;
  const _WalkBody({required this.session, required this.me, this.avatarHeroTag});

  @override
  State<_WalkBody> createState() => _WalkBodyState();
}

class _WalkBodyState extends State<_WalkBody> {
  final _map = MapController();
  bool _mapReady = false;

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  WalkSession get s => widget.session;
  AppUser get me => widget.me;

  void _fit(PlacePoint myPos) {
    final partner = s.partnerOf(me.uid);
    final mine = s.me(me.uid);
    final pts = <LatLng>[
      toLatLng(myPos),
      if (partner != null) toLatLng(partner.position),
      if (mine != null) toLatLng(mine.destination),
    ];
    if (_mapReady) fitPoints(_map, pts);
  }

  Future<void> _startWalk() async {
    await runWithProgress(context, () async {
      await WalkService.instance.startWalk(s, me);
      final trackId = await WalkService.instance.beginMyLeg(s, me);
      await WalkTracker.instance.start(uid: me.uid, sessionId: s.id, trackId: trackId);
    });
  }

  Future<void> _arrived() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        icon: Icon(Icons.home_rounded, color: AppColors.safe, size: 40),
        title: const Text('Arrived safely?'),
        content: const Text('Your trusted circle and walk partner will be told you are home.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Not yet')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.safe),
            onPressed: () => Navigator.pop(c, true),
            child: const Text("Yes, I'm home"),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final done = await runWithProgress(context, () async {
      await WalkService.instance.markArrived(s, me);
      await WalkTracker.instance.stop();
      return true;
    });
    if (done == true && mounted) {
      await showSuccessCheck(context,
          title: 'Home safe!',
          message: 'Your trusted circle and walk partner have been told.',
          color: AppColors.safe);
    }
  }

  Future<void> _shareLink() async {
    final trackId = s.me(me.uid)?.trackId;
    if (trackId == null) return;
    final safety = SafetyService.instance;
    final message = safety.liveLinkMessage(me, trackId);
    final phones = await safety.contactPhones(me.uid);
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const ListTile(
            title: Text('Share your live location', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('Anyone with the link can follow this walk until you arrive.'),
          ),
          ListTile(
            enabled: phones.isNotEmpty,
            leading: const Icon(Icons.sms_outlined),
            title: const Text('Text my trusted circle'),
            subtitle: Text(phones.isEmpty ? 'Add contacts with phone numbers first' : '${phones.length} contact(s)'),
            onTap: () {
              Navigator.pop(c);
              safety.sendSms(phones, message);
            },
          ),
          ListTile(
            leading: const Icon(Icons.share_outlined),
            title: const Text('Share via…'),
            onTap: () {
              Navigator.pop(c);
              safety.shareText(message);
            },
          ),
        ]),
      ),
    );
  }

  void _openChat() => Navigator.push(
      context, MaterialPageRoute(builder: (_) => ChatScreen(sessionId: s.id)));

  @override
  Widget build(BuildContext context) {
    final tracker = context.watch<WalkTracker>();
    final mine = s.me(me.uid);
    final partner = s.partnerOf(me.uid);
    if (mine == null) {
      return const EmptyState(
          icon: Icons.lock_outline, title: 'Not your walk', message: 'You are not part of this walk.');
    }
    final tracking = tracker.isTrackingFor(sessionId: s.id, trackId: mine.trackId);
    final myPos = (tracking ? tracker.lastPosition : null) ?? mine.position;

    final markers = <Marker>[
      if (partner != null && partner.destination.distanceTo(mine.destination) > 50)
        pinMarker(toLatLng(partner.destination),
            color: MapColors.partnerDestination,
            icon: Icons.flag_circle,
            label: "${partner.name}'s destination"),
      pinMarker(toLatLng(mine.destination),
          color: MapColors.destination,
          icon: Icons.flag_circle,
          label: 'Your destination: ${mine.destination.label}'),
    ];
    // The partner's marker is drawn by a GlidingMarkerLayer so it slides
    // smoothly between GPS updates instead of jumping.
    final partnerInitials = partner == null ? null : AppUser.initialsOf(partner.name);
    final partnerLabel = partner == null
        ? null
        : partner.locationUpdatedAt == null
            ? '${partner.name} (starting point)'
            : '${partner.name}, updated ${DateFormat.jms().format(partner.locationUpdatedAt!)}';
    Marker partnerMarker(LatLng point) =>
        personMarker(point, color: MapColors.partner, initials: partnerInitials, label: partnerLabel);
    markers.add(personMarker(toLatLng(myPos), color: MapColors.me, label: 'You'));
    final polylines = <Polyline>[
      Polyline(
        points: [toLatLng(myPos), toLatLng(mine.destination)],
        color: MapColors.route.withValues(alpha: 0.6),
        strokeWidth: 3,
        pattern: StrokePattern.dashed(segments: [12, 8]),
      ),
      if (tracking && tracker.trail.length > 1)
        Polyline(
          points: tracker.trail.map(toLatLng).toList(),
          color: MapColors.me,
          strokeWidth: 5,
        ),
    ];

    return Column(children: [
      Expanded(
        child: Stack(children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: toLatLng(myPos),
              initialZoom: 15,
              backgroundColor: AppColors.cream,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
              onMapReady: () {
                _mapReady = true;
                _fit(myPos);
              },
            ),
            children: [
              const NightOwlTiles(),
              PolylineLayer(polylines: polylines),
              MarkerLayer(markers: markers),
              if (partner != null)
                GlidingMarkerLayer(point: toLatLng(partner.position), builder: partnerMarker),
              const MapAttribution(),
            ],
          ),
          Positioned(
            left: 12,
            bottom: 12,
            child: FloatingActionButton.small(
              heroTag: 'fit',
              backgroundColor: AppColors.cardHigh,
              onPressed: () => _fit(myPos),
              child: Icon(Icons.center_focus_strong, color: AppColors.primary),
            ),
          ),
          if (s.isOngoing && !mine.arrived)
            Positioned(
              right: 12,
              top: 12,
              child: SosButton(size: 68, onTriggered: () => runSos(context, me, session: s)),
            ),
          if (tracker.error != null && s.isActive)
            Positioned(
              left: 12,
              right: 92,
              top: 12,
              child: Card(
                color: AppColors.danger.withValues(alpha: 0.9),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text(tracker.error!, style: TextStyle(fontSize: 12, color: AppColors.cream)),
                ),
              ),
            ),
        ]),
      ),
      _Panel(
        session: s,
        me: me,
        myPos: myPos,
        onStart: _startWalk,
        onArrived: _arrived,
        onShare: _shareLink,
        onChat: _openChat,
        avatarHeroTag: widget.avatarHeroTag,
      ),
    ]);
  }
}

class _Panel extends StatelessWidget {
  final WalkSession session;
  final AppUser me;
  final PlacePoint myPos;
  final VoidCallback onStart;
  final VoidCallback onArrived;
  final VoidCallback onShare;
  final VoidCallback onChat;
  final String? avatarHeroTag;

  const _Panel({
    required this.session,
    required this.me,
    required this.myPos,
    required this.onStart,
    required this.onArrived,
    required this.onShare,
    required this.onChat,
    this.avatarHeroTag,
  });

  @override
  Widget build(BuildContext context) {
    final mine = session.me(me.uid)!;
    final partner = session.partnerOf(me.uid);
    final remaining = myPos.distanceTo(mine.destination);
    final apart = partner == null ? null : myPos.distanceTo(partner.position);

    final children = <Widget>[
      if (partner != null)
        Row(children: [
          heroAvatar(avatarHeroTag, UserAvatar(name: partner.name, color: AppColors.secondary)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(partner.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              const SizedBox(height: 4),
              const VerifiedBadge(),
            ]),
          ),
          if (session.isOngoing)
            IconButton.filledTonal(
              tooltip: 'Chat',
              onPressed: onChat,
              icon: const Icon(Icons.chat_bubble_outline),
            ),
        ]),
      const SizedBox(height: 14),
    ];

    switch (session.status) {
      case 'proposed':
        final incoming = session.proposedBy != me.uid;
        children.addAll([
          Text(
            incoming
                ? '${partner?.name ?? 'Someone'} wants to walk with you, leaving ${DateFormat.jm().format(session.departAt)}.'
                : 'Waiting for ${partner?.name ?? 'them'} to accept your request…',
            style: TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 12),
          if (incoming)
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
                  onPressed: () =>
                      runWithProgress(context, () => WalkService.instance.acceptProposal(session, me)),
                  child: const Text('Accept'),
                ),
              ),
            ])
          else
            OutlinedButton(
              onPressed: () =>
                  runWithProgress(context, () => WalkService.instance.cancelSession(session, me)),
              child: const Text('Withdraw request'),
            ),
        ]);
      case 'matched':
        children.addAll([
          Text(
            'Use the chat to agree on a meeting point. When you are together, start the walk '
            'to share live locations with each other and your trusted circle.',
            style: TextStyle(color: AppColors.muted, height: 1.35),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: onChat,
                icon: const Icon(Icons.chat_bubble_outline),
                label: const Text('Chat'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                onPressed: onStart,
                icon: const Icon(Icons.directions_walk),
                label: const Text('Start walk'),
              ),
            ),
          ]),
          TextButton(
            onPressed: () => runWithProgress(context, () => WalkService.instance.cancelSession(session, me)),
            child: Text('Cancel walk', style: TextStyle(color: AppColors.muted)),
          ),
        ]);
      case 'active':
        if (mine.arrived) {
          children.add(_Notice(
            icon: Icons.home_rounded,
            color: AppColors.safe,
            text: "You've arrived safely. ${partner?.name.split(' ').first ?? 'Your partner'} is still on the way.",
          ));
        } else {
          children.addAll([
            Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
              _Metric(label: 'To destination', value: Geo.formatDistance(remaining)),
              _Metric(label: 'ETA', value: Geo.formatDuration(Geo.walkingTime(remaining))),
              if (apart != null) _Metric(label: 'From partner', value: Geo.formatDistance(apart)),
            ]),
            if (mine.arrivalDeadline != null) ...[
              const SizedBox(height: 10),
              _DeadlineText(deadline: mine.arrivalDeadline!),
            ],
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: mine.trackId == null ? null : onShare,
                  icon: const Icon(Icons.share_location),
                  label: const Text('Share live'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: AppColors.safe, foregroundColor: AppColors.onPrimary),
                  onPressed: onArrived,
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('Arrived safely'),
                ),
              ),
            ]),
          ]);
        }
      case 'completed':
        children.add(_Notice(
          icon: Icons.verified_user,
          color: AppColors.safe,
          text: 'Walk completed${session.completedAt == null ? '' : ' at ${DateFormat.jm().format(session.completedAt!)}'}. '
              'Everyone arrived safely.',
        ));
      default:
        children.add(_Notice(
          icon: Icons.cancel_outlined,
          color: AppColors.muted,
          text: session.status == 'declined' ? 'This walk request was declined.' : 'This walk was cancelled.',
        ));
    }

    return Material(
      color: AppColors.card,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children),
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  final String label;
  final String value;
  const _Metric({required this.label, required this.value});

  @override
  Widget build(BuildContext context) => Column(children: [
        Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(color: AppColors.muted, fontSize: 12)),
      ]);
}

class _Notice extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;
  const _Notice({required this.icon, required this.color, required this.text});

  @override
  Widget build(BuildContext context) => Row(children: [
        Icon(icon, color: color, size: 32),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: const TextStyle(height: 1.35))),
      ]);
}

/// Live countdown to the automatic arrival check.
class _DeadlineText extends StatefulWidget {
  final DateTime deadline;
  const _DeadlineText({required this.deadline});

  @override
  State<_DeadlineText> createState() => _DeadlineTextState();
}

class _DeadlineTextState extends State<_DeadlineText> {
  late final Timer _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = widget.deadline.difference(DateTime.now());
    final overdue = left.isNegative;
    final mm = left.inMinutes.abs().toString().padLeft(2, '0');
    final ss = (left.inSeconds.abs() % 60).toString().padLeft(2, '0');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: (overdue ? AppColors.danger : AppColors.primary).withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: [
        Icon(Icons.timer_outlined, size: 18, color: overdue ? AppColors.danger : AppColors.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            overdue
                ? 'Arrival check overdue by $mm:$ss — confirm you are safe'
                : 'Arrival check in $mm:$ss (by ${DateFormat.jm().format(widget.deadline)})',
            style: const TextStyle(fontSize: 13),
          ),
        ),
      ]),
    );
  }
}
