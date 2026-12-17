import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/place_point.dart';
import 'location_service.dart';
import 'walk_service.dart';

/// Streams this device's GPS position to Firestore while a walk (or an SOS)
/// is active. Lives outside any screen so tracking continues while the user
/// is chatting or the app is in the background.
class WalkTracker extends ChangeNotifier {
  WalkTracker._();
  static final instance = WalkTracker._();

  static const _minUploadInterval = Duration(seconds: 4);

  StreamSubscription? _sub;
  String? _uid;
  String? _sessionId;
  String? _trackId;
  DateTime _lastUpload = DateTime.fromMillisecondsSinceEpoch(0);

  final List<PlacePoint> trail = [];
  PlacePoint? lastPosition;
  String? error;

  bool get isTracking => _sub != null;
  String? get sessionId => _sessionId;
  String? get trackId => _trackId;

  bool isTrackingFor({String? sessionId, String? trackId}) =>
      isTracking && _sessionId == sessionId && _trackId == trackId;

  /// Starts (or retargets) tracking. [sessionId] may be null for an SOS
  /// raised outside of a walk, in which case only the live track is updated.
  Future<void> start({required String uid, String? sessionId, String? trackId}) async {
    if (isTrackingFor(sessionId: sessionId, trackId: trackId)) return;
    await stop();
    _uid = uid;
    _sessionId = sessionId;
    _trackId = trackId;
    error = null;
    try {
      await LocationService.instance.ensurePermission();
    } on LocationFailure catch (e) {
      error = e.message;
      notifyListeners();
      return;
    }
    _sub = LocationService.instance.trackingStream().listen(
      (pos) {
        final point = PlacePoint(lat: pos.latitude, lng: pos.longitude);
        lastPosition = point;
        trail.add(point);
        notifyListeners();
        _upload(point);
      },
      onError: (Object e) {
        error = e.toString();
        notifyListeners();
      },
    );
    notifyListeners();
  }

  void _upload(PlacePoint point) {
    final now = DateTime.now();
    if (now.difference(_lastUpload) < _minUploadInterval) return;
    _lastUpload = now;
    WalkService.instance
        .updateLocation(uid: _uid!, point: point, sessionId: _sessionId, trackId: _trackId)
        .catchError((Object e) => debugPrint('Location upload failed: $e'));
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    _sessionId = null;
    _trackId = null;
    trail.clear();
    notifyListeners();
  }
}
