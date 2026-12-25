import 'dart:async';
import 'dart:math';
import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/live_map_pin.dart';
import '../../../location/data/map_repository.dart';

class ActiveMissionView extends ConsumerStatefulWidget {
  final Map<String, dynamic> missionData;
  final Position? currentDriverPosition; // Live GPS from WsLocationService
  final VoidCallback onStatusUpdate;
  final VoidCallback onCancel;
  final bool isLoading;

  const ActiveMissionView({
    super.key,
    required this.missionData,
    this.currentDriverPosition,
    required this.onStatusUpdate,
    required this.onCancel,
    this.isLoading = false,
  });

  @override
  ConsumerState<ActiveMissionView> createState() => _ActiveMissionViewState();
}

class _ActiveMissionViewState extends ConsumerState<ActiveMissionView> {
  final MapController _controller = MapController();
  List<Polyline> _polylines = [];
  List<Marker> _markers = [];
  Timer? _debounceTimer;
  LatLng? _lastRouteDest;
  bool _isUpdatingMap = false;

  // Default to New Delhi
  bool _mapReady = false;

  @override
  void initState() {
    super.initState();
    _updateMap();
  }

  @override
  void didUpdateWidget(covariant ActiveMissionView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Re-draw map whenever driver GPS moves or mission step changes
    if (widget.currentDriverPosition != oldWidget.currentDriverPosition ||
        widget.missionData['status'] != oldWidget.missionData['status']) {
      _updateMap();
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    super.dispose();
  }

  double _metersApart(LatLng a, LatLng b) {
    const r = 6371000.0;
    final dLat = (b.latitude - a.latitude) * pi / 180;
    final dLon = (b.longitude - a.longitude) * pi / 180;
    final sq = sin(dLat / 2) * sin(dLat / 2) +
        cos(a.latitude * pi / 180) * cos(b.latitude * pi / 180) *
        sin(dLon / 2) * sin(dLon / 2);
    return r * 2 * atan2(sqrt(sq), sqrt(1 - sq));
  }

  Future<void> _updateMap() async {
    if (_isUpdatingMap) return;
    _isUpdatingMap = true;
    try {
      await _doUpdateMap();
    } finally {
      _isUpdatingMap = false;
    }
  }

  Future<void> _doUpdateMap() async {
    // Driver location — use live GPS if available, fall back to New Delhi
    LatLng driverLoc;
    if (widget.currentDriverPosition != null) {
      driverLoc = LatLng(
        widget.currentDriverPosition!.latitude,
        widget.currentDriverPosition!.longitude,
      );
    } else {
      driverLoc = const LatLng(28.6139, 77.2090); // Fallback until GPS is ready
    }
    // Patient Location from missionData
    // Structure: missionData = { "emergency": { "latitude": X, "longitude": Y, ... }, "status": "ASSIGNED" }
    // Also supports flat structure for backward compat
    LatLng patientLoc = const LatLng(28.6200, 77.2100);

    // Try nested emergency object first (standard API structure)
    final emergencyMap = widget.missionData['emergency'] as Map<String, dynamic>?;
    final rawLat = emergencyMap?['latitude'] ?? widget.missionData['latitude'];
    final rawLng = emergencyMap?['longitude'] ?? widget.missionData['longitude'];

    if (rawLat != null && rawLng != null) {
       patientLoc = LatLng(
         double.tryParse(rawLat.toString()) ?? 28.6200,
         double.tryParse(rawLng.toString()) ?? 77.2100,
       );
    }

    // Hospital — available after markPatientPickedUp (TO_HOSPITAL phase).
    // Two sources:
    //   1. Freshly stored from markPatientPickedUp response: missionData['hospital']
    //   2. App restart — comes from the assignment entity:    missionData['assignment']['destinationHospital']
    LatLng? hospitalLoc;
    String? hospitalName;
    Map<String, dynamic>? hospitalMap =
        widget.missionData['hospital'] as Map<String, dynamic>?;
    if (hospitalMap == null) {
      final assignmentEntity =
          widget.missionData['assignment'] as Map<String, dynamic>?;
      hospitalMap =
          assignmentEntity?['destinationHospital'] as Map<String, dynamic>?;
    }
    if (hospitalMap != null) {
      final hLat = hospitalMap['latitude'];
      final hLng = hospitalMap['longitude'];
      if (hLat != null && hLng != null) {
        hospitalLoc = LatLng(
          double.tryParse(hLat.toString()) ?? patientLoc.latitude,
          double.tryParse(hLng.toString()) ?? patientLoc.longitude,
        );
        hospitalName = hospitalMap['name']?.toString();
      }
    }

    final status = widget.missionData['status'] ?? 'ASSIGNED';
    // During TO_HOSPITAL, route and camera should focus on hospital, otherwise patient
    final LatLng routeDestination =
        (status == 'TO_HOSPITAL' && hospitalLoc != null) ? hospitalLoc : patientLoc;

    // 2. Update Markers
    setState(() {
      _markers = [
        _mapMarker(driverLoc, 'You', Colors.blue),
        _mapMarker(patientLoc, 'Patient Location', Colors.red),
        if (hospitalLoc != null)
          _mapMarker(hospitalLoc, hospitalName ?? 'Hospital', Colors.green),
      ];
    });
    if (_mapReady) _controller.move(routeDestination, 14);

    // Route fetch — debounced + cached.
    // Only calls the Directions API when destination moves > 30 m.
    final bool destChanged = _lastRouteDest == null ||
        _metersApart(_lastRouteDest!, routeDestination) > 30;
    if (!destChanged) return;

    _lastRouteDest = routeDestination;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 700), () async {
      try {
        final route = await ref.read(mapRepositoryProvider).getRouteCoordinates(
          driverLoc,
          routeDestination,
        );
        if (mounted) {
          setState(() {
            _polylines = [
              Polyline(
                points: route.isNotEmpty ? route : [driverLoc, routeDestination],
                color: Colors.blue,
                strokeWidth: 5,
              ),
            ];
          });
        }
      } catch (e) {
        debugPrint('Route fetch error: $e');
        if (mounted) {
          setState(() {
            _polylines = [
              Polyline(
                points: [driverLoc, routeDestination],
                color: Colors.blue.withOpacity(0.5),
                strokeWidth: 4,
              )
            ];
          });
        }
      }
    });
  }

  Marker _mapMarker(LatLng point, String title, Color color) {
    final type = title == 'You'
        ? LiveMapPinType.ambulance
        : color == Colors.green
            ? LiveMapPinType.hospital
            : LiveMapPinType.emergency;
    return Marker(
      point: point,
      width: type == LiveMapPinType.hospital ? 120 : 96,
      height: 42,
      child: Tooltip(
        message: title,
        child: LiveMapPin(
          type: type,
          label: type == LiveMapPinType.hospital ? title : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = widget.missionData['status'] ?? 'ASSIGNED';

    // Logic for next action button
    String nextActionText = "Accept Mission";
    
    if (status == 'ASSIGNED') {
      nextActionText = "Accept Mission";
    } else if (status == 'ACCEPTED') {
      nextActionText = "Arrived at Location";
    } else if (status == 'AT_PATIENT') {
       nextActionText = "Heading to Hospital";
    } else if (status == 'TO_HOSPITAL') {
       nextActionText = "Complete Mission";
    } else {
       nextActionText = "Mission Completed";
    }

    int stepIdx = 0;
    if (status == 'ACCEPTED') stepIdx = 1;
    else if (status == 'AT_PATIENT') stepIdx = 2;
    else if (status == 'TO_HOSPITAL') stepIdx = 3;
    else if (status == 'COMPLETED') stepIdx = 4;

    // Determine current navigation destination for the external Maps button
    LatLng? _navDestination;
    final emergencyMap = widget.missionData['emergency'] as Map<String, dynamic>?;
    final rawLat = emergencyMap?['latitude'] ?? widget.missionData['latitude'];
    final rawLng = emergencyMap?['longitude'] ?? widget.missionData['longitude'];
    if (rawLat != null && rawLng != null) {
      _navDestination = LatLng(
        double.tryParse(rawLat.toString()) ?? 28.6200,
        double.tryParse(rawLng.toString()) ?? 77.2100,
      );
    }
    if (status == 'TO_HOSPITAL') {
      Map<String, dynamic>? hospitalMap =
          widget.missionData['hospital'] as Map<String, dynamic>?;
      if (hospitalMap == null) {
        final assignmentEntity =
            widget.missionData['assignment'] as Map<String, dynamic>?;
        hospitalMap =
            assignmentEntity?['destinationHospital'] as Map<String, dynamic>?;
      }
      if (hospitalMap != null) {
        final hLat = hospitalMap['latitude'];
        final hLng = hospitalMap['longitude'];
        if (hLat != null && hLng != null) {
          _navDestination = LatLng(
            double.tryParse(hLat.toString()) ?? _navDestination?.latitude ?? 28.6200,
            double.tryParse(hLng.toString()) ?? _navDestination?.longitude ?? 77.2090,
          );
        }
      }
    }

    return Stack(
      children: [
        // 1. Full Screen Map (RepaintBoundary isolates map from bottom sheet rebuilds)
        RepaintBoundary(
          child: SizedBox(
           height: MediaQuery.of(context).size.height,
           width: MediaQuery.of(context).size.width,
           child: FlutterMap(
              mapController: _controller,
              options: MapOptions(
                initialCenter: LatLng(20.5937, 78.9629),
                initialZoom: 5,
                onMapReady: () {
                  _mapReady = true;
                  _updateMap();
                },
              ),
              children: [
                TileLayer(
                  urlTemplate:
                      'https://a.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}@2x.png',
                  userAgentPackageName: 'com.emergency108.app',
                ),
                PolylineLayer(polylines: _polylines),
                MarkerLayer(markers: _markers),
                const RichAttributionWidget(
                  attributions: [TextSourceAttribution('© OpenStreetMap contributors')],
                ),
              ],
            ),
          ),
        ),

        Positioned(
          top: 12,
          left: 20,
          right: 20,
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppTheme.line),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.wifi_tethering_rounded,
                  color: AppTheme.green,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Live mission · $status',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppTheme.ink,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const Icon(Icons.circle, color: AppTheme.green, size: 7),
              ],
            ),
          ),
        ),

        // 2. Draggable mission sheet
        DraggableScrollableSheet(
          initialChildSize: 0.44,
          minChildSize: 0.3,
          maxChildSize: 0.74,
          snap: true,
          snapSizes: const [0.3, 0.44, 0.74],
          builder: (context, scrollController) => Container(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
              border: Border.all(color: AppTheme.line),
              boxShadow: [
                 BoxShadow(
                   color: Colors.black.withOpacity(0.08),
                   blurRadius: 16,
                   offset: const Offset(0, -4),
                 )
              ],
            ),
            child: SingleChildScrollView(
              controller: scrollController,
              child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD4D4D8),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
                // Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      "Active Mission",
                      style: GoogleFonts.plusJakartaSans(
                         fontSize: 20,
                         fontWeight: FontWeight.bold,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppTheme.ink,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        status,
                        style: GoogleFonts.inter(
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _buildStepProgress(stepIdx),
                const SizedBox(height: 20),

                // Patient Info
                Row(
                  children: [
                    const CircleAvatar(
                      radius: 24,
                      backgroundColor: Color(0xFFFFEBEE),
                      child: Icon(Icons.person_rounded, color: Color(0xFFD32F2F), size: 26),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (emergencyMap?['patientName'] ?? 'Patient').toString(),
                            style: GoogleFonts.inter(fontWeight: FontWeight.bold, fontSize: 16),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Builder(builder: (context) {
                            // Real-time distance from driver to current destination
                            final pos = widget.currentDriverPosition;
                            String distText = 'Locating…';
                            if (pos != null) {
                              final dest = _navDestination;
                              if (dest != null) {
                                final metres = _metersApart(
                                  LatLng(pos.latitude, pos.longitude),
                                  dest,
                                );
                                if (metres < 1000) {
                                  distText = '${metres.round()} m away';
                                } else {
                                  distText = '${(metres / 1000).toStringAsFixed(1)} km away';
                                }
                              }
                            }
                            return Text(
                              distText,
                              style: GoogleFonts.inter(
                                color: Colors.grey[600],
                                fontSize: 13,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Call patient button
                    Builder(builder: (context) {
                      final phone = emergencyMap?['patientPhone']?.toString();
                      if (phone == null) return const SizedBox.shrink();
                      return GestureDetector(
                        onTap: () async {
                          final uri = Uri(scheme: 'tel', path: phone);
                          if (await canLaunchUrl(uri)) await launchUrl(uri);
                        },
                        child: Container(
                          width: 42,
                          height: 42,
                          margin: const EdgeInsets.only(right: 8),
                          decoration: BoxDecoration(
                            color: AppTheme.ink,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.call_rounded, color: Colors.white, size: 20),
                        ),
                      );
                    }),
                    // Open turn-by-turn directions without a Maps SDK key.
                    CircleAvatar(
                      backgroundColor: AppTheme.ink,
                      child: IconButton(
                        icon: const Icon(Icons.navigation, color: Colors.white),
                        onPressed: _navDestination == null ? null : () async {
                          // Safe: ternary above guarantees non-null here
                          final dest = _navDestination!;
                          final lat = dest.latitude;
                          final lng = dest.longitude;
                          final uri = Uri.parse(
                            'https://www.openstreetmap.org/directions?'
                            'to=$lat%2C$lng',
                          );
                          await launchUrl(uri, mode: LaunchMode.externalApplication);
                        },
                      ),
                    ),
                  ],
                ),
                
                const SizedBox(height: 18),
                
                // Primary Action Button
                ElevatedButton(
                  onPressed: widget.isLoading || status == 'COMPLETED' ? null : widget.onStatusUpdate,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.ink,
                    disabledBackgroundColor: const Color(0xFFD4D4D8),
                    minimumSize: const Size.fromHeight(56),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    elevation: 0,
                  ),
                  child: widget.isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2.5,
                          ),
                        )
                      : Text(
                          nextActionText,
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w600,
                            fontSize: 16,
                            color: Colors.white,
                          ),
                        ),
                ),
                
                // Cancel removed — driver must complete the mission once accepted
              ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStepProgress(int stepIdx) {
    const labels = ['Assigned', 'En Route', 'On Site', 'Hospital', 'Done'];
    const completedColor = Color(0xFF1565C0);

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(5, (i) {
            final bool done = i < stepIdx;
            final bool active = i == stepIdx;
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: active ? 26 : 10,
                  height: 10,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(5),
                    color: done
                        ? completedColor
                        : active
                            ? Colors.green
                            : Colors.grey[300],
                  ),
                ),
                if (i < 4)
                  Container(
                    width: 14,
                    height: 2,
                    color: done ? completedColor : Colors.grey[300],
                  ),
              ],
            );
          }),
        ),
        const SizedBox(height: 6),
        Text(
          labels[stepIdx.clamp(0, 4)],
          style: const TextStyle(
            fontSize: 11,
            color: Colors.green,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
          ),
        ),
      ],
    );
  }
}
