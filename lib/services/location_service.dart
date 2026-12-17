import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

import '../demo/demo_mode.dart';
import '../models/place_point.dart';

/// GPS access, permissions and (reverse) geocoding.
class LocationService {
  LocationService._();
  static final instance = LocationService._();

  final Geocoding _geocoding = Geocoding();

  /// In demo builds, read GPS from Android's own LocationManager instead of
  /// Google's fused provider, which avoids Google's location-accuracy consent
  /// prompt on emulators. Real builds keep the fused provider.
  static bool get _useAndroidGps => DemoMode.enabled;

  /// Ensures location services are on and permission is granted.
  /// Throws [LocationFailure] with a user-facing message otherwise.
  Future<void> ensurePermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationFailure('Please turn on location services (GPS).');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      throw const LocationFailure('Location permission is needed to match and track walks.');
    }
    if (permission == LocationPermission.deniedForever) {
      throw const LocationFailure(
          'Location permission was permanently denied. Enable it in system settings.');
    }
  }

  Future<PlacePoint> currentPosition({bool withAddress = false}) async {
    await ensurePermission();
    Position pos;
    try {
      pos = await Geolocator.getCurrentPosition(
        locationSettings: defaultTargetPlatform == TargetPlatform.android
            ? AndroidSettings(
                accuracy: LocationAccuracy.high,
                timeLimit: const Duration(seconds: 15),
                forceLocationManager: _useAndroidGps,
              )
            : const LocationSettings(
                accuracy: LocationAccuracy.high,
                timeLimit: Duration(seconds: 15),
              ),
      ).timeout(const Duration(seconds: 20)); // hard limit: some providers ignore timeLimit
    } on TimeoutException {
      final last = await Geolocator.getLastKnownPosition();
      if (last == null) throw const LocationFailure('Could not get your current location.');
      pos = last;
    }
    final address = withAddress ? await addressFor(pos.latitude, pos.longitude) : '';
    return PlacePoint(lat: pos.latitude, lng: pos.longitude, address: address);
  }

  /// Last known or current position; never throws (used by SOS).
  Future<PlacePoint?> bestEffortPosition() async {
    try {
      return await currentPosition();
    } catch (_) {
      try {
        final last = await Geolocator.getLastKnownPosition();
        return last == null ? null : PlacePoint(lat: last.latitude, lng: last.longitude);
      } catch (_) {
        return null;
      }
    }
  }

  /// Address lookups use the network; on a slow connection they give up
  /// after this long instead of blocking the screen.
  static const _geocodeTimeout = Duration(seconds: 8);

  Future<String> addressFor(double lat, double lng) async {
    try {
      final marks =
          await _geocoding.placemarkFromCoordinates(lat, lng).timeout(_geocodeTimeout);
      if (marks.isEmpty) return '';
      final p = marks.first;
      final parts = <String?>[p.name, p.subLocality, p.locality]
          .whereType<String>()
          .where((s) => s.trim().isNotEmpty)
          .toSet()
          .toList();
      return parts.join(', ');
    } catch (e) {
      debugPrint('Reverse geocoding failed: $e');
      return '';
    }
  }

  /// Address search used by the location picker.
  Future<PlacePoint?> search(String query) async {
    try {
      final results = await _geocoding.locationFromAddress(query).timeout(_geocodeTimeout);
      if (results.isEmpty) return null;
      final loc = results.first;
      final address = await addressFor(loc.latitude, loc.longitude);
      return PlacePoint(
          lat: loc.latitude, lng: loc.longitude, address: address.isEmpty ? query : address);
    } catch (e) {
      debugPrint('Geocoding failed: $e');
      return null;
    }
  }

  /// High-accuracy stream that keeps running in the background during a walk
  /// (Android foreground service / iOS background location).
  Stream<Position> trackingStream() {
    final LocationSettings settings;
    if (defaultTargetPlatform == TargetPlatform.android) {
      settings = AndroidSettings(
        forceLocationManager: _useAndroidGps,
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
        intervalDuration: const Duration(seconds: 5),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'Night Owl walk in progress',
          notificationText: 'Sharing your live location with your walk partner and trusted circle.',
          notificationChannelName: 'Live walk tracking',
          enableWakeLock: true,
          setOngoing: true,
        ),
      );
    } else if (defaultTargetPlatform == TargetPlatform.iOS) {
      settings = AppleSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
        activityType: ActivityType.fitness,
        pauseLocationUpdatesAutomatically: false,
        allowBackgroundLocationUpdates: true,
        showBackgroundLocationIndicator: true,
      );
    } else {
      settings = const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 10);
    }
    return Geolocator.getPositionStream(locationSettings: settings);
  }

  Future<bool> openSettings() => Geolocator.openAppSettings();
}

class LocationFailure implements Exception {
  final String message;
  const LocationFailure(this.message);
  @override
  String toString() => message;
}
