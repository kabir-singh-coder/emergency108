import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/services/auth_session_service.dart';

final emergencyRepositoryProvider = Provider<EmergencyRepository>((ref) {
  return EmergencyRepository(ref.watch(apiClientProvider));
});

class EmergencyRepository {
  static const _activeKey = 'active_emergency_local';
  static const _historyKey = 'emergency_history_local';
  final Dio _dio;

  EmergencyRepository(this._dio);

  // 1. Create Emergency
  Future<Map<String, dynamic>> createEmergency({
    required double lat,
    required double lng,
    String? description,
    String? severity,
    String? type,
  }) async {
    final createdAt = DateTime.now().toIso8601String();
    final localId = -DateTime.now().millisecondsSinceEpoch;
    final record = <String, dynamic>{
      'id': localId,
      'clientRequestId': 'emergency-${localId.abs()}',
      'latitude': lat,
      'longitude': lng,
      'patientLat': lat,
      'patientLng': lng,
      'description': description ?? 'Emergency Request',
      'severityLevel': severity ?? 'CRITICAL',
      'type': type ?? 'MEDICAL',
      'status': 'CREATED',
      'createdAt': createdAt,
      'offline': true,
    };
    await _saveEmergency(record);
    if (!AppConfig.hasBackend) return record;
    try {
      final token = await _getToken();
      final response = await _dio
          .post(
            '/emergencies',
            data: {
              'latitude': lat,
              'longitude': lng,
              'description': description ?? 'Emergency Request',
              'severityLevel': severity ?? 'CRITICAL',
              'type': type ?? 'MEDICAL',
            },
            options: Options(headers: {
              'Authorization': 'Bearer $token',
              'Idempotency-Key': record['clientRequestId'],
            }),
          )
          .timeout(const Duration(seconds: 5));
      
      final result = Map<String, dynamic>.from(response.data as Map);
      if (result['id'] == null) {
        throw const FormatException('Emergency response did not contain an id');
      }
      record
        ..['id'] = result['id']
        ..['status'] = result['status'] ?? 'CREATED'
        ..['offline'] = false;
      await _saveEmergency(record);
      return result;
    } catch (e) {
      debugPrint('Emergency backend unavailable; stored SOS locally: $e');
      return record;
    }
  }

