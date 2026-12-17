import 'package:flutter/material.dart';

import '../models/app_user.dart';
import '../services/moderation_service.dart';
import '../utils/theme.dart';
import 'common.dart';

/// "⋮" button that opens Report / Block for another user.
class SafetyActionsButton extends StatelessWidget {
  final AppUser me;
  final String otherUid;
  final String otherName;
  final String? sessionId;
  final Color? color;

  const SafetyActionsButton({
    super.key,
    required this.me,
    required this.otherUid,
    required this.otherName,
    this.sessionId,
    this.color,
  });

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Report or block',
        icon: Icon(Icons.more_vert, color: color),
        onPressed: () => showSafetyActions(context,
            me: me, otherUid: otherUid, otherName: otherName, sessionId: sessionId),
      );
}

/// Bottom sheet with Report and Block for [otherName].
/// Returns true if the user blocked them (the caller should leave the screen).
Future<bool> showSafetyActions(
  BuildContext context, {
  required AppUser me,
  required String otherUid,
  required String otherName,
  String? sessionId,
}) async {
  final first = otherName.split(' ').first;
  final choice = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: Icon(Icons.flag_outlined, color: AppColors.primary),
          title: Text('Report $first'),
          subtitle: const Text('Tell our team about a problem with this person'),
          onTap: () => Navigator.pop(c, 'report'),
        ),
        ListTile(
          leading: Icon(Icons.block, color: AppColors.danger),
          title: Text('Block $first', style: TextStyle(color: AppColors.danger)),
          subtitle: const Text("You won't see or be matched with each other again"),
          onTap: () => Navigator.pop(c, 'block'),
        ),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (!context.mounted || choice == null) return false;
  if (choice == 'report') {
    return _report(context, me, otherUid, otherName, sessionId);
  }
  return _confirmBlock(context, me, otherUid, otherName);
}

Future<bool> _confirmBlock(BuildContext context, AppUser me, String otherUid, String otherName) async {
  final first = otherName.split(' ').first;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      icon: Icon(Icons.block, color: AppColors.danger, size: 36),
      title: Text('Block $first?'),
      content: Text(
        'You and $first will no longer see each other\'s walks, be matched, '
        'or be able to send requests, messages or notifications to each other. '
        'Any walk you have planned together will be cancelled.\n\n'
        'You can unblock from Profile → Blocked users.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
          onPressed: () => Navigator.pop(c, true),
          child: const Text('Block'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;
  final done = await runWithProgress(context, () async {
    await ModerationService.instance.block(me, otherUid: otherUid, otherName: otherName);
    return true;
  });
  if (done == true && context.mounted) showSnack(context, '$first has been blocked.');
  return done == true;
}

Future<bool> _report(
    BuildContext context, AppUser me, String otherUid, String otherName, String? sessionId) async {
  final result = await showDialog<_ReportResult>(
    context: context,
    builder: (_) => _ReportDialog(name: otherName),
  );
  if (result == null || !context.mounted) return false;
  final done = await runWithProgress(context, () async {
    await ModerationService.instance.report(
      me,
      reportedUid: otherUid,
      reportedName: otherName,
      reason: result.reason,
      details: result.details,
      sessionId: sessionId,
    );
    if (result.alsoBlock) {
      await ModerationService.instance.block(me, otherUid: otherUid, otherName: otherName);
    }
    return true;
  });
  if (done == true && context.mounted) {
    showSnack(
      context,
      result.alsoBlock
          ? 'Report sent and ${otherName.split(' ').first} blocked. Thank you for keeping Night Owl safe.'
          : 'Report sent. Thank you for keeping Night Owl safe.',
    );
  }
  return done == true && result.alsoBlock;
}

class _ReportResult {
  final String reason;
  final String details;
  final bool alsoBlock;
  const _ReportResult(this.reason, this.details, this.alsoBlock);
}

class _ReportDialog extends StatefulWidget {
  final String name;
  const _ReportDialog({required this.name});

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  String? _reason;
  bool _alsoBlock = true;
  final _details = TextEditingController();

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Report ${widget.name.split(' ').first}'),
        scrollable: true,
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('What happened?', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          RadioGroup<String>(
            groupValue: _reason,
            onChanged: (v) => setState(() => _reason = v),
            child: Column(children: [
              for (final r in reportReasons)
                RadioListTile<String>(
                  value: r,
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(r),
                ),
            ]),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _details,
            maxLines: 3,
            maxLength: 500,
            decoration: const InputDecoration(hintText: 'More details (optional)'),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _alsoBlock,
            onChanged: (v) => setState(() => _alsoBlock = v),
            title: Text('Also block ${widget.name.split(' ').first}'),
          ),
          Text(
            'If you are in danger right now, use the SOS button or call Police 15.',
            style: TextStyle(color: AppColors.danger, fontSize: 12),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: _reason == null
                ? null
                : () => Navigator.pop(context, _ReportResult(_reason!, _details.text, _alsoBlock)),
            child: const Text('Send report'),
          ),
        ],
      );
}
