import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/app_notification.dart';
import '../models/app_user.dart';
import '../models/place_point.dart';
import '../models/trusted_contact.dart';
import '../models/walk_session.dart';
import '../utils/constants.dart';
import 'db.dart';
import 'location_service.dart';
import 'user_service.dart';
import 'walk_tracker.dart';

/// Result of raising an alert: what was sent and the SMS to offer the user.
class AlertResult {
  final String trackId;
  final PlacePoint? location;
  final int appContactsNotified;
  final List<String> smsNumbers;
  final String smsBody;

  const AlertResult({
    required this.trackId,
    required this.location,
    required this.appContactsNotified,
    required this.smsNumbers,
    required this.smsBody,
  });
}

/// SOS button, automatic arrival alerts and live-location sharing.
class SafetyService {
  SafetyService._();
  static final instance = SafetyService._();

  final _users = UserService.instance;

  /// Raises an SOS: records an alert, flags the live track, notifies the
  /// trusted circle (and walk partner) in-app/push and keeps tracking.
  Future<AlertResult> triggerSos(AppUser me, {WalkSession? session}) =>
      _raise(me, session: session, type: NotificationType.sos);

  /// Sent when the user has not marked "arrived safely" before the deadline.
  Future<AlertResult> sendOverdueAlert(AppUser me, WalkSession session) =>
      _raise(me, session: session, type: NotificationType.overdue);

  Future<AlertResult> _raise(AppUser me, {WalkSession? session, required String type}) async {
    final isSos = type == NotificationType.sos;
    final location = await LocationService.instance.bestEffortPosition();
    final member = session?.me(me.uid);
    final partner = session?.partnerOf(me.uid);

    // Reuse the walk's live track, or open a new one for an SOS outside a walk.
    var trackId = member?.trackId;
    if (trackId == null) {
      final ref = Db.liveTracks.doc();
      await ref.set({
        'ownerUid': me.uid,
        'ownerName': me.name,
        'ownerPhone': me.phone,
        'partnerName': partner?.name ?? '',
        'sessionId': session?.id,
        'status': type,
        'location': location?.toMap(),
        'destination': member?.destination.toMap(),
        'startedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      trackId = ref.id;
    } else {
      await Db.liveTracks.doc(trackId).update({
        'status': type,
        if (location != null) 'location': location.toMap(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }

    await Db.alerts.add({
      'type': type,
      'uid': me.uid,
      'name': me.name,
      'sessionId': session?.id,
      'trackId': trackId,
      'location': location?.toMap(),
      'createdAt': FieldValue.serverTimestamp(),
    });
    if (!isSos && member != null) {
      await Db.walkRequests.doc(member.requestId).update({'overdueAlerted': true});
    }

    final contacts = await _users.getContacts(me.uid);
    final recipients = <String>{
      ...contacts.map((c) => c.linkedUid).whereType<String>(),
      if (partner != null && !partner.arrived) partner.uid,
    };
    final where = location == null ? '' : ' Last location: ${AppConfig.mapsLink(location.lat, location.lng)}';
    await _users.notifyMany(
      recipients,
      type: type,
      title: isSos ? 'SOS from ${me.name}' : '${me.firstName} has not arrived yet',
      body: isSos
          ? '${me.firstName} pressed the emergency button and may need help. Tap to see their live location.'
          : '${me.firstName} did not confirm arriving safely in time. Please check on them.',
      fromUid: me.uid,
      sessionId: session?.id,
      trackId: trackId,
    );

    // Keep streaming the position so contacts can follow in real time.
    final tracker = WalkTracker.instance;
    if (!tracker.isTracking) {
      await tracker.start(uid: me.uid, sessionId: session?.id, trackId: trackId);
    }

    final smsBody = isSos
        ? 'SOS! This is ${me.name}. I feel unsafe and need help.$where '
            'Live location: ${AppConfig.trackingLink(trackId)}'
        : 'Night Owl alert: ${me.name} has not confirmed arriving home safely.$where '
            'Live location: ${AppConfig.trackingLink(trackId)}';

    return AlertResult(
      trackId: trackId,
      location: location,
      appContactsNotified: recipients.length,
      smsNumbers: _phones(contacts),
      smsBody: smsBody,
    );
  }

  /// "I'm safe now": clears the SOS status and lets the circle know.
  Future<void> markSafe(AppUser me, String trackId, {required bool walkStillActive}) async {
    await Db.liveTracks.doc(trackId).update({
      'status': walkStillActive ? 'walking' : 'safe',
      'updatedAt': FieldValue.serverTimestamp(),
    });
    if (!walkStillActive) await WalkTracker.instance.stop();
    final contacts = await _users.linkedContactUids(me.uid);
    await _users.notifyMany(
      contacts,
      type: NotificationType.arrived,
      title: '${me.firstName} is safe',
      body: '${me.firstName} cancelled the emergency alert and marked themselves safe.',
      fromUid: me.uid,
      trackId: trackId,
    );
  }

  String liveLinkMessage(AppUser me, String trackId) =>
      "I'm walking home with Night Owl. Follow my live location: ${AppConfig.trackingLink(trackId)}";

  /// Opens the SMS app with [body] addressed to every contact with a phone.
  Future<bool> sendSms(List<String> numbers, String body) async {
    final uri = Uri.parse('sms:${numbers.join(',')}?body=${Uri.encodeComponent(body)}');
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('Could not open SMS app: $e');
      return false;
    }
  }

  Future<void> shareText(String text) => SharePlus.instance.share(ShareParams(text: text));

  Future<bool> call(String number) =>
      launchUrl(Uri(scheme: 'tel', path: number), mode: LaunchMode.externalApplication);

  List<String> _phones(List<TrustedContact> contacts) =>
      contacts.map((c) => c.phone).where((p) => p.isNotEmpty).toSet().toList();

  Future<List<String>> contactPhones(String uid) async => _phones(await _users.getContacts(uid));
}
