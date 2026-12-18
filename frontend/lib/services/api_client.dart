import 'dart:async';

import 'package:dio/dio.dart';

import 'token_storage.dart';

/// Human-readable message from a Dio / DRF error.
String extractErrorMessage(Object? error,
    [String fallback = 'Something went wrong. Please try again.']) {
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
    // Non-JSON error body (e.g. an HTML gateway page from a sleeping proxy).
    if (data is String) {
      final trimmed = data.trimLeft();
      if (trimmed.isNotEmpty && !trimmed.startsWith('<') && trimmed.length < 200) {
        return trimmed;
      }
    }

    final code = error.response?.statusCode;
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return 'The server is taking too long to respond. It may be starting up — please try again in a moment.';
      case DioExceptionType.badCertificate:
        return 'Secure connection failed. Please check your network and try again.';
      case DioExceptionType.connectionError:
        return 'Cannot connect to the server. Check your internet connection and try again.';
      case DioExceptionType.cancel:
        return 'Request was cancelled.';
      case DioExceptionType.badResponse:
        if (code == 400) return 'Invalid request. Please check your details and try again.';
        if (code == 401) {
          final path = error.requestOptions.path;
          if (path.contains('/auth/login')) {
            return 'Incorrect email/username or password.';
          }
          return 'Session expired. Please log in again.';
        }
        if (code == 403) return 'You do not have permission to do this.';
        if (code == 404) return 'Service not found. Please try again later.';
        if (code == 429) return 'Too many attempts. Please wait a moment and try again.';
        if (code == 502 || code == 503 || code == 504) {
          return 'Server is unavailable right now (it may be starting up). Please try again in a moment.';
        }
        if (code != null && code >= 500) return 'Server error. Please try again later.';
        if (code != null) return 'Request failed ($code). Please try again.';
        return fallback;
      case DioExceptionType.unknown:
        final msg = (error.message ?? error.error?.toString() ?? '').toLowerCase();
        if (msg.contains('socket') ||
            msg.contains('network') ||
            msg.contains('host') ||
            msg.contains('connection') ||
            msg.contains('dns') ||
            msg.contains('handshake') ||
            msg.contains('failed host lookup')) {
          return 'Cannot connect to the server. Check your internet connection and try again.';
        }
        return fallback;
      default:
        return fallback;
    }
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

        // Render free tier cold starts can return 502/503/504 while waking up.
        // Retry a couple of times with a short delay so the first tap on a
        // sleeping backend succeeds instead of showing a confusing error.
        final status = error.response?.statusCode;
        final isGatewayError = status == 502 || status == 503 || status == 504;
        final gatewayRetries = (req.extra['gatewayRetries'] as int?) ?? 0;
        if (isGatewayError && gatewayRetries < 2) {
          req.extra['gatewayRetries'] = gatewayRetries + 1;
          await Future<void>.delayed(const Duration(seconds: 3));
          try {
            final response = await dio.fetch(req);
            handler.resolve(response);
            return;
          } on DioException catch (e) {
            // Fall through with the latest error (may retry again below).
            error = e;
            final retryStatus = e.response?.statusCode;
            final retryGateway = retryStatus == 502 || retryStatus == 503 || retryStatus == 504;
            final retriesSoFar = (req.extra['gatewayRetries'] as int?) ?? 0;
            if (retryGateway && retriesSoFar < 2) {
              req.extra['gatewayRetries'] = retriesSoFar + 1;
              await Future<void>.delayed(const Duration(seconds: 4));
              try {
                final response = await dio.fetch(req);
                handler.resolve(response);
                return;
              } on DioException catch (e2) {
                error = e2;
              }
            }
          }
        }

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
