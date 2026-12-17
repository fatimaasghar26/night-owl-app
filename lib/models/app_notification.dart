import 'package:cloud_firestore/cloud_firestore.dart';

/// Notification types delivered through users/{uid}/notifications.
class NotificationType {
  NotificationType._();
  static const matchFound = 'match_found';
  static const matchRequest = 'match_request';
  static const matchAccepted = 'match_accepted';
  static const matchDeclined = 'match_declined';
  static const message = 'message';
  static const walkStarted = 'walk_started';
  static const arrived = 'arrived';
  static const sos = 'sos';
  static const overdue = 'overdue';

  static bool isSafety(String type) => type == sos || type == overdue;
}

/// An in-app notification. The Cloud Function in /functions mirrors each new
/// document to FCM so it also arrives as a push notification when the app is closed.
class AppNotification {
  final String id;
  final String type;
  final String title;
  final String body;
  final String? fromUid;
  final String? sessionId;
  final String? requestId;
  final String? trackId;
  final bool read;
  final DateTime? createdAt;

  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    this.fromUid,
    this.sessionId,
    this.requestId,
    this.trackId,
    this.read = false,
    this.createdAt,
  });

  factory AppNotification.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return AppNotification(
      id: doc.id,
      type: d['type'] as String? ?? '',
      title: d['title'] as String? ?? '',
      body: d['body'] as String? ?? '',
      fromUid: d['fromUid'] as String?,
      sessionId: d['sessionId'] as String?,
      requestId: d['requestId'] as String?,
      trackId: d['trackId'] as String?,
      read: d['read'] as bool? ?? false,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  /// Routing data passed through local / push notification taps.
  Map<String, String> toPayload() => {
        'type': type,
        'sessionId': ?sessionId,
        'requestId': ?requestId,
        'trackId': ?trackId,
      };
}
