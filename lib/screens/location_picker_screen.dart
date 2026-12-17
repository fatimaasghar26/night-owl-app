import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../models/place_point.dart';
import '../services/location_service.dart';
import '../utils/theme.dart';
import '../widgets/common.dart';
import '../widgets/map_utils.dart';

/// Pick a point by moving the map under a fixed pin or by searching an address.
class LocationPickerScreen extends StatefulWidget {
  final String title;
  final PlacePoint? initial;
  const LocationPickerScreen({super.key, required this.title, this.initial});

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  final _search = TextEditingController();
  final _map = MapController();
  bool _mapReady = false;
  late LatLng _center = widget.initial != null ? toLatLng(widget.initial!) : defaultCameraTarget;
  LatLng? _myPosition;
  String _address = '';
  bool _resolving = false;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _address = widget.initial?.address ?? '';
    if (widget.initial == null) _goToMyLocation();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _map.dispose();
    super.dispose();
  }

  void _moveTo(LatLng target) {
    _center = target;
    if (_mapReady) _map.move(target, 16);
  }

  Future<void> _goToMyLocation() async {
    try {
      final here = await LocationService.instance.currentPosition();
      if (!mounted) return;
      setState(() => _myPosition = toLatLng(here));
      _moveTo(toLatLng(here));
      _resolveAddress();
    } on LocationFailure catch (e) {
      if (mounted) showSnack(context, e.message);
    }
  }

  void _resolveAddress() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () async {
      if (!mounted) return;
      setState(() => _resolving = true);
      final address = await LocationService.instance.addressFor(_center.latitude, _center.longitude);
      if (mounted) {
        setState(() {
          _address = address;
          _resolving = false;
        });
      }
    });
  }

  Future<void> _doSearch() async {
    final q = _search.text.trim();
    if (q.isEmpty) return;
    FocusScope.of(context).unfocus();
    final result = await LocationService.instance.search(q);
    if (!mounted) return;
    if (result == null) {
      showSnack(context, 'No place found for "$q".');
      return;
    }
    setState(() => _address = result.address);
    _moveTo(toLatLng(result));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: Stack(children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: _center,
              initialZoom: 16,
              backgroundColor: AppColors.cream,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
              onMapReady: () {
                _mapReady = true;
                _map.move(_center, 16);
              },
              onPositionChanged: (camera, hasGesture) {
                _center = camera.center;
                if (hasGesture) _resolveAddress();
              },
            ),
            children: [
              const NightOwlTiles(),
              if (_myPosition != null)
                MarkerLayer(markers: [personMarker(_myPosition!, color: MapColors.me, label: 'You')]),
            ],
          ),
          // Fixed pin in the centre of the map.
          IgnorePointer(
            child: Center(
              child: Padding(
                padding: EdgeInsets.only(bottom: 40),
                child: Icon(Icons.location_on, size: 48, color: AppColors.primary, shadows: [
                  Shadow(color: Color(0x55000000), blurRadius: 6, offset: Offset(0, 2)),
                ]),
              ),
            ),
          ),
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: Material(
              elevation: 4,
              borderRadius: BorderRadius.circular(14),
              color: AppColors.card,
              child: TextField(
                controller: _search,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _doSearch(),
                decoration: InputDecoration(
                  hintText: 'Search a place, e.g. "Wah Cantt GT Road"',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: IconButton(icon: const Icon(Icons.arrow_forward), onPressed: _doSearch),
                ),
              ),
            ),
          ),
          Positioned(
            right: 16,
            bottom: 190,
            child: FloatingActionButton.small(
              heroTag: 'myloc',
              backgroundColor: AppColors.cardHigh,
              onPressed: _goToMyLocation,
              child: Icon(Icons.my_location, color: AppColors.primary),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 34,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Row(children: [
                    Icon(Icons.place_outlined, color: AppColors.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _resolving
                            ? 'Finding address…'
                            : (_address.isEmpty ? 'Move the map to place the pin' : _address),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => Navigator.pop(
                      context,
                      PlacePoint(lat: _center.latitude, lng: _center.longitude, address: _address),
                    ),
                    child: const Text('Use this location'),
                  ),
                  const SizedBox(height: 6),
                  Text('Map © OpenStreetMap contributors',
                      style: TextStyle(fontSize: 10, color: AppColors.muted)),
                ]),
              ),
            ),
          ),
        ]),
      );
}
