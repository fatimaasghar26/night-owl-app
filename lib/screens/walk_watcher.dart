import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/walk_session.dart';
import '../services/app_state.dart';
import '../services/notification_service.dart';
import '../services/safety_service.dart';
import '../services/walk_service.dart';
import '../services/walk_tracker.dart';
import '../utils/constants.dart';
import '../utils/theme.dart';

/// Always-on (while signed in) supervisor for the user's walks:
///  * starts this device's leg + live tracking when a walk becomes active,
///    even if the partner pressed "Start walk";
///  * resumes tracking after an app restart;
///  * runs the automatic arrival check: when the deadline passes without
///    "Arrived safely", asks "Are you safe?" and alerts the trusted circle
///    if there is no answer.
class WalkWatcher extends StatefulWidget {
  final Widget child;
  const WalkWatcher({super.key, required this.child});

  @override
  State<WalkWatcher> createState() => _WalkWatcherState();
}

class _WalkWatcherState extends State<WalkWatcher> {
  StreamSubscription<List<WalkSession>>? _sub;
  Timer? _timer;
  List<WalkSession> _sessions = const [];
  final Set<String> _beginning = {};
  final Set<String> _prompted = {};
  bool _promptOpen = false;

  @override
  void initState() {
    super.initState();
    final me = context.read<AppState>().me;
    _sub = WalkService.instance.mySessionsStream(me.uid).listen((sessions) {
      _sessions = sessions;
      _sync();
    }, onError: (Object e) => debugPrint('Session watcher error: $e'));
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _checkOverdue());
  }

  @override
  void dispose() {
    _sub?.cancel();
    _timer?.cancel();
    super.dispose();
  }

  Iterable<(WalkSession, String)> _myActiveLegs(String uid) sync* {
    for (final s in _sessions) {
      final m = s.me(uid);
      if (s.isActive && m != null && !m.arrived) yield (s, m.trackId ?? '');
    }
  }

  Future<void> _sync() async {
    if (!mounted || context.read<AppState>().profile == null) return;
    final me = context.read<AppState>().me;
    final tracker = WalkTracker.instance;
    var walkTracked = false;
    for (final (session, trackId) in _myActiveLegs(me.uid)) {
      if (trackId.isEmpty) {
        if (_beginning.add(session.id)) {
          WalkService.instance.beginMyLeg(session, me).catchError((Object e) {
            _beginning.remove(session.id);
            debugPrint('Could not start walk leg: $e');
            return '';
          });
        }
        walkTracked = true;
        break; // one walk at a time
      }
      walkTracked = true;
      if (!tracker.isTrackingFor(sessionId: session.id, trackId: trackId)) {
        await tracker.start(uid: me.uid, sessionId: session.id, trackId: trackId);
      }
      break; // one walk at a time
    }
    // Walk finished elsewhere (e.g. arrived on another screen) — stop tracking.
    if (!walkTracked && tracker.isTracking && tracker.sessionId != null) {
      await tracker.stop();
    }
    _checkOverdue();
  }

  void _checkOverdue() {
    if (_promptOpen || !mounted || context.read<AppState>().profile == null) return;
    final me = context.read<AppState>().me;
    for (final (session, _) in _myActiveLegs(me.uid)) {
      final deadline = session.me(me.uid)?.arrivalDeadline;
      if (deadline == null || DateTime.now().isBefore(deadline)) continue;
      final key = '${session.id}@${deadline.millisecondsSinceEpoch}';
      if (!_prompted.add(key)) continue;
      _askAreYouSafe(session);
      return;
    }
  }

  Future<void> _askAreYouSafe(WalkSession session) async {
    final ctx = NotificationService.instance.navigatorKey.currentContext;
    if (ctx == null) return;
    final appState = context.read<AppState>();
    _promptOpen = true;
    final answer = await showDialog<String>(
      context: ctx,
      barrierDismissible: false,
      builder: (_) => const _SafetyCheckDialog(),
    );
    _promptOpen = false;
    final me = appState.me;
    switch (answer) {
      case 'arrived':
        await WalkService.instance.markArrived(session, me);
      case 'extend':
        await WalkService.instance.extendDeadline(session, me.uid, const Duration(minutes: 15));
      default:
        final result = await SafetyService.instance.sendOverdueAlert(me, session);
        final c = NotificationService.instance.navigatorKey.currentContext;
        if (c != null && c.mounted) {
          ScaffoldMessenger.of(c).showSnackBar(SnackBar(
            content: Text('Arrival alert sent to ${result.appContactsNotified} contact(s).'),
          ));
        }
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// "Are you safe?" prompt with an auto-alert countdown.
class _SafetyCheckDialog extends StatefulWidget {
  const _SafetyCheckDialog();

  @override
  State<_SafetyCheckDialog> createState() => _SafetyCheckDialogState();
}

class _SafetyCheckDialogState extends State<_SafetyCheckDialog> {
  late int _left = AppConfig.safetyPromptTimeout.inSeconds;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_left <= 1) {
        t.cancel();
        Navigator.of(context).pop('alert');
      } else {
        setState(() => _left--);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        icon: Icon(Icons.timer_outlined, color: AppColors.primary, size: 40),
        title: const Text('Are you safe?'),
        content: Text(
          "You haven't marked that you arrived safely. Your trusted contacts will be "
          'alerted automatically in $_left seconds.',
        ),
        actionsOverflowDirection: VerticalDirection.down,
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.safe),
            onPressed: () => Navigator.pop(context, 'arrived'),
            child: const Text("I've arrived safely"),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(context, 'extend'),
            child: const Text("I'm safe, need 15 more minutes"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'alert'),
            child: Text('Alert my contacts now', style: TextStyle(color: AppColors.danger)),
          ),
        ],
      );
}
