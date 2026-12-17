import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

import '../models/app_notification.dart';
import '../models/app_user.dart';
import '../models/place_point.dart';
import '../models/walk_request.dart';
import '../models/walk_session.dart';
import '../utils/constants.dart';
import '../utils/geo.dart';
import '../utils/matcher.dart';
import 'db.dart';
import 'location_service.dart';
import 'moderation_service.dart';
import 'user_service.dart';

/// Walk requests, route-based matching and shared walk sessions.
class WalkService {
  WalkService._();
  static final instance = WalkService._();

  final _users = UserService.instance;

  // ----------------------------------------------------------------- Requests

  /// Posts a walk request (replacing any previous open one) and notifies
  /// users whose open requests match it.
  Future<String> createRequest({
    required AppUser me,
    required PlacePoint start,
    required PlacePoint destination,
    required DateTime departAt,
  }) async {
    final previous = await Db.walkRequests
        .where('uid', isEqualTo: me.uid)
        .where('status', isEqualTo: 'open')
        .get();
    final batch = Db.fs.batch();
    for (final d in previous.docs) {
      batch.update(d.reference, {'status': 'cancelled'});
    }
    final ref = Db.walkRequests.doc();
    batch.set(ref, {
      'uid': me.uid,
      'userName': me.name,
      'gender': me.gender,
      'start': start.toMap(),
      'destination': destination.toMap(),
      'departAt': Timestamp.fromDate(departAt),
      'status': 'open',
      'sessionId': null,
      'createdAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();

    final mine = WalkRequest(
      id: ref.id,
      uid: me.uid,
      userName: me.name,
      gender: me.gender,
      start: start,
      destination: destination,
      departAt: departAt,
    );
    final blocked = await ModerationService.instance.blockedUids(me.uid);
    final candidates = (await findCandidates(mine)).where((c) => !blocked.contains(c.request.uid)).toList();
    final time = DateFormat.jm().format(departAt);
    await Future.wait(
      candidates.map(
        (c) => _users.notify(
          c.request.uid,
          type: NotificationType.matchFound,
          title: 'New walk buddy nearby',
          body: '${me.firstName} is heading towards ${_short(destination)} around $time.',
          fromUid: me.uid,
          requestId: c.request.id,
        ),
      ),
    );
    return ref.id;
  }

  Stream<WalkRequest?> requestStream(String id) =>
      Db.walkRequests.doc(id).snapshots().map((d) => d.exists ? WalkRequest.fromDoc(d) : null);

  Stream<List<WalkRequest>> openRequestsStream(String uid) => Db.walkRequests
      .where('uid', isEqualTo: uid)
      .where('status', isEqualTo: 'open')
      .snapshots()
      .map((s) => s.docs.map(WalkRequest.fromDoc).toList()..sort((a, b) => a.departAt.compareTo(b.departAt)));

  Future<void> cancelRequest(String id) => Db.walkRequests.doc(id).update({'status': 'cancelled'});

  // ----------------------------------------------------------------- Matching

  Query<Map<String, dynamic>> _candidateQuery(WalkRequest mine) {
    const window = Duration(minutes: AppConfig.timeWindowMinutes);
    return Db.walkRequests
        .where('status', isEqualTo: 'open')
        .where('gender', isEqualTo: mine.gender)
        .where('departAt', isGreaterThanOrEqualTo: Timestamp.fromDate(mine.departAt.subtract(window)))
        .where('departAt', isLessThanOrEqualTo: Timestamp.fromDate(mine.departAt.add(window)));
  }

  /// Live list of matching walkers; updates as new requests are posted.
  Stream<List<MatchCandidate>> candidatesStream(WalkRequest mine) =>
      _candidateQuery(mine).snapshots().map((s) => rankMatches(mine, s.docs.map(WalkRequest.fromDoc)));

  Future<List<MatchCandidate>> findCandidates(WalkRequest mine) async {
    final s = await _candidateQuery(mine).get();
    return rankMatches(mine, s.docs.map(WalkRequest.fromDoc));
  }

  // ----------------------------------------------------------------- Sessions

  Stream<WalkSession?> sessionStream(String id) =>
      Db.sessions.doc(id).snapshots().map((d) => d.exists ? WalkSession.fromDoc(d) : null);

  /// All sessions the user took part in, newest first (history + live state).
  Stream<List<WalkSession>> mySessionsStream(String uid) => Db.sessions
      .where('participants', arrayContains: uid)
      .orderBy('createdAt', descending: true)
      .limit(50)
      .snapshots()
      .map((s) => s.docs.map(WalkSession.fromDoc).toList());

  Map<String, dynamic> _memberData(WalkRequest r) => {
    'name': r.userName,
    'requestId': r.id,
    'start': r.start.toMap(),
    'destination': r.destination.toMap(),
    'arrived': false,
  };

  /// Asks the owner of [other] to walk together. The session id is derived
  /// from both request ids so the same pair can never be proposed twice.
  ///
  /// If [other] has already asked us (including when both tap "Request" at the
  /// same moment), asking back counts as accepting: the walk is matched.
  Future<ProposeResult> proposeWalk(AppUser me, WalkRequest mine, WalkRequest other) async {
    if (mine.gender.isEmpty || other.gender != mine.gender) {
      throw const WalkFailure('You can only walk with companions of the same gender.');
    }
    if ((await ModerationService.instance.blockedUids(me.uid)).contains(other.uid)) {
      throw const WalkFailure("You can't send a walk request to this person.");
    }
    final ids = [mine.id, other.id]..sort();
    final ref = Db.sessions.doc(ids.join('_'));
    final outcome = await Db.fs.runTransaction<ProposeResult>((tx) async {
      final snap = await tx.get(ref);
      if (snap.exists) {
        final status = snap.data()?['status'];
        if (status == 'matched' || status == 'active') return ProposeResult.matched;
        if (status == 'proposed') {
          return snap.data()?['proposedBy'] == me.uid
              ? ProposeResult.alreadySent
              : ProposeResult.theyAskedFirst;
        }
      }
      tx.set(ref, {
        'participants': [me.uid, other.uid],
        'status': 'proposed',
        'proposedBy': me.uid,
        'departAt': Timestamp.fromDate(mine.departAt),
        'createdAt': FieldValue.serverTimestamp(),
        'members': {me.uid: _memberData(mine), other.uid: _memberData(other)},
      });
      return ProposeResult.sent;
    });
    if (outcome == ProposeResult.theyAskedFirst) {
      // They already asked us: our request is a yes, so accept theirs.
      await acceptProposal(WalkSession.fromDoc(await ref.get()), me);
      return ProposeResult.matched;
    }
    if (outcome == ProposeResult.sent) {
      await _users.notify(
        other.uid,
        type: NotificationType.matchRequest,
        title: '${me.firstName} wants to walk with you',
        body:
            'Heading to ${_short(mine.destination)} at ${DateFormat.jm().format(mine.departAt)}. '
            'Tap to accept.',
        fromUid: me.uid,
        sessionId: ref.id,
      );
    }
    return outcome;
  }

  /// Accepts a proposal; both requests must still be open.
  Future<void> acceptProposal(WalkSession session, AppUser me) async {
    final requestRefs = session.members.values.map((m) => Db.walkRequests.doc(m.requestId)).toList();
    await Db.fs.runTransaction((tx) async {
      final genders = <String>{};
      for (final r in requestRefs) {
        final snap = await tx.get(r);
        if (!snap.exists || snap.data()?['status'] != 'open') {
          throw const WalkFailure('This walk is no longer available. One of you already found a match.');
        }
        genders.add(snap.data()?['gender'] as String? ?? '');
      }
      if (genders.length != 1 || genders.first.isEmpty) {
        throw const WalkFailure('You can only walk with companions of the same gender.');
      }
      for (final r in requestRefs) {
        tx.update(r, {'status': 'matched', 'sessionId': session.id});
      }
      tx.update(Db.sessions.doc(session.id), {
        'status': 'matched',
        'matchedAt': FieldValue.serverTimestamp(),
      });
    });
    await _users.notify(
      session.proposedBy,
      type: NotificationType.matchAccepted,
      title: "It's a match!",
      body: '${me.firstName} accepted your walk. Chat to agree on a meeting point.',
      fromUid: me.uid,
      sessionId: session.id,
    );
  }

  Future<void> declineProposal(WalkSession session, AppUser me) async {
    await Db.sessions.doc(session.id).update({'status': 'declined'});
    await _users.notify(
      session.proposedBy,
      type: NotificationType.matchDeclined,
      title: 'Walk request declined',
      body: '${me.firstName} can\'t walk this time. Other matches may still be available.',
      fromUid: me.uid,
      requestId: session.me(session.proposedBy)?.requestId,
    );
  }

  /// Cancels a matched (not yet started) walk and re-opens both requests.
  Future<void> cancelSession(WalkSession session, AppUser me) async {
    final batch = Db.fs.batch();
    batch.update(Db.sessions.doc(session.id), {'status': 'cancelled'});
    for (final m in session.members.values) {
      batch.update(Db.walkRequests.doc(m.requestId), {'status': 'open', 'sessionId': null});
    }
    await batch.commit();
    final partner = session.partnerOf(me.uid);
    if (partner != null) {
      await _users.notify(
        partner.uid,
        type: NotificationType.matchDeclined,
        title: 'Walk cancelled',
        body: '${me.firstName} cancelled the walk. Your request is open again.',
        fromUid: me.uid,
        requestId: partner.requestId,
      );
    }
  }

  /// Starts the walk for both participants (each device then begins its own leg).
  Future<void> startWalk(WalkSession session, AppUser me) async {
    if (session.isMatched) {
      await Db.sessions.doc(session.id).update({
        'status': 'active',
        'startedAt': FieldValue.serverTimestamp(),
      });
    }
  }

  final Map<String, Future<String>> _legs = {};

  /// Begins live tracking for this user: creates their public live-track
  /// document, sets the arrival deadline and alerts the trusted circle.
  /// Safe to call repeatedly (from the walk screen and the background
  /// watcher); concurrent or repeated calls share a single result.
  Future<String> beginMyLeg(WalkSession session, AppUser me) {
    final existing = session.me(me.uid)?.trackId;
    if (existing != null) return Future.value(existing);
    return _legs[session.id] ??= _beginMyLeg(session, me).catchError((Object e) {
      _legs.remove(session.id);
      throw e;
    });
  }

  Future<String> _beginMyLeg(WalkSession session, AppUser me) async {
    final member = session.me(me.uid);
    if (member == null) throw const WalkFailure('You are not part of this walk.');

    final here = await LocationService.instance.bestEffortPosition() ?? member.start;
    final remaining = here.distanceTo(member.destination);
    final expected = Geo.walkingTime(remaining) * 1.3 + AppConfig.arrivalGrace;
    final deadline = DateTime.now().add(expected);
    final partner = session.partnerOf(me.uid);

    final trackRef = Db.liveTracks.doc();
    final batch = Db.fs.batch();
    batch.set(trackRef, {
      'ownerUid': me.uid,
      'ownerName': me.name,
      'ownerPhone': me.phone,
      'partnerName': partner?.name ?? '',
      'sessionId': session.id,
      'status': 'walking',
      'start': member.start.toMap(),
      'destination': member.destination.toMap(),
      'location': here.toMap(),
      'expectedArrivalAt': Timestamp.fromDate(deadline),
      'startedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.update(Db.sessions.doc(session.id), {
      'members.${me.uid}.trackId': trackRef.id,
      'members.${me.uid}.arrivalDeadline': Timestamp.fromDate(deadline),
      'members.${me.uid}.location': here.toMap(),
      'members.${me.uid}.locationUpdatedAt': FieldValue.serverTimestamp(),
    });
    batch.update(Db.walkRequests.doc(member.requestId), {
      'status': 'active',
      'arrivalDeadline': Timestamp.fromDate(deadline),
      'overdueAlerted': false,
      'trackId': trackRef.id,
    });
    await batch.commit();

    final contacts = await _users.linkedContactUids(me.uid);
    await _users.notifyMany(
      contacts,
      type: NotificationType.walkStarted,
      title: '${me.firstName} started a walk',
      body:
          'Walking with ${partner?.name ?? 'a verified companion'} to '
          '${_short(member.destination)}. Tap to watch live.',
      fromUid: me.uid,
      sessionId: session.id,
      trackId: trackRef.id,
    );
    return trackRef.id;
  }

  /// Pushes a GPS fix to the session (for the partner) and the live track (for contacts).
  Future<void> updateLocation({
    required String uid,
    required PlacePoint point,
    String? sessionId,
    String? trackId,
  }) async {
    final batch = Db.fs.batch();
    if (sessionId != null) {
      batch.update(Db.sessions.doc(sessionId), {
        'members.$uid.location': point.toMap(),
        'members.$uid.locationUpdatedAt': FieldValue.serverTimestamp(),
      });
    }
    if (trackId != null) {
      batch.update(Db.liveTracks.doc(trackId), {
        'location': point.toMap(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }

  Future<void> markArrived(WalkSession session, AppUser me) async {
    final member = session.me(me.uid);
    if (member == null) return;
    final partner = session.partnerOf(me.uid);
    final everyoneArrived = partner == null || partner.arrived;

    final batch = Db.fs.batch();
    batch.update(Db.sessions.doc(session.id), {
      'members.${me.uid}.arrived': true,
      'members.${me.uid}.arrivedAt': FieldValue.serverTimestamp(),
      if (everyoneArrived) 'status': 'completed',
      if (everyoneArrived) 'completedAt': FieldValue.serverTimestamp(),
    });
    batch.update(Db.walkRequests.doc(member.requestId), {'status': 'completed'});
    if (member.trackId != null) {
      batch.update(Db.liveTracks.doc(member.trackId!), {
        'status': 'arrived',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    batch.update(Db.users.doc(me.uid), {'walksCompleted': FieldValue.increment(1)});
    await batch.commit();

    final recipients = [
      ...await _users.linkedContactUids(me.uid),
      if (partner != null && !partner.arrived) partner.uid,
    ];
    await _users.notifyMany(
      recipients,
      type: NotificationType.arrived,
      title: '${me.firstName} arrived safely',
      body: '${me.firstName} reached ${_short(member.destination)}.',
      fromUid: me.uid,
      sessionId: session.id,
      trackId: member.trackId,
    );
  }

  /// "I'm safe, I need more time" — pushes the arrival deadline forward.
  Future<void> extendDeadline(WalkSession session, String uid, Duration by) async {
    final member = session.me(uid);
    if (member == null) return;
    final deadline = Timestamp.fromDate(DateTime.now().add(by));
    final batch = Db.fs.batch();
    batch.update(Db.sessions.doc(session.id), {'members.$uid.arrivalDeadline': deadline});
    batch.update(Db.walkRequests.doc(member.requestId), {
      'arrivalDeadline': deadline,
      'overdueAlerted': false,
    });
    if (member.trackId != null) {
      batch.update(Db.liveTracks.doc(member.trackId!), {'expectedArrivalAt': deadline, 'status': 'walking'});
    }
    await batch.commit();
  }

  static String _short(PlacePoint p) {
    final label = p.label;
    return label.length > 40 ? '${label.substring(0, 40)}…' : label;
  }
}

/// What happened when the user tapped "Request to walk together".
enum ProposeResult {
  /// A new request was sent and the other person was notified.
  sent,

  /// This user had already sent a request to this person.
  alreadySent,

  /// Internal: the other person had asked first (turned into [matched]).
  theyAskedFirst,

  /// Both want to walk: the walk is matched.
  matched,
}

class WalkFailure implements Exception {
  final String message;
  const WalkFailure(this.message);
  @override
  String toString() => message;
}
