import 'dart:math' as math;

import 'constants.dart';

/// Geo-distance helpers used for route matching, ETA and tracking.
class Geo {
  Geo._();

  static const double _earthRadius = 6371000; // metres

  static double _rad(double deg) => deg * math.pi / 180;

  /// Great-circle distance between two coordinates in metres (haversine).
  static double distance(double lat1, double lng1, double lat2, double lng2) {
    final dLat = _rad(lat2 - lat1);
    final dLng = _rad(lng2 - lng1);
    final a = math.pow(math.sin(dLat / 2), 2) +
        math.cos(_rad(lat1)) * math.cos(_rad(lat2)) * math.pow(math.sin(dLng / 2), 2);
    return 2 * _earthRadius * math.asin(math.sqrt(a));
  }

  static Duration walkingTime(double meters) =>
      Duration(seconds: (meters / AppConfig.walkingSpeedMps).round());

  static String formatDistance(double meters) => meters < 1000
      ? '${meters.round()} m'
      : '${(meters / 1000).toStringAsFixed(1)} km';

  static String formatDuration(Duration d) {
    if (d.inMinutes < 1) return '< 1 min';
    if (d.inHours >= 1) return '${d.inHours} h ${d.inMinutes % 60} min';
    return '${d.inMinutes} min';
  }
}
