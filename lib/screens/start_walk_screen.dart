import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/place_point.dart';
import '../services/app_state.dart';
import '../services/location_service.dart';
import '../services/walk_service.dart';
import '../utils/cnic.dart';
import '../utils/geo.dart';
import '../utils/theme.dart';
import '../widgets/common.dart';
import '../widgets/map_utils.dart';
import 'location_picker_screen.dart';
import 'matches_screen.dart';

/// Start Walk / Matching: set start, destination and departure time.
class StartWalkScreen extends StatefulWidget {
  const StartWalkScreen({super.key});

  @override
  State<StartWalkScreen> createState() => _StartWalkScreenState();
}

class _StartWalkScreenState extends State<StartWalkScreen> {
  final _map = MapController();
  bool _mapReady = false;
  PlacePoint? _start;
  PlacePoint? _destination;
  bool _leaveNow = true;
  TimeOfDay _time = TimeOfDay.now();
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    _useCurrentLocation();
  }

  DateTime get _departAt {
    if (_leaveNow) return DateTime.now();
    final now = DateTime.now();
    var d = DateTime(now.year, now.month, now.day, _time.hour, _time.minute);
    // A time earlier than now means tomorrow (e.g. picking 00:30 at 23:00).
    if (d.isBefore(now.subtract(const Duration(minutes: 5)))) d = d.add(const Duration(days: 1));
    return d;
  }

  Future<void> _useCurrentLocation() async {
    setState(() => _locating = true);
    try {
      final here = await LocationService.instance.currentPosition(withAddress: true);
      if (!mounted) return;
      setState(() => _start = here.address.isEmpty
          ? PlacePoint(lat: here.lat, lng: here.lng, address: 'My current location')
          : here);
      _fitMap();
    } on LocationFailure catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _pick({required bool destination}) async {
    final result = await Navigator.push<PlacePoint>(
      context,
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          title: destination ? 'Choose destination' : 'Choose starting point',
          initial: destination ? _destination ?? _start : _start,
        ),
      ),
    );
    if (result == null) return;
    setState(() => destination ? _destination = result : _start = result);
    _fitMap();
  }

  void _fitMap() {
    final pts = [_start, _destination].whereType<PlacePoint>().map(toLatLng).toList();
    if (pts.isEmpty || !_mapReady) return;
    fitPoints(_map, pts, padding: 40);
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(context: context, initialTime: _time);
    if (t != null) setState(() => _time = t);
  }

  Future<void> _submit() async {
    if (_start == null || _destination == null) {
      showSnack(context, 'Choose both a starting point and a destination.');
      return;
    }
    if (_start!.distanceTo(_destination!) < 100) {
      showSnack(context, 'Your destination is less than 100 m away.');
      return;
    }
    final me = context.read<AppState>().me;
    final id = await runWithProgress(
      context,
      () => WalkService.instance.createRequest(
        me: me,
        start: _start!,
        destination: _destination!,
        departAt: _departAt,
      ),
    );
    if (id != null && mounted) {
      Navigator.pushReplacement(
          context, MaterialPageRoute(builder: (_) => MatchesScreen(requestId: id)));
    }
  }

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final markers = <Marker>[
      if (_start != null) personMarker(toLatLng(_start!), color: MapColors.me, label: 'Start'),
      if (_destination != null)
        pinMarker(toLatLng(_destination!),
            color: MapColors.destination, icon: Icons.flag_circle, label: 'Destination'),
    ];
    final distance =
        _start != null && _destination != null ? _start!.distanceTo(_destination!) : null;

    return Scaffold(
      appBar: AppBar(title: const Text('Start a walk')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: SizedBox(
            height: 220,
            child: FlutterMap(
              mapController: _map,
              options: MapOptions(
                initialCenter: _start != null ? toLatLng(_start!) : defaultCameraTarget,
                initialZoom: 14,
                backgroundColor: AppColors.cream,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
                onMapReady: () {
                  _mapReady = true;
                  _fitMap();
                },
              ),
              children: [
                const NightOwlTiles(),
                if (_start != null && _destination != null)
                  PolylineLayer(polylines: [
                    Polyline(
                      points: [toLatLng(_start!), toLatLng(_destination!)],
                      color: MapColors.route,
                      strokeWidth: 4,
                      pattern: StrokePattern.dashed(segments: [14, 8]),
                    ),
                  ]),
                MarkerLayer(markers: markers),
                const MapAttribution(),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        _PlaceTile(
          icon: Icons.trip_origin,
          color: AppColors.secondary,
          label: 'From',
          value: _locating ? 'Getting your location…' : _start?.label,
          placeholder: 'Choose starting point',
          onTap: () => _pick(destination: false),
          trailing: IconButton(
            tooltip: 'Use current location',
            icon: const Icon(Icons.my_location),
            onPressed: _useCurrentLocation,
          ),
        ),
        const SizedBox(height: 10),
        _PlaceTile(
          icon: Icons.flag,
          color: AppColors.primary,
          label: 'To',
          value: _destination?.label,
          placeholder: 'Where are you going?',
          onTap: () => _pick(destination: true),
        ),
        const SizedBox(height: 18),
        const Text('Departure', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: true, label: Text('Leave now'), icon: Icon(Icons.bolt)),
            ButtonSegment(value: false, label: Text('Pick a time'), icon: Icon(Icons.schedule)),
          ],
          selected: {_leaveNow},
          onSelectionChanged: (s) {
            setState(() => _leaveNow = s.first);
            if (!_leaveNow) _pickTime();
          },
        ),
        if (!_leaveNow)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.access_time, color: AppColors.primary),
            title: Text(DateFormat('EEE d MMM, h:mm a').format(_departAt)),
            trailing: TextButton(onPressed: _pickTime, child: const Text('Change')),
          ),
        if (distance != null) ...[
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
                _Stat(icon: Icons.straighten, value: Geo.formatDistance(distance), label: 'Distance'),
                _Stat(
                    icon: Icons.directions_walk,
                    value: Geo.formatDuration(Geo.walkingTime(distance)),
                    label: 'Walking time'),
              ]),
            ),
          ),
        ],
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: _submit,
          icon: const Icon(Icons.group_add),
          label: const Text('Find walking companions'),
        ),
        const SizedBox(height: 10),
        Text(
          'You will be matched with verified '
          '${context.read<AppState>().me.gender == Cnic.female ? 'women' : 'men'} '
          'starting nearby, going the same way, within 30 minutes of your time.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted, fontSize: 12),
        ),
      ]),
    );
  }
}

class _PlaceTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String? value;
  final String placeholder;
  final VoidCallback onTap;
  final Widget? trailing;

  const _PlaceTile({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.placeholder,
    required this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          onTap: onTap,
          leading: Icon(icon, color: color),
          title: Text(label, style: TextStyle(fontSize: 12, color: AppColors.muted)),
          subtitle: Text(
            value ?? placeholder,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              color: value == null ? AppColors.muted : AppColors.ink,
            ),
          ),
          trailing: trailing ?? const Icon(Icons.chevron_right),
        ),
      );
}

class _Stat extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  const _Stat({required this.icon, required this.value, required this.label});

  @override
  Widget build(BuildContext context) => Column(children: [
        Icon(icon, color: AppColors.primary),
        const SizedBox(height: 6),
        Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        Text(label, style: TextStyle(color: AppColors.muted, fontSize: 12)),
      ]);
}
