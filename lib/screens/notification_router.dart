import 'package:flutter/material.dart';

import '../models/app_notification.dart';
import 'chat_screen.dart';
import 'matches_screen.dart';
import 'track_screen.dart';
import 'walk_screen.dart';

/// Opens the screen a notification (in-app, local or push) refers to.
void openNotificationTarget(NavigatorState nav, Map<String, dynamic> data) {
  final type = data['type'] as String? ?? '';
  final sessionId = data['sessionId'] as String?;
  final requestId = data['requestId'] as String?;
  final trackId = data['trackId'] as String?;

  Widget? screen;
  switch (type) {
    case NotificationType.message:
      if (sessionId != null) screen = ChatScreen(sessionId: sessionId);
    case NotificationType.matchRequest:
    case NotificationType.matchAccepted:
      if (sessionId != null) screen = WalkScreen(sessionId: sessionId);
    case NotificationType.matchFound:
    case NotificationType.matchDeclined:
      if (requestId != null) screen = MatchesScreen(requestId: requestId);
    case NotificationType.walkStarted:
    case NotificationType.arrived:
    case NotificationType.sos:
    case NotificationType.overdue:
      if (trackId != null) screen = TrackScreen(trackId: trackId);
  }
  if (screen != null) nav.push(MaterialPageRoute(builder: (_) => screen!));
}
