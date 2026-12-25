import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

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
          height: 54,
          child: const Tooltip(
            message: 'Your location',
            child: Icon(Icons.my_location, color: Colors.blue, size: 38),
          ),
        ),
      ..._hospitals.map(
        (hospital) => Marker(
          point: LatLng(hospital.latitude, hospital.longitude),
          width: 48,
          height: 54,
          child: Tooltip(
            message: hospital.name,
            child: const Icon(Icons.local_hospital, color: Colors.red, size: 40),
          ),
        ),
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Nearby Hospitals'),
        actions: [
          IconButton(
            onPressed: _isLoading ? null : _loadHospitals,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh nearby hospitals',
          ),
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: 300,
            child: FlutterMap(
              key: ValueKey(center),
              options: MapOptions(initialCenter: center, initialZoom: 12),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.emergency.emergency108',
                ),
                MarkerLayer(markers: markers),
                const RichAttributionWidget(
                  attributions: [TextSourceAttribution('© OpenStreetMap contributors')],
                ),
              ],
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
                      return ListTile(
                        leading: const CircleAvatar(
                          child: Icon(Icons.local_hospital),
                        ),
                        title: Text(hospital.name),
                        subtitle: Text(
                          hospital.address ?? 'OpenStreetMap facility',
                        ),
                        trailing: Text(
                          '${hospital.distanceKm.toStringAsFixed(1)} km',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
