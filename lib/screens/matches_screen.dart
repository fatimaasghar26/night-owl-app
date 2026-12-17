import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/app_user.dart';
import '../models/walk_request.dart';
import '../models/walk_session.dart';
import '../services/app_state.dart';
import '../services/walk_service.dart';
import '../services/moderation_service.dart';
import '../utils/cnic.dart';
import '../utils/geo.dart';
import '../utils/theme.dart';
import '../widgets/animations.dart';
import '../widgets/common.dart';
import '../widgets/safety_actions.dart';
import 'walk_screen.dart';

/// Suggested matches for one of the user's walk requests, updated in real time.
class MatchesScreen extends StatelessWidget {
  final String requestId;
  const MatchesScreen({super.key, required this.requestId});

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AppState>().me;
    return Scaffold(
      appBar: AppBar(title: const Text('Walking companions')),
      body: StreamBuilder<WalkRequest?>(
        stream: WalkService.instance.requestStream(requestId),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final request = snap.data!;
          if (!request.isOpen) return _Closed(request: request);
          return Column(
            children: [
              _RequestHeader(request: request),
              Expanded(
                child: _CandidateList(me: me, mine: request),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _RequestHeader extends StatelessWidget {
  final WalkRequest request;
  const _RequestHeader({required this.request});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.trip_origin, size: 16, color: AppColors.secondary),
                const SizedBox(width: 8),
                Expanded(child: Text(request.start.label, maxLines: 1, overflow: TextOverflow.ellipsis)),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(Icons.flag, size: 16, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(request.destination.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.schedule, size: 16, color: AppColors.muted),
                const SizedBox(width: 8),
                Text(
                  DateFormat('EEE, h:mm a').format(request.departAt),
                  style: TextStyle(color: AppColors.muted),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text('Cancel this walk request?'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep')),
                          FilledButton(
                            onPressed: () => Navigator.pop(c, true),
                            child: const Text('Cancel request'),
                          ),
                        ],
                      ),
                    );
                    if (ok == true) await WalkService.instance.cancelRequest(request.id);
                  },
                  icon: const Icon(Icons.close, size: 18),
                  label: const Text('Cancel'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class _CandidateList extends StatelessWidget {
  final AppUser me;
  final WalkRequest mine;
  const _CandidateList({required this.me, required this.mine});

  @override
  Widget build(BuildContext context) => StreamBuilder<List<WalkSession>>(
    stream: WalkService.instance.mySessionsStream(me.uid),
    builder: (context, sessionsSnap) {
      // Pending proposals by session id (either direction).
      final pending = {
        for (final s in sessionsSnap.data ?? const <WalkSession>[])
          if (s.isProposed) s.id: s,
      };
      return StreamBuilder<Set<String>>(
        stream: ModerationService.instance.blockedUidsStream(me.uid),
        builder: (context, blockedSnap) {
          final blocked = blockedSnap.data ?? const <String>{};
          return StreamBuilder<List<MatchCandidate>>(
            stream: WalkService.instance.candidatesStream(mine),
            builder: (context, snap) {
              if (snap.hasError) {
                return EmptyState(
                  icon: Icons.error_outline,
                  title: 'Could not load matches',
                  message: '${snap.error}',
                );
              }
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final candidates = snap.data!.where((c) => !blocked.contains(c.request.uid)).toList();
              if (candidates.isEmpty) {
                final who = mine.gender == Cnic.female ? 'woman' : 'man';
                return EmptyState(
                  graphic: RadarSearching(color: AppColors.primary),
                  icon: Icons.nights_stay_outlined,
                  title: 'Searching for companions…',
                  message:
                      'No one is heading your way right now. Keep this request open: '
                      "we'll notify you as soon as another verified $who posts a matching walk.",
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                itemCount: candidates.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, i) {
                  final c = candidates[i];
                  final ids = [mine.id, c.request.id]..sort();
                  final sessionId = ids.join('_');
                  final proposal = pending[sessionId];
                  void openWalk() => Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(builder: (_) => WalkScreen(sessionId: sessionId)),
                  );
                  return _CandidateCard(
                    me: me,
                    candidate: c,
                    state: proposal == null
                        ? _RequestState.none
                        : proposal.proposedBy == me.uid
                        ? _RequestState.sentByMe
                        : _RequestState.sentByThem,
                    onRequest: () async {
                      final result = await runWithProgress(
                        context,
                        () => WalkService.instance.proposeWalk(me, mine, c.request),
                      );
                      if (result == null || !context.mounted) return;
                      switch (result) {
                        case ProposeResult.matched:
                        case ProposeResult.theyAskedFirst:
                          showSnack(context, '${c.request.userName} also asked you. You are matched!');
                          openWalk();
                        case ProposeResult.alreadySent:
                          showSnack(context, 'You already asked ${c.request.userName}.');
                        case ProposeResult.sent:
                          showSnack(context, 'Request sent to ${c.request.userName}.');
                      }
                    },
                    onAccept: proposal == null
                        ? null
                        : () async {
                            final ok = await runWithProgress(context, () async {
                              await WalkService.instance.acceptProposal(proposal, me);
                              return true;
                            });
                            if (ok == true && context.mounted) openWalk();
                          },
                    onDecline: proposal == null
                        ? null
                        : () => runWithProgress(
                            context,
                            () => WalkService.instance.declineProposal(proposal, me),
                          ),
                  );
                },
              );
            },
          );
        },
      );
    },
  );
}

/// Where a walk request with this candidate stands.
enum _RequestState { none, sentByMe, sentByThem }

class _CandidateCard extends StatelessWidget {
  final AppUser me;
  final MatchCandidate candidate;
  final _RequestState state;
  final VoidCallback onRequest;
  final VoidCallback? onAccept;
  final VoidCallback? onDecline;
  const _CandidateCard({
    required this.me,
    required this.candidate,
    required this.state,
    required this.onRequest,
    this.onAccept,
    this.onDecline,
  });

  @override
  Widget build(BuildContext context) {
    final r = candidate.request;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                UserAvatar(name: r.userName),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.userName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                      const SizedBox(height: 4),
                      const VerifiedBadge(),
                    ],
                  ),
                ),
                Column(
                  children: [
                    Text(
                      '${candidate.score}%',
                      style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w900, fontSize: 20),
                    ),
                    Text('match', style: TextStyle(color: AppColors.muted, fontSize: 11)),
                  ],
                ),
                SafetyActionsButton(me: me, otherUid: r.uid, otherName: r.userName),
              ],
            ),
            const SizedBox(height: 12),
            _line(Icons.trip_origin, 'Starts ${Geo.formatDistance(candidate.startDistance)} from you'),
            _line(
              Icons.flag_outlined,
              'Destination ${Geo.formatDistance(candidate.destinationDistance)} from yours',
            ),
            _line(
              Icons.schedule,
              'Leaves ${DateFormat.jm().format(r.departAt)}'
              '${candidate.minutesApart == 0 ? ' (same time)' : ' (${candidate.minutesApart} min apart)'}',
            ),
            const SizedBox(height: 12),
            switch (state) {
              _RequestState.sentByMe => const OutlinedButton(
                onPressed: null,
                child: Text('Requested · waiting for reply'),
              ),
              _RequestState.sentByThem => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${r.userName} wants to walk with you',
                    style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(onPressed: onDecline, child: const Text('Decline')),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(onPressed: onAccept, child: const Text('Accept')),
                      ),
                    ],
                  ),
                ],
              ),
              _RequestState.none => FilledButton.icon(
                onPressed: onRequest,
                icon: const Icon(Icons.handshake_outlined),
                label: const Text('Request to walk together'),
              ),
            },
          ],
        ),
      ),
    );
  }

  Widget _line(IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(
      children: [
        Icon(icon, size: 16, color: AppColors.muted),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: TextStyle(color: AppColors.muted)),
        ),
      ],
    ),
  );
}

class _Closed extends StatelessWidget {
  final WalkRequest request;
  const _Closed({required this.request});

  @override
  Widget build(BuildContext context) {
    final hasSession =
        request.sessionId != null && (request.status == 'matched' || request.status == 'active');
    return EmptyState(
      icon: hasSession ? Icons.celebration_outlined : Icons.event_busy,
      title: hasSession ? "You're matched!" : 'This request is closed',
      message: hasSession
          ? 'Chat with your companion to agree on a meeting point, then start the walk.'
          : 'Post a new walk from the home screen whenever you need a companion.',
      action: hasSession
          ? FilledButton(
              onPressed: () => Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => WalkScreen(sessionId: request.sessionId!)),
              ),
              child: const Text('Open walk'),
            )
          : null,
    );
  }
}
