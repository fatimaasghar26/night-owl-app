import 'package:cloud_firestore/cloud_firestore.dart';

import 'place_point.dart';

/// Per-participant state inside a walk session.
class SessionMember {
  final String uid;
  final String name;
  final String requestId;
  final PlacePoint start;
  final PlacePoint destination;
  final PlacePoint? location;
  final DateTime? locationUpdatedAt;
  final bool arrived;
  final DateTime? arrivalDeadline;
  final String? trackId;

  const SessionMember({
    required this.uid,
    required this.name,
    required this.requestId,
    required this.start,
    required this.destination,
    this.location,
    this.locationUpdatedAt,
    this.arrived = false,
    this.arrivalDeadline,
    this.trackId,
  });

  factory SessionMember.fromMap(String uid, Map<String, dynamic> m) => SessionMember(
        uid: uid,
        name: m['name'] as String? ?? '',
        requestId: m['requestId'] as String? ?? '',
        start: PlacePoint.fromMap(Map<String, dynamic>.from(m['start'] as Map)),
        destination: PlacePoint.fromMap(Map<String, dynamic>.from(m['destination'] as Map)),
        location: m['location'] is Map
            ? PlacePoint.fromMap(Map<String, dynamic>.from(m['location'] as Map))
            : null,
        locationUpdatedAt: (m['locationUpdatedAt'] as Timestamp?)?.toDate(),
        arrived: m['arrived'] as bool? ?? false,
        arrivalDeadline: (m['arrivalDeadline'] as Timestamp?)?.toDate(),
        trackId: m['trackId'] as String?,
      );

  /// Best known position: live location, otherwise the starting point.
  PlacePoint get position => location ?? start;
}

/// A shared walk between two matched users (walk_sessions/{id}).
class WalkSession {
  final String id;
  final List<String> participants;

  /// 'proposed' | 'matched' | 'active' | 'completed' | 'declined' | 'cancelled'
  final String status;
  final String proposedBy;
  final Map<String, SessionMember> members;
  final DateTime departAt;
  final DateTime? createdAt;
  final DateTime? startedAt;
  final DateTime? completedAt;

  const WalkSession({
    required this.id,
    required this.participants,
    required this.status,
    required this.proposedBy,
    required this.members,
    required this.departAt,
    this.createdAt,
    this.startedAt,
    this.completedAt,
  });

  factory WalkSession.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    final rawMembers = Map<String, dynamic>.from(d['members'] as Map? ?? {});
    return WalkSession(
      id: doc.id,
      participants: List<String>.from(d['participants'] as List? ?? const []),
      status: d['status'] as String? ?? 'proposed',
      proposedBy: d['proposedBy'] as String? ?? '',
      members: rawMembers.map((uid, m) =>
          MapEntry(uid, SessionMember.fromMap(uid, Map<String, dynamic>.from(m as Map)))),
      departAt: (d['departAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
      startedAt: (d['startedAt'] as Timestamp?)?.toDate(),
      completedAt: (d['completedAt'] as Timestamp?)?.toDate(),
    );
  }

  SessionMember? me(String uid) => members[uid];

  SessionMember? partnerOf(String uid) {
    for (final entry in members.entries) {
      if (entry.key != uid) return entry.value;
    }
    return null;
  }

  bool get isProposed => status == 'proposed';
  bool get isMatched => status == 'matched';
  bool get isActive => status == 'active';
  bool get isOngoing => isMatched || isActive;
  bool get isFinished =>
      status == 'completed' || status == 'declined' || status == 'cancelled';
}
