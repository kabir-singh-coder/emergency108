import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';
import '../../../../core/theme/app_theme.dart';

class DriverDashboardView extends StatefulWidget {
  final bool isOnline;
  final bool isLoading;
  final VoidCallback onToggleOnline;
  final Position? currentPosition;

  const DriverDashboardView({
    super.key,
    required this.isOnline,
    required this.isLoading,
    required this.onToggleOnline,
    this.currentPosition,
  });

  @override
  State<DriverDashboardView> createState() => _DriverDashboardViewState();
}

class _DriverDashboardViewState extends State<DriverDashboardView> {
  final MapController _mapController = MapController();
  bool _mapReady = false;
  bool _hasFocusedDriverOnce = false;

  Future<void> _focusOnDriver(Position position, {bool forceZoom = false}) async {
    if (!_mapReady) return;
    _mapController.move(
      LatLng(position.latitude, position.longitude),
      forceZoom ? 17 : 16.2,
    );
  }

  @override
  void didUpdateWidget(DriverDashboardView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Quickly focus with zoom when first GPS fix arrives, then keep smooth updates.
    if (widget.currentPosition != null &&
        widget.currentPosition != oldWidget.currentPosition &&
        _mapReady) {
      _focusOnDriver(
        widget.currentPosition!,
        forceZoom: oldWidget.currentPosition == null || !_hasFocusedDriverOnce,
      );
      _hasFocusedDriverOnce = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isOnline) {
      return _buildOnlineView();
    }
    return _buildOfflineView();
  }

  // ── ONLINE: full-screen map + floating button ───────────────────────────────
  Widget _buildOnlineView() {
    final pos = widget.currentPosition;
    final driverMarkers = pos != null
        ? [
            Marker(
              point: LatLng(pos.latitude, pos.longitude),
              width: 48,
              height: 56,
              child: const Tooltip(
                message: 'You are here',
                child: Icon(Icons.location_on, color: Colors.blue, size: 42),
              ),
            ),
          ]
        : <Marker>[];

    return Stack(
      children: [
        // ── Background map ──
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: pos == null
                ? const LatLng(20.5937, 78.9629)
                : LatLng(pos.latitude, pos.longitude),
            initialZoom: pos == null ? 5 : 16.2,
            onMapReady: () {
              _mapReady = true;
              if (pos != null) {
                _focusOnDriver(pos, forceZoom: true);
                _hasFocusedDriverOnce = true;
              }
            },
          ),
          children: [
            TileLayer(
              urlTemplate:
                  'https://a.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}@2x.png',
              userAgentPackageName: 'com.emergency108.app',
            ),
            MarkerLayer(markers: driverMarkers),
            const RichAttributionWidget(
              attributions: [TextSourceAttribution('© OpenStreetMap contributors')],
            ),
          ],
        ),

        // ── Bottom panel: status + button ──
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: _buildOnlineBottomPanel(),
        ),
      ],
    );
  }

  Widget _buildOnlineBottomPanel() {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppTheme.line),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: AppTheme.ink,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppTheme.green,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'ONLINE · Awaiting Requests',
                  style: GoogleFonts.inter(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    letterSpacing: 0.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 56,
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: widget.isLoading ? null : widget.onToggleOnline,
              icon: widget.isLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.power_settings_new_rounded),
              label: const Text('Go offline'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.ink,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── OFFLINE: simple centered layout ────────────────────────────────────────
  Widget _buildOfflineView() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Verified badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.green.withOpacity(0.1),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.green.withOpacity(0.3)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.verified, color: Colors.green[700], size: 18),
                const SizedBox(width: 8),
                Text(
                  'VERIFIED PARTNER',
                  style: GoogleFonts.inter(
                    color: Colors.green[700],
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 40),

          Text(
            'You are Offline',
            style: GoogleFonts.poppins(
              color: AppTheme.ink,
              fontSize: 32,
              fontWeight: FontWeight.bold,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 10),

          Text(
            'Go online to receive requests',
            style: GoogleFonts.inter(color: Colors.black54, fontSize: 16),
          ),
          const SizedBox(height: 32),
          SizedBox(
            height: 56,
            width: 260,
            child: ElevatedButton.icon(
              onPressed: widget.isLoading ? null : widget.onToggleOnline,
              icon: widget.isLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.power_settings_new_rounded),
              label: const Text('Go online'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.ink,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
