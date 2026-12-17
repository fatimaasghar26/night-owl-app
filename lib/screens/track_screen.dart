import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/place_point.dart';
import '../services/db.dart';
import '../services/safety_service.dart';
import '../utils/constants.dart';
import '../utils/theme.dart';
import '../widgets/common.dart';
import '../widgets/map_utils.dart';

/// Live view for a trusted contact following someone's walk or SOS.
class TrackScreen extends StatefulWidget {
  final String trackId;
  const TrackScreen({super.key, required this.trackId});

  @override
  State<TrackScreen> createState() => _TrackScreenState();
}

class _TrackScreenState extends State<TrackScreen> {
  final _map = MapController();
  bool _mapReady = false;
  bool _follow = true;

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: Db.liveTracks.doc(widget.trackId).snapshots(),
        builder: (context, snap) {
          final data = snap.data?.data();
          if (data == null) {
            return Scaffold(
              appBar: AppBar(title: const Text('Live location')),
              body: snap.connectionState == ConnectionState.waiting
                  ? const Center(child: CircularProgressIndicator())
                  : const EmptyState(
                      icon: Icons.location_off, title: 'Not available', message: 'This live location has expired.'),
            );
          }
          final name = data['ownerName'] as String? ?? '';
          final phone = data['ownerPhone'] as String? ?? '';
          final partner = data['partnerName'] as String? ?? '';
          final status = data['status'] as String? ?? 'walking';
          final loc = data['location'] is Map
              ? PlacePoint.fromMap(Map<String, dynamic>.from(data['location'] as Map))
              : null;
          final dest = data['destination'] is Map
              ? PlacePoint.fromMap(Map<String, dynamic>.from(data['destination'] as Map))
              : null;
          final updated = (data['updatedAt'] as Timestamp?)?.toDate();
          final eta = (data['expectedArrivalAt'] as Timestamp?)?.toDate();

          if (loc != null && _follow && _mapReady) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _map.move(toLatLng(loc), _map.camera.zoom);
            });
          }
          final danger = status == 'sos' || status == 'overdue';

          return Scaffold(
            appBar: AppBar(title: Text(name.isEmpty ? 'Live location' : name)),
            body: Column(children: [
              Expanded(
                child: Stack(children: [
                  FlutterMap(
                    mapController: _map,
                    options: MapOptions(
                      initialCenter: loc != null ? toLatLng(loc) : defaultCameraTarget,
                      initialZoom: 16,
                      backgroundColor: AppColors.cream,
                      interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                      ),
                      onMapReady: () => _mapReady = true,
                      onPositionChanged: (camera, hasGesture) {
                        // Dragging the map pauses following.
                        if (hasGesture && _follow) setState(() => _follow = false);
                      },
                    ),
                    children: [
                      const NightOwlTiles(),
                      MarkerLayer(markers: [
                        if (dest != null)
                          pinMarker(toLatLng(dest),
                              color: MapColors.destination, icon: Icons.flag_circle, label: dest.label),
                      ]),
                      // Slides smoothly between GPS updates.
                      if (loc != null)
                        GlidingMarkerLayer(
                          point: toLatLng(loc),
                          builder: (p) => personMarker(p,
                              color: danger ? MapColors.danger : MapColors.me,
                              initials: name.isEmpty ? null : name.trim()[0].toUpperCase(),
                              label: name),
                        ),
                      const MapAttribution(),
                    ],
                  ),
                  Positioned(
                    right: 12,
                    top: 12,
                    child: FilterChip(
                      selected: _follow,
                      label: const Text('Follow'),
                      onSelected: (v) => setState(() => _follow = v),
                    ),
                  ),
                ]),
              ),
              Material(
                color: AppColors.card,
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                      Row(children: [
                        Expanded(
                          child: Text(
                            partner.isEmpty ? name : '$name is walking with $partner',
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                          ),
                        ),
                        StatusChip.forStatus(status),
                      ]),
                      const SizedBox(height: 8),
                      if (dest != null)
                        Text('Heading to ${dest.label}', style: TextStyle(color: AppColors.muted)),
                      if (updated != null)
                        Text('Last update ${DateFormat.jms().format(updated)}',
                            style: TextStyle(color: AppColors.muted)),
                      if (eta != null && status == 'walking')
                        Text('Expected home by ${DateFormat.jm().format(eta)}',
                            style: TextStyle(color: AppColors.muted)),
                      const SizedBox(height: 14),
                      Row(children: [
                        if (phone.isNotEmpty)
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () => SafetyService.instance.call(phone),
                              icon: const Icon(Icons.call),
                              label: Text('Call ${name.split(' ').first}'),
                            ),
                          ),
                        if (phone.isNotEmpty) const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: loc == null
                                ? null
                                : () => launchUrl(Uri.parse(AppConfig.mapsLink(loc.lat, loc.lng)),
                                    mode: LaunchMode.externalApplication),
                            icon: const Icon(Icons.map),
                            label: const Text('Open in Maps'),
                          ),
                        ),
                      ]),
                      if (danger) ...[
                        const SizedBox(height: 10),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: AppColors.danger, foregroundColor: Colors.white),
                          onPressed: () => SafetyService.instance.call('15'),
                          icon: const Icon(Icons.local_police),
                          label: const Text('Call Police (15)'),
                        ),
                      ],
                    ]),
                  ),
                ),
              ),
            ]),
          );
        },
      );
}
