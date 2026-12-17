import '../utils/geo.dart';

/// A named location (start point, destination or live position).
class PlacePoint {
  final double lat;
  final double lng;
  final String address;

  const PlacePoint({required this.lat, required this.lng, this.address = ''});

  factory PlacePoint.fromMap(Map<String, dynamic> map) => PlacePoint(
        lat: (map['lat'] as num).toDouble(),
        lng: (map['lng'] as num).toDouble(),
        address: map['address'] as String? ?? '',
      );

  Map<String, dynamic> toMap() => {'lat': lat, 'lng': lng, 'address': address};

  double distanceTo(PlacePoint other) => Geo.distance(lat, lng, other.lat, other.lng);

  String get label => address.isNotEmpty
      ? address
      : '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}';
}
