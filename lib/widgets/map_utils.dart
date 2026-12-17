import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/place_point.dart';
import '../utils/theme.dart';

// Maps use OpenStreetMap data through flutter_map: free, no API key or
// billing. The device's position itself still comes from geolocator.

LatLng toLatLng(PlacePoint p) => LatLng(p.lat, p.lng);

/// COMSATS Wah Campus, used before a GPS fix is available.
const defaultCameraTarget = LatLng(33.7463, 72.7867);

/// Standard OpenStreetMap tiles (free, no key). OSM's tile policy asks apps
/// to identify themselves, which userAgentPackageName does.
class NightOwlTiles extends StatelessWidget {
  const NightOwlTiles({super.key});

  @override
  Widget build(BuildContext context) => TileLayer(
        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
        userAgentPackageName: 'com.comsats.nightowl.night_owl',
        maxZoom: 19,
      );
}

/// Credit required by the OpenStreetMap licence.
class MapAttribution extends StatelessWidget {
  const MapAttribution({super.key});

  @override
  Widget build(BuildContext context) => SimpleAttributionLayer.singleLink(
        text: '© OpenStreetMap contributors',
        textStyle: TextStyle(fontSize: 10, color: AppColors.ink),
        backgroundColor: AppColors.cream.withValues(alpha: 0.85),
        onTap: () => launchUrl(Uri.parse('https://www.openstreetmap.org/copyright'),
            mode: LaunchMode.externalApplication),
      );
}

/// A map pin whose tip sits on [point] (destinations, picked places).
Marker pinMarker(LatLng point, {required Color color, IconData icon = Icons.location_on, String? label}) =>
    Marker(
      point: point,
      width: 44,
      height: 44,
      alignment: Alignment.topCenter,
      child: Tooltip(
        message: label ?? '',
        triggerMode: label == null ? TooltipTriggerMode.manual : TooltipTriggerMode.tap,
        child: Icon(icon, color: color, size: 44, shadows: const [
          Shadow(color: Color(0x55000000), blurRadius: 6, offset: Offset(0, 2)),
        ]),
      ),
    );

/// A round marker for a person's live position, optionally with initials.
Marker personMarker(LatLng point, {required Color color, String? initials, String? label}) => Marker(
      point: point,
      width: 34,
      height: 34,
      child: Tooltip(
        message: label ?? '',
        triggerMode: label == null ? TooltipTriggerMode.manual : TooltipTriggerMode.tap,
        child: Container(
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 6, offset: Offset(0, 2))],
          ),
          alignment: Alignment.center,
          child: initials == null
              ? null
              : Text(initials,
                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
        ),
      ),
    );

/// Moves [controller] so every point is visible (zooms in on a single point).
void fitPoints(MapController controller, List<LatLng> points, {double padding = 56}) {
  if (points.isEmpty) return;
  if (points.length == 1) {
    controller.move(points.first, 16);
    return;
  }
  controller.fitCamera(CameraFit.bounds(
    bounds: LatLngBounds.fromPoints(points),
    padding: EdgeInsets.all(padding),
    maxZoom: 17,
  ));
}

/// Colours for map elements. Map tiles are always light, so these use the
/// light palette even when the app is in dark mode.
class MapColors {
  MapColors._();
  static const me = Color(0xFF3D7BB8); // familiar "you are here" blue
  static final partner = Palette.light.secondary;
  static final destination = Palette.light.olive;
  static final partnerDestination = Palette.light.khaki;
  static final route = Palette.light.olive;
  static final danger = Palette.light.danger;
}

/// Smoothly slides between positions on the map.
class _LatLngTween extends Tween<LatLng> {
  _LatLngTween({required LatLng begin, required LatLng end}) : super(begin: begin, end: end);

  @override
  LatLng lerp(double t) => LatLng(
        begin!.latitude + (end!.latitude - begin!.latitude) * t,
        begin!.longitude + (end!.longitude - begin!.longitude) * t,
      );
}

/// A marker layer with one marker that glides to each new [point] instead
/// of jumping there, used for people moving on a live map. GPS updates come
/// about every 5 seconds, so the slide takes a little under that.
class GlidingMarkerLayer extends StatelessWidget {
  final LatLng point;
  final Marker Function(LatLng point) builder;
  const GlidingMarkerLayer({super.key, required this.point, required this.builder});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<LatLng>(
        tween: _LatLngTween(begin: point, end: point),
        duration: const Duration(milliseconds: 1500),
        curve: Curves.easeInOut,
        builder: (context, p, _) => MarkerLayer(markers: [builder(p)]),
      );
}
