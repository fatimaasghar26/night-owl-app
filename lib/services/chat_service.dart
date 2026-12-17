import 'package:cloud_firestore/cloud_firestore.dart';

import '../demo/demo_mode.dart';
import '../models/app_notification.dart';
import '../models/app_user.dart';
import '../models/chat_message.dart';
import 'db.dart';
import 'user_service.dart';

/// In-app chat between matched walkers.
class ChatService {
  ChatService._();
  static final instance = ChatService._();

  Stream<List<ChatMessage>> messages(String sessionId) => Db.messages(sessionId)
      .orderBy('createdAt')
      .limitToLast(200)
      .snapshots()
      .map((s) => s.docs.map(ChatMessage.fromDoc).toList());

  Future<void> send({
    required String sessionId,
    required AppUser me,
    required String partnerUid,
    required String text,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    await Db.messages(sessionId).add({
      'senderId': me.uid,
      'senderName': me.name,
      'text': trimmed,
      'createdAt': FieldValue.serverTimestamp(),
    });
    await UserService.instance.notify(
      partnerUid,
      type: NotificationType.message,
      title: me.firstName,
      body: trimmed,
      fromUid: me.uid,
      sessionId: sessionId,
    );
    if (DemoMode.enabled) {
      final partner = await UserService.instance.getUser(partnerUid);
      DemoMode.replyToChat(sessionId, partnerUid, partner?.name ?? '');
    }
  }
}
