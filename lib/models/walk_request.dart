import 'package:cloud_firestore/cloud_firestore.dart';

import 'place_point.dart';

/// A posted walk request (walk_requests/{id}). One per user per walk.
class WalkRequest {
  final String id;
  final String uid;
  final String userName;

  /// Walker's gender ('female' | 'male'); only same-gender requests match.
  final String gender;
  final PlacePoint start;
  final PlacePoint destination;
  final DateTime departAt;

  /// 'open' | 'matched' | 'active' | 'completed' | 'cancelled'
  final String status;
  final String? sessionId;
  final DateTime? arrivalDeadline;
  final DateTime? createdAt;

  const WalkRequest({
    required this.id,
    required this.uid,
    required this.userName,
    this.gender = '',
    required this.start,
    required this.destination,
    required this.departAt,
    this.status = 'open',
    this.sessionId,
    this.arrivalDeadline,
    this.createdAt,
  });

  factory WalkRequest.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return WalkRequest(
      id: doc.id,
      uid: d['uid'] as String? ?? '',
      userName: d['userName'] as String? ?? '',
      gender: d['gender'] as String? ?? '',
      start: PlacePoint.fromMap(Map<String, dynamic>.from(d['start'] as Map)),
      destination: PlacePoint.fromMap(Map<String, dynamic>.from(d['destination'] as Map)),
      departAt: (d['departAt'] as Timestamp).toDate(),
      status: d['status'] as String? ?? 'open',
      sessionId: d['sessionId'] as String?,
      arrivalDeadline: (d['arrivalDeadline'] as Timestamp?)?.toDate(),
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  bool get isOpen => status == 'open';
  double get routeLength => start.distanceTo(destination);
}

/// A potential walking companion found by the matcher.
class MatchCandidate {
  final WalkRequest request;
  final double startDistance;
  final double destinationDistance;
  final int minutesApart;

  const MatchCandidate({
    required this.request,
    required this.startDistance,
    required this.destinationDistance,
    required this.minutesApart,
  });

  /// 0-100, higher is a better match.
  int get score {
    final penalty = startDistance / 20 + destinationDistance / 30 + minutesApart;
    return (100 - penalty).clamp(0, 100).round();
  }
}