  // 2. Dispatch
  Future<void> dispatchEmergency(int id) async {
    try {
      if (id <= 0) throw StateError('Local emergency is not yet synced');
      final token = await _getToken();
      await _dio.post(
        '/emergencies/$id/dispatch',
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
    } catch (e) {
      debugPrint('Emergency dispatch sync unavailable: $e');
    }
    await _updateLocalEmergency({'status': 'DISPATCHED'});
  }

  // 3. Cancel
  Future<void> cancelEmergency(int id, {String? reason}) async {
    try {
      if (id <= 0) throw StateError('Local emergency is not yet synced');
      final token = await _getToken();
      await _dio.post(
        '/emergencies/$id/cancel',
        data: reason != null ? {'reason': reason} : null,
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
    } catch (e) {
      debugPrint('Emergency cancellation sync unavailable: $e');
    }
    await _updateLocalEmergency({
      'status': 'CANCELLED',
      if (reason != null) 'cancelReason': reason,
    });
  }



  // 5. Set Ownership (Safety Net)
  Future<void> setOwnership(int id, String emergencyFor) async {
    try {
      if (id <= 0) throw StateError('Local emergency is not yet synced');
      final token = await _getToken();
      await _dio.put(
        '/emergencies/$id/ownership',
        data: {'emergencyFor': emergencyFor},
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
    } catch (e) {
      debugPrint('Emergency ownership sync unavailable: $e');
    }
    await _updateLocalEmergency({'emergencyFor': emergencyFor});
  }

  // 6. Update AI Assessment
  // 6. Update AI Assessment
  Future<Map<String, dynamic>> updateAiAssessment(int id, {String? assessment, Map<String, dynamic>? triage}) async {
    try {
      if (id <= 0) throw StateError('Local emergency is not yet synced');
      final token = await _getToken();
      final data = <String, dynamic>{};
      if (assessment != null) data['assessment'] = assessment;
      if (triage != null) data['triage'] = triage;

      final response = await _dio.post(
        '/emergencies/$id/ai-assessment',
        data: data,
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
      return response.data;
    } catch (e) {
      debugPrint('Emergency assessment sync unavailable: $e');
      return {'offline': true, 'assessment': assessment, 'triage': triage};
    }
  }

  Future<Map<String, dynamic>> trackEmergency(int id) async {
    if (id <= 0) {
      return await _readActiveEmergency() ??
          <String, dynamic>{'id': id, 'status': 'CREATED', 'offline': true};
    }
    try {
      if (id <= 0) throw StateError('Local emergency is not yet synced');
      final token = await _getToken();
      final response = await _dio.get(
        '/emergencies/$id/track',
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
      final tracking = Map<String, dynamic>.from(response.data as Map);
      await _saveEmergency(tracking);
      return tracking;
    } catch (e) {
      final local = await _readActiveEmergency();
      if (local != null) return local;
      throw _handleError(e);
    }
  }

  Future<Map<String, dynamic>?> getMyActiveEmergency() async {
    if (!AppConfig.hasBackend) return _readNonterminalActiveEmergency();
    await syncPendingEmergencies();
    try {
      final token = await _getToken();
      final response = await _dio.get(
        '/emergencies/my-active',
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
      if (response.data is Map<String, dynamic>) {
        final active = response.data as Map<String, dynamic>;
        await _saveEmergency(active);
        return active;
      }
      if (response.data is Map) {
        final active = Map<String, dynamic>.from(response.data as Map);
        await _saveEmergency(active);
        return active;
      }
      return _readActiveEmergency();
    } on DioException catch (e) {
      if (e.response?.statusCode == 204 || e.response?.statusCode == 404) {
        return _readNonterminalActiveEmergency();
      }
      final local = await _readNonterminalActiveEmergency();
      if (local != null) return local;
      throw _handleError(e);
    } catch (e) {
      debugPrint('Active emergency lookup unavailable: $e');
      return _readNonterminalActiveEmergency();
    }
  }

  Future<void> syncPendingEmergencies() async {
    if (!AppConfig.hasBackend) return;
    final prefs = await SharedPreferences.getInstance();
    final history = prefs.getStringList(_historyKey) ?? [];
    late final String token;
    try {
      token = await _getToken();
    } catch (error) {
      debugPrint('Pending emergency sync deferred until sign-in: $error');
      return;
    }
    var changed = false;
    for (var index = 0; index < history.length; index++) {
      Map<String, dynamic> record;
      try {
        record = Map<String, dynamic>.from(jsonDecode(history[index]) as Map);
      } catch (error) {
        debugPrint('Skipping invalid local emergency history entry: $error');
        continue;
      }
      if (record['offline'] != true) continue;
      final localId = record['id']?.toString();
      final previousStatus = record['status'];
      try {
        final response = await _dio
            .post(
              '/emergencies',
              data: {
                'latitude': record['latitude'],
                'longitude': record['longitude'],
                'description': record['description'],
                'severityLevel': record['severityLevel'],
                'type': record['type'],
              },
              options: Options(headers: {
                'Authorization': 'Bearer $token',
                'Idempotency-Key': record['clientRequestId'],
              }),
            )
            .timeout(const Duration(seconds: 5));
        final remote = Map<String, dynamic>.from(response.data as Map);
        final remoteId = remote['id'];
        if (remoteId == null) {
          throw const FormatException('Emergency response did not contain an id');
        }
        record
          ..['id'] = remoteId
          ..['offline'] = false
          ..['status'] = previousStatus == 'DISPATCHED'
              ? 'DISPATCHED'
              : remote['status'] ?? previousStatus;
        if (record['emergencyFor'] != null) {
          await _dio.put(
            '/emergencies/$remoteId/ownership',
            data: {'emergencyFor': record['emergencyFor']},
            options: Options(headers: {'Authorization': 'Bearer $token'}),
          );
        }
        if (previousStatus == 'DISPATCHED') {
          await _dio.post(
            '/emergencies/$remoteId/dispatch',
            options: Options(headers: {'Authorization': 'Bearer $token'}),
          );
        }
        history[index] = jsonEncode(record);
        changed = true;
        final activeJson = prefs.getString(_activeKey);
        if (activeJson != null) {
          final active = Map<String, dynamic>.from(jsonDecode(activeJson) as Map);
          if (active['id']?.toString() == localId) {
            await prefs.setString(_activeKey, history[index]);
          }
        }
      } catch (error) {
        debugPrint('Pending emergency sync deferred: $error');
        break;
      }
    }
    if (changed) await prefs.setStringList(_historyKey, history);
  }

  Future<Map<String, dynamic>?> _readNonterminalActiveEmergency() async {
    final record = await _readActiveEmergency();
    if (const {'CANCELLED', 'COMPLETED'}.contains(record?['status'])) {
      return null;
    }
    return record;
  }

  Future<void> _saveEmergency(Map<String, dynamic> record) async {
    final prefs = await SharedPreferences.getInstance();
    final value = jsonEncode(record);
    await prefs.setString(_activeKey, value);
    final history = prefs.getStringList(_historyKey) ?? [];
    final id = record['id']?.toString();
    history.removeWhere((item) {
      try {
        return (jsonDecode(item) as Map<String, dynamic>)['id']?.toString() ==
            id;
      } catch (_) {
        return false;
      }
    });
    history.insert(0, value);
    await prefs.setStringList(_historyKey, history.take(100).toList());
  }

  Future<void> _updateLocalEmergency(Map<String, dynamic> updates) async {
    final record = await _readActiveEmergency();
    if (record == null) return;
    record.addAll(updates);
    await _saveEmergency(record);
  }

  Future<Map<String, dynamic>?> _readActiveEmergency() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_activeKey);
    if (value == null) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(value) as Map);
    } catch (error) {
      debugPrint('Ignoring invalid local emergency state: $error');
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> getEmergencyHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final history = prefs.getStringList(_historyKey) ?? [];
    final records = <Map<String, dynamic>>[];
    for (final entry in history) {
      try {
        records.add(Map<String, dynamic>.from(jsonDecode(entry) as Map));
      } on FormatException catch (error) {
        debugPrint('Skipping invalid local emergency history entry: $error');
      } on TypeError catch (error) {
        debugPrint('Skipping malformed local emergency history entry: $error');
      }
    }
    return records;
  }

  Future<String> _getToken() async {
    final token = await AuthSessionService().readAuthToken();
    if (token == null) throw Exception('Auth Token not found');
    return token;
  }

  Exception _handleError(dynamic error) {
    if (error is DioException) {
      if (error.response != null) {
        final data = error.response?.data;
        if (data is Map && data['message'] != null) {
          return Exception(data['message'].toString());
        }
        if (data is String && data.isNotEmpty) {
          return Exception(data);
        }
        return Exception('API Error');
      }
      return Exception('Network Error: ${error.message}');
    }
    return Exception(error.toString());
  }
}
