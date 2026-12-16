import 'dart:async';

import 'package:dio/dio.dart';

import 'token_storage.dart';

/// Human-readable message from a Dio / DRF error.
String extractErrorMessage(Object? error, [String fallback = 'Something went wrong. Is the backend running?']) {
  if (error is DioException) {
    final data = error.response?.data;
    if (data is Map) {
      final detail = data['detail'];
      if (detail != null) return detail.toString();
      final parts = <String>[];
      data.forEach((k, v) {
        if (v is List) {
          parts.addAll(v.map((e) => e.toString()));
        } else if (v != null) {
          parts.add(v.toString());
        }
      });
      if (parts.isNotEmpty) return parts.join(' ');
    }
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.connectionError) {
      return 'Cannot connect to the server. Check your internet connection and try again.';
    }
    if (error.response?.statusCode == 401) return 'Session expired. Please log in again.';
    return fallback;
  }
  return fallback;
}

class ApiClient {
  final Dio dio;
  final TokenStorage tokens;
  void Function()? onSessionExpired;
  Future<bool>? _refreshInFlight;

  ApiClient(this.tokens, String baseUrl)
      : dio = Dio(BaseOptions(
          baseUrl: baseUrl.replaceAll(RegExp(r'/$'), ''),
          // 90s (not 15s): the free Render backend sleeps when idle and needs
          // ~30-60s to wake on the first request after being idle.
          connectTimeout: const Duration(seconds: 90),
          receiveTimeout: const Duration(minutes: 10),
          headers: {'Accept': 'application/json'},
        )) {
    dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        final access = await tokens.readAccess();
        if (access != null && access.isNotEmpty) {
          options.headers['Authorization'] = 'Bearer $access';
        }
        handler.next(options);
      },
      onError: (error, handler) async {
        final req = error.requestOptions;
        final isRefreshCall = req.path.contains('/auth/token/refresh') ||
            req.path.contains('/auth/login') ||
            req.path.contains('/auth/register');
        final alreadyRetried = req.extra['retried'] == true;
        if (error.response?.statusCode != 401 || isRefreshCall || alreadyRetried || req.extra['noAuthRetry'] == true) {
          handler.next(error);
          return;
        }
        final ok = await _refresh();
        if (!ok) {
          handler.next(error);
          return;
        }
        try {
          final access = await tokens.readAccess();
          req.headers['Authorization'] = 'Bearer $access';
          req.extra['retried'] = true;
          final response = await dio.fetch(req);
          handler.resolve(response);
        } on DioException catch (e) {
          handler.next(e);
        }
      },
    ));
  }

  Future<bool> _refresh() {
    return _refreshInFlight ??= _doRefresh().whenComplete(() => _refreshInFlight = null);
  }

  Future<bool> _doRefresh() async {
    final refresh = await tokens.readRefresh();
    if (refresh == null || refresh.isEmpty) {
      onSessionExpired?.call();
      return false;
    }
    try {
      final plain = Dio(BaseOptions(baseUrl: dio.options.baseUrl));
      final resp = await plain.post<Map<String, dynamic>>(
        '/api/auth/token/refresh/',
        data: {'refresh': refresh},
      );
      final newAccess = resp.data?['access']?.toString();
      final newRefresh = resp.data?['refresh']?.toString();
      if (newAccess == null || newAccess.isEmpty) {
        await tokens.clear();
        onSessionExpired?.call();
        return false;
      }
      if (newRefresh != null && newRefresh.isNotEmpty) {
        await tokens.save(access: newAccess, refresh: newRefresh);
      } else {
        await tokens.saveAccess(newAccess);
      }
      return true;
    } on DioException {
      await tokens.clear();
      onSessionExpired?.call();
      return false;
    }
  }
}
