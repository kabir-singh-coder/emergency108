import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/services/auth_session_service.dart';

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return ProfileRepository(ref.watch(apiClientProvider));
});

class ProfileRepository {
  final Dio _dio;

  ProfileRepository(this._dio);

  Future<void> updateProfile({
    required String name,
    required String address,
    required String gender,
    required String dateOfBirth, // Format: yyyy-MM-dd
    required int age,
    String? email,
    String? bloodGroup,
    String? allergies,
    String? conditions,
    String? emergencyContact,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('is_profile_complete', true);
      await prefs.setString('user_name', name);
      await prefs.setString('user_address', address);
      await prefs.setString('user_gender', gender);
      await prefs.setString('user_dob', dateOfBirth);
      await prefs.setInt('user_age', age);
      if (email != null) await prefs.setString('user_email', email);
      if (bloodGroup != null) {
        await prefs.setString('user_blood_group', bloodGroup);
      }
      if (allergies != null) await prefs.setString('user_allergies', allergies);
      if (conditions != null) {
        await prefs.setString('user_conditions', conditions);
      }
      if (emergencyContact != null) {
        await prefs.setString('user_emergency_contact', emergencyContact);
      }

      final token = await AuthSessionService().readAuthToken();
      if (token == null) {
        debugPrint('Profile saved locally; no authenticated server session.');
        return;
      }
      if (!AppConfig.hasBackend) {
        debugPrint('Profile saved locally; BACKEND_URL is not configured.');
        return;
      }

      await _dio.put(
        '/auth/profile',
        data: {
          'name': name,
          'address': address,
          'gender': gender,
          'dateOfBirth': dateOfBirth,
          'age': age,
          if (email != null && email.isNotEmpty) 'email': email,
          if (bloodGroup != null && bloodGroup.isNotEmpty && bloodGroup != 'Select') 
            'bloodGroup': bloodGroup,
          if (allergies != null) 'allergies': allergies,
          if (conditions != null) 'conditions': conditions,
          if (emergencyContact != null) 'emergencyContact': emergencyContact,
        },
        options: Options(
          headers: {'Authorization': 'Bearer $token'},
        ),
      );
      
    } catch (e) {
      if (e is DioException) {
        debugPrint('Profile sync unavailable; local profile is saved: $e');
        return;
      }
      rethrow;
    }
  }
  
  // Helper to get cached user profile
  Future<Map<String, String>> getUserProfile() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'name': prefs.getString('user_name') ?? '',
      'address': prefs.getString('user_address') ?? '',
      'email': prefs.getString('user_email') ?? '',
      'gender': prefs.getString('user_gender') ?? 'Male',
      'dob': prefs.getString('user_dob') ?? '',
      'bloodGroup': prefs.getString('user_blood_group') ?? 'Select',
      'allergies': prefs.getString('user_allergies') ?? '',
      'conditions': prefs.getString('user_conditions') ?? '',
      'emergencyContact': prefs.getString('user_emergency_contact') ?? '',
    };
  }

}
