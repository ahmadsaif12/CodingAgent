import 'package:dio/dio.dart';

import '../models/user.dart';
import 'api_client.dart';
import 'token_storage.dart';

class AuthService {
  final ApiClient api;
  final TokenStorage tokens;
  AuthService(this.api, this.tokens);

  Dio get _dio => api.dio;

  Future<AppUser> _storeTokens(Map<String, dynamic> data) async {
    await tokens.save(
      access: data['access'].toString(),
      refresh: data['refresh'].toString(),
    );
    return AppUser.fromJson(data['user'] as Map<String, dynamic>);
  }

  Future<AppUser> register({
    required String fullName,
    required String username,
    required String email,
    required String password,
  }) async {
    final resp = await _dio.post<Map<String, dynamic>>('/api/auth/register/', data: {
      'full_name': fullName,
      'username': username,
      'email': email,
      'password': password,
      'password_confirm': password,
    });
    // Registration does NOT log the user in: the backend still returns fresh
    // tokens, but we deliberately ignore them so the flow lands back on the
    // login form (the user then signs in explicitly with the new account).
    final data = resp.data ?? const <String, dynamic>{};
    final userJson = data['user'];
    if (userJson is Map<String, dynamic>) return AppUser.fromJson(userJson);
    return AppUser.fromJson(data);
  }

  Future<AppUser> login(String identifier, String password) async {
    final resp = await _dio.post<Map<String, dynamic>>('/api/auth/login/', data: {
      'identifier': identifier,
      'password': password,
    });
    return _storeTokens(resp.data!);
  }

  Future<AppUser> fetchProfile() async {
    final resp = await _dio.get<Map<String, dynamic>>('/api/auth/profile/');
    return AppUser.fromJson(resp.data!);
  }

  Future<AppUser> updateProfile({
    required String fullName,
    required String username,
    required String email,
  }) async {
    final resp = await _dio.patch<Map<String, dynamic>>('/api/auth/profile/', data: {
      'full_name': fullName,
      'username': username,
      'email': email,
    });
    return AppUser.fromJson(resp.data!);
  }

  Future<void> changePassword(String current, String next) async {
    final resp = await _dio.post<Map<String, dynamic>>('/api/auth/change-password/', data: {
      'current_password': current,
      'new_password': next,
    });
    // Backend issues fresh tokens after a password change.
    if (resp.data?['access'] != null && resp.data?['refresh'] != null) {
      await tokens.save(access: resp.data!['access'].toString(), refresh: resp.data!['refresh'].toString());
    }
  }

  Future<Map<String, dynamic>> requestPasswordReset(String email) async {
    final resp = await _dio.post<Map<String, dynamic>>('/api/auth/password-reset/', data: {'email': email});
    return resp.data ?? {};
  }

  Future<void> confirmPasswordReset(String uid, String token, String newPassword) async {
    await _dio.post<Map<String, dynamic>>('/api/auth/password-reset/confirm/', data: {
      'uid': uid,
      'token': token,
      'new_password': newPassword,
    });
  }

  Future<void> logout() async {
    final refresh = await tokens.readRefresh();
    try {
      if (refresh != null && refresh.isNotEmpty) {
        await _dio.post('/api/auth/logout/', data: {'refresh': refresh});
      }
    } on DioException {
      // Even if the server call fails, local tokens are cleared below.
    } finally {
      await tokens.clear();
    }
  }
}
