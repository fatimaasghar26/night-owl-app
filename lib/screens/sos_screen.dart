import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app_user.dart';
import '../models/walk_session.dart';
import '../services/app_state.dart';
import '../services/safety_service.dart';
import '../utils/constants.dart';
import '../utils/theme.dart';
import '../widgets/common.dart';

/// Raises an SOS and opens the emergency screen. Used by every SOS button.
Future<void> runSos(BuildContext context, AppUser me, {WalkSession? session}) async {
  final result = await runWithProgress(
    context,
    () => SafetyService.instance.triggerSos(me, session: session),
  );
  if (result == null || !context.mounted) return;
  Navigator.push(
    context,
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => SosScreen(result: result, session: session),
    ),
  );
}

/// Shown after an SOS: confirms who was alerted, sends the SMS, offers
/// helplines, and lets the user cancel the alert once safe.
class SosScreen extends StatefulWidget {
  final AlertResult result;
  final WalkSession? session;
  const SosScreen({super.key, required this.result, this.session});

  @override
  State<SosScreen> createState() => _SosScreenState();
}

class _SosScreenState extends State<SosScreen> {
  @override
  void initState() {
    super.initState();
    // Open the SMS composer straight away so contacts without the app are reached too.
    if (widget.result.smsNumbers.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _sendSms());
    }
  }

  void _sendSms() =>
      SafetyService.instance.sendSms(widget.result.smsNumbers, widget.result.smsBody);

  Future<void> _markSafe() async {
    final me = context.read<AppState>().me;
    final walkActive = widget.session?.isActive == true &&
        !(widget.session?.me(me.uid)?.arrived ?? true);
    final ok = await runWithProgress(context, () async {
      await SafetyService.instance
          .markSafe(me, widget.result.trackId, walkStillActive: walkActive);
      return true;
    });
    if (ok == true && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.result;
    final safety = SafetyService.instance;
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.sosBackground,
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(24), children: [
            const SizedBox(height: 12),
            Icon(Icons.emergency_share, size: 72, color: AppColors.danger),
            const SizedBox(height: 16),
            const Text('SOS alert sent',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            Text(
              r.appContactsNotified > 0
                  ? '${r.appContactsNotified} trusted contact(s) were notified with your live location.'
                  : 'No trusted contacts use Night Owl yet. Send the SMS below or call a helpline.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.ink, height: 1.4),
            ),
            if (r.location == null) ...[
              const SizedBox(height: 8),
              Text('Your GPS position could not be determined.',
                  textAlign: TextAlign.center, style: TextStyle(color: AppColors.primary)),
            ],
            const SizedBox(height: 28),
            if (r.smsNumbers.isNotEmpty)
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.danger, foregroundColor: Colors.white),
                onPressed: _sendSms,
                icon: const Icon(Icons.sms),
                label: Text('Text ${r.smsNumbers.length} trusted contact(s)'),
              ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => safety.shareText(r.smsBody),
              icon: const Icon(Icons.share),
              label: const Text('Share my location via…'),
            ),
            const SizedBox(height: 28),
            Text('Emergency helplines',
                style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink)),
            const SizedBox(height: 10),
            Row(children: [
              for (final h in Helpline.all)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(64),
                        side: BorderSide(color: AppColors.danger),
                      ),
                      onPressed: () => safety.call(h.number),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(h.number, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                        Text(h.name, style: const TextStyle(fontSize: 11)),
                      ]),
                    ),
                  ),
                ),
            ]),
            const SizedBox(height: 36),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppColors.safe, foregroundColor: AppColors.onPrimary),
              onPressed: _markSafe,
              icon: const Icon(Icons.check),
              label: const Text("I'm safe now — cancel alert"),
            ),
            const SizedBox(height: 8),
            Text(
              'Your live location keeps being shared until you mark yourself safe.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ]),
        ),
      ),
    );
  }
}
