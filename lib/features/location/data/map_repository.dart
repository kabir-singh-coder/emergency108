import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'hospital_model.dart';

final mapRepositoryProvider = Provider<MapRepository>((ref) {
  return MapRepository();
});

class MapRepository {
  static const _hospitalCacheKey = 'nearby_hospitals_cache';
  bool lastHospitalLookupWasCached = false;
  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 15),
    headers: const {'User-Agent': 'com.emergency.emergency108'},
  ));

  Future<List<HospitalModel>> getNearbyHospitals(
    double latitude,
    double longitude,
  ) async {
    lastHospitalLookupWasCached = false;
    try {
      final response = await _dio.post(
        'https://overpass-api.de/api/interpreter',
        data: {
          'data':
          '[out:json][timeout:12];'
          '(node["amenity"~"^(hospital|clinic)$"](around:5000,$latitude,$longitude);'
          'way["amenity"~"^(hospital|clinic)$"](around:5000,$latitude,$longitude);'
          'relation["amenity"~"^(hospital|clinic)$"](around:5000,$latitude,$longitude);'
          ');out center tags;',
        },
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );
      final elements = (response.data as Map<String, dynamic>)['elements'] as List;
      final facilities = <HospitalModel>[];
      for (final raw in elements) {
        if (raw is! Map<String, dynamic>) continue;
        final tags = raw['tags'];
        if (tags is! Map<String, dynamic>) continue;
        final coordinates = raw['center'] as Map<String, dynamic>? ?? raw;
        final lat = (coordinates['lat'] as num?)?.toDouble();
        final lon = (coordinates['lon'] as num?)?.toDouble();
        if (lat == null || lon == null) continue;
        final idValue = raw['id'];
        final id = idValue is int ? idValue : int.tryParse('$idValue');
        if (id == null) continue;
        final name = tags['name']?.toString().trim();
        final distance = Geolocator.distanceBetween(latitude, longitude, lat, lon);
        facilities.add(HospitalModel(
          id: id,
          name: name == null || name.isEmpty
              ? (tags['amenity'] == 'clinic' ? 'Clinic' : 'Hospital')
              : name,
          latitude: lat,
          longitude: lon,
          address: tags['addr:full']?.toString(),
          phone: tags['phone']?.toString(),
          distanceKm: distance / 1000,
        ));
      }
      facilities.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
      final nearby = facilities.take(100).toList();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _hospitalCacheKey,
        jsonEncode(nearby.map((hospital) => hospital.toJson()).toList()),
      );
      return nearby;
    } catch (error) {
      lastHospitalLookupWasCached = true;
      debugPrint('Nearby hospital lookup failed; using cached facilities: $error');
      return _getCachedHospitals(latitude, longitude);
    }
  }

  Future<List<HospitalModel>> _getCachedHospitals(
    double latitude,
    double longitude,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString(_hospitalCacheKey);
    if (cached == null) return const [];
    try {
      final items = jsonDecode(cached) as List;
      final facilities = items
          .whereType<Map<String, dynamic>>()
          .map(HospitalModel.fromJson)
          .where((hospital) =>
              Geolocator.distanceBetween(
                latitude,
                longitude,
                hospital.latitude,
                hospital.longitude,
              ) <=
              5000)
          .map((hospital) => hospital.copyWith(
                distanceKm: Geolocator.distanceBetween(
                      latitude,
                      longitude,
                      hospital.latitude,
                      hospital.longitude,
                    ) /
                    1000,
              ))
          .toList()
        ..sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
      return facilities;
    } catch (error) {
      debugPrint('Cached hospital data is invalid: $error');
      return const [];
    }
  }

  Future<List<LatLng>> getRouteCoordinates(
    LatLng origin,
    LatLng destination,
  ) async {
    try {
      final response = await _dio.get(
        'https://router.project-osrm.org/route/v1/driving/'
        '${origin.longitude},${origin.latitude};'
        '${destination.longitude},${destination.latitude}',
        queryParameters: const {'overview': 'full', 'geometries': 'geojson'},
      );
      final routes = (response.data as Map<String, dynamic>)['routes'] as List;
      if (routes.isEmpty) return [origin, destination];
      final coordinates =
          (routes.first as Map<String, dynamic>)['geometry']['coordinates'] as List;
      return coordinates
          .whereType<List>()
          .map((point) => LatLng(
                (point[1] as num).toDouble(),
                (point[0] as num).toDouble(),
              ))
          .toList();
    } catch (error) {
      debugPrint('OSRM route lookup failed; drawing a direct route: $error');
      return [origin, destination];
    }
  }
}
