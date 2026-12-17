import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/chat_message.dart';
import '../models/walk_session.dart';
import '../services/app_state.dart';
import '../services/chat_service.dart';
import '../services/notification_service.dart';
import '../services/walk_service.dart';
import '../utils/constants.dart';
import '../utils/theme.dart';
import '../widgets/common.dart';
import '../widgets/safety_actions.dart';
import 'walk_screen.dart';

/// Chat with a matched companion to agree on a meeting point.
class ChatScreen extends StatefulWidget {
  final String sessionId;
  const ChatScreen({super.key, required this.sessionId});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _input = TextEditingController();

  @override
  void initState() {
    super.initState();
    NotificationService.instance.activeChatSessionId = widget.sessionId;
  }

  @override
  void dispose() {
    if (NotificationService.instance.activeChatSessionId == widget.sessionId) {
      NotificationService.instance.activeChatSessionId = null;
    }
    _input.dispose();
    super.dispose();
  }

  Future<void> _send(WalkSession session, String text) async {
    final me = context.read<AppState>().me;
    final partner = session.partnerOf(me.uid);
    if (partner == null || text.trim().isEmpty) return;
    _input.clear();
    try {
      await ChatService.instance.send(
        sessionId: session.id,
        me: me,
        partnerUid: partner.uid,
        text: text,
      );
    } catch (e) {
      if (mounted) showSnack(context, 'Message not sent: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AppState>().me;
    return StreamBuilder<WalkSession?>(
      stream: WalkService.instance.sessionStream(widget.sessionId),
      builder: (context, sessionSnap) {
        final session = sessionSnap.data;
        final partner = session?.partnerOf(me.uid);
        final canChat = session != null && session.isOngoing;
        return Scaffold(
          appBar: AppBar(
            titleSpacing: 0,
            title: Row(children: [
              UserAvatar(name: partner?.name ?? '?', radius: 18, color: AppColors.cream),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(partner?.name ?? 'Chat', style: const TextStyle(fontSize: 16)),
                  const Text('Verified companion', style: TextStyle(fontSize: 12, color: Colors.white70)),
                ]),
              ),
            ]),
            actions: [
              IconButton(
                tooltip: 'Open walk map',
                icon: const Icon(Icons.map_outlined),
                onPressed: () {
                  final nav = Navigator.of(context);
                  if (nav.canPop()) {
                    nav.pop();
                  } else {
                    nav.pushReplacement(MaterialPageRoute(
                        builder: (_) => WalkScreen(sessionId: widget.sessionId)));
                  }
                },
              ),
              if (partner != null)
                IconButton(
                  tooltip: 'Report or block',
                  icon: const Icon(Icons.more_vert),
                  onPressed: () async {
                    final blocked = await showSafetyActions(context,
                        me: me, otherUid: partner.uid, otherName: partner.name, sessionId: widget.sessionId);
                    if (blocked && context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
                  },
                ),
            ],
          ),
          body: Column(children: [
            Expanded(
              child: StreamBuilder<List<ChatMessage>>(
                stream: ChatService.instance.messages(widget.sessionId),
                builder: (context, snap) {
                  final messages = snap.data ?? const <ChatMessage>[];
                  if (messages.isEmpty) {
                    return const EmptyState(
                      icon: Icons.forum_outlined,
                      title: 'Say hello',
                      message: 'Agree on where to meet. Pick a well-lit, public spot like a gate or bus stop.',
                    );
                  }
                  return ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.all(12),
                    itemCount: messages.length,
                    itemBuilder: (context, i) {
                      final m = messages[messages.length - 1 - i];
                      return _Bubble(message: m, mine: m.senderId == me.uid);
                    },
                  );
                },
              ),
            ),
            if (canChat) ...[
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final q in quickReplies)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ActionChip(label: Text(q), onPressed: () => _send(session, q)),
                      ),
                  ],
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                  child: Row(children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        textCapitalization: TextCapitalization.sentences,
                        minLines: 1,
                        maxLines: 4,
                        decoration: const InputDecoration(
                          hintText: 'Message',
                          contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        ),
                        onSubmitted: (t) => _send(session, t),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: () => _send(session, _input.text),
                      icon: const Icon(Icons.send),
                    ),
                  ]),
                ),
              ),
            ] else
              SafeArea(
                top: false,
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('This walk has ended. Chat is read-only.',
                      style: TextStyle(color: AppColors.muted)),
                ),
              ),
          ]),
        );
      },
    );
  }
}

class _Bubble extends StatelessWidget {
  final ChatMessage message;
  final bool mine;
  const _Bubble({required this.message, required this.mine});

  @override
  Widget build(BuildContext context) => Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.75),
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          decoration: BoxDecoration(
            color: mine ? AppColors.primary : AppColors.cardHigh,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(mine ? 18 : 4),
              bottomRight: Radius.circular(mine ? 4 : 18),
            ),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(message.text,
                style: TextStyle(color: mine ? AppColors.onPrimary : AppColors.ink, fontSize: 15)),
            const SizedBox(height: 2),
            Text(
              message.createdAt == null ? 'Sending…' : DateFormat.jm().format(message.createdAt!),
              style: TextStyle(
                  fontSize: 10, color: mine ? AppColors.onPrimary.withValues(alpha: 0.6) : AppColors.muted),
            ),
          ]),
        ),
      );
}
