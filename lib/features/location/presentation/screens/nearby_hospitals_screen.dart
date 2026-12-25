import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/live_map_pin.dart';
import '../../data/hospital_model.dart';
import '../../data/map_repository.dart';

class NearbyHospitalsScreen extends ConsumerStatefulWidget {
  const NearbyHospitalsScreen({super.key});

  @override
  ConsumerState<NearbyHospitalsScreen> createState() =>
      _NearbyHospitalsScreenState();
}

class _NearbyHospitalsScreenState extends ConsumerState<NearbyHospitalsScreen> {
  Position? _position;
  List<HospitalModel> _hospitals = [];
  bool _isLoading = true;
  bool _isOffline = false;
  String? _error;
  final MapController _mapController = MapController();
  HospitalModel? _selectedHospital;
  List<LatLng> _route = [];

  @override
  void initState() {
    super.initState();
    _loadHospitals();
  }

  Future<void> _loadHospitals() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final permission = await Geolocator.checkPermission();
      var resolvedPermission = permission;
      if (resolvedPermission == LocationPermission.denied) {
        resolvedPermission = await Geolocator.requestPermission();
      }
      final granted = resolvedPermission == LocationPermission.always ||
          resolvedPermission == LocationPermission.whileInUse;
      Position? position;
      if (granted && await Geolocator.isLocationServiceEnabled()) {
        try {
          position = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.medium,
              timeLimit: Duration(seconds: 5),
            ),
          ).timeout(const Duration(seconds: 5));
        } catch (_) {
          position = await Geolocator.getLastKnownPosition();
        }
      }
      if (position == null) {
        throw Exception('Enable location permission and GPS to find nearby care.');
      }
      final repository = ref.read(mapRepositoryProvider);
      final hospitals = await repository.getNearbyHospitals(
        position.latitude,
        position.longitude,
      );
      if (!mounted) return;
      setState(() {
        _position = position;
        _hospitals = hospitals;
        _isOffline = repository.lastHospitalLookupWasCached;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _selectHospital(HospitalModel hospital) async {
    final position = _position;
    if (position == null) return;
    setState(() {
      _selectedHospital = hospital;
      _route = [];
    });
    final route = await ref.read(mapRepositoryProvider).getRouteCoordinates(
          LatLng(position.latitude, position.longitude),
          LatLng(hospital.latitude, hospital.longitude),
        );
    if (mounted) setState(() => _route = route);
  }

  @override
  Widget build(BuildContext context) {
    final center = _position == null
        ? const LatLng(20.5937, 78.9629)
        : LatLng(_position!.latitude, _position!.longitude);
    final markers = <Marker>[
      if (_position != null)
        Marker(
          point: center,
          width: 48,
          height: 48,
          child: const Tooltip(
            message: 'Your location',
            child: LiveMapPin(type: LiveMapPinType.user),
          ),
        ),
      ..._hospitals.map(
        (hospital) => Marker(
          point: LatLng(hospital.latitude, hospital.longitude),
          width: 112,
          height: 46,
          child: Tooltip(
            message: hospital.name,
            child: LiveMapPin(
              type: LiveMapPinType.hospital,
              label: '${hospital.distanceKm.toStringAsFixed(1)} km',
            ),
          ),
        ),
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Nearby care'),
        actions: [
          IconButton(
            onPressed: _isLoading ? null : _loadHospitals,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh nearby hospitals',
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Text(
              'Hospitals and clinics near you',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: AppTheme.ink,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: SizedBox(
                height: 280,
                child: FlutterMap(
                  mapController: _mapController,
                  key: ValueKey(center),
                  options: MapOptions(initialCenter: center, initialZoom: 12),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://a.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}@2x.png',
                      userAgentPackageName: 'com.emergency108.app',
                    ),
                    if (_route.length > 1)
                      PolylineLayer(
                        polylines: [
                          Polyline(
                            points: _route,
                            color: AppTheme.primaryRed,
                            strokeWidth: 4,
                          ),
                        ],
                      ),
                    MarkerLayer(markers: markers),
                    const RichAttributionWidget(
                      attributions: [
                        TextSourceAttribution('© OpenStreetMap contributors'),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_isOffline)
            const MaterialBanner(
              content: Text('Offline: showing the last saved nearby results.'),
              leading: Icon(Icons.cloud_off),
              actions: [SizedBox.shrink()],
            ),
          if (_isLoading) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(_error!, textAlign: TextAlign.center),
            ),
          Expanded(
            child: _hospitals.isEmpty
                ? Center(
                    child: Text(
                      _isLoading
                          ? 'Searching within 5 km…'
                          : 'No cached or mapped hospitals found nearby.',
                    ),
                  )
                : ListView.separated(
                    itemCount: _hospitals.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final hospital = _hospitals[index];
                      final selected = hospital.id == _selectedHospital?.id;
                      return ListTile(
                        selected: selected,
                        selectedTileColor: const Color(0xFFFFF1F1),
                        onTap: () => _selectHospital(hospital),
                        leading: Container(
                          width: 38,
                          height: 38,
                          decoration: const BoxDecoration(
                            color: Color(0xFFFFEEEE),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.add_rounded,
                            color: AppTheme.primaryRed,
                          ),
                        ),
                        title: Text(
                          hospital.name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          hospital.address ?? 'OpenStreetMap facility',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${hospital.distanceKm.toStringAsFixed(1)} km',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                            if (hospital.phone != null &&
                                hospital.phone!.trim().isNotEmpty)
                              IconButton(
                                tooltip: 'Call ${hospital.name}',
                                onPressed: () => _callHospital(hospital),
                                padding: EdgeInsets.zero,
                                visualDensity: VisualDensity.compact,
                                constraints: const BoxConstraints.tightFor(
                                  width: 36,
                                  height: 36,
                                ),
                                icon: const Icon(
                                  Icons.call_outlined,
                                  color: AppTheme.ink,
                                  size: 20,
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _callHospital(HospitalModel hospital) async {
    final phone = hospital.phone?.trim();
    if (phone == null || phone.isEmpty) return;
    try {
      final uri = Uri(scheme: 'tel', path: phone);
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to open the phone dialer.')),
        );
      }
    } catch (error) {
      debugPrint('Could not call the selected hospital: $error');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open the phone dialer: $error')),
      );
    }
  }
}
