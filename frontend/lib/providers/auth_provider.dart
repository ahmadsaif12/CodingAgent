import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config/app_config.dart';
import '../models/user.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/token_storage.dart';

final tokenStorageProvider = Provider<TokenStorage>((ref) => TokenStorage());

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(ref.watch(tokenStorageProvider), AppConfig.apiBaseUrl);
});

final authServiceProvider = Provider<AuthService>((ref) {
  return AuthService(ref.watch(apiClientProvider), ref.watch(tokenStorageProvider));
});

enum AuthStatus { unknown, authenticated, unauthenticated }

class AuthState {
  final AuthStatus status;
  final AppUser? user;
  final String? error;
  final bool busy;
  const AuthState({this.status = AuthStatus.unknown, this.user, this.error, this.busy = false});

  AuthState copyWith({AuthStatus? status, AppUser? user, String? error, bool? busy, bool clearError = false}) =>
      AuthState(
        status: status ?? this.status,
        user: user ?? this.user,
        error: clearError ? null : (error ?? this.error),
        busy: busy ?? this.busy,
      );
}

class AuthNotifier extends StateNotifier<AuthState> {
  final AuthService _auth;
  final TokenStorage _tokens;

  AuthNotifier(this._auth, this._tokens, ApiClient api) : super(const AuthState()) {
    api.onSessionExpired = () {
      if (state.status == AuthStatus.authenticated) {
        state = const AuthState(status: AuthStatus.unauthenticated, error: 'Session expired. Please log in again.');
      }
    };
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final access = await _tokens.readAccess();
    if (access == null || access.isEmpty) {
      state = const AuthState(status: AuthStatus.unauthenticated);
      return;
    }
    try {
      final user = await _auth.fetchProfile();
      state = AuthState(status: AuthStatus.authenticated, user: user);
    } catch (_) {
      state = const AuthState(status: AuthStatus.unauthenticated);
    }
  }

  Future<void> _run(Future<AppUser> Function() action) async {
    state = state.copyWith(busy: true, clearError: true);
    try {
      final user = await action();
      state = AuthState(status: AuthStatus.authenticated, user: user);
    } catch (e) {
      state = state.copyWith(status: AuthStatus.unauthenticated, busy: false, error: extractErrorMessage(e));
    }
  }

  Future<void> login(String identifier, String password) =>
      _run(() => _auth.login(identifier.trim(), password));

  /// Creates the account but stays unauthenticated: the UI then switches to
  /// the login form. Returns true only when registration succeeded.
  Future<bool> register({
    required String fullName,
    required String username,
    required String email,
    required String password,
  }) async {
    state = state.copyWith(busy: true, clearError: true);
    try {
      await _auth.register(fullName: fullName, username: username, email: email, password: password);
      await _tokens.clear();
      state = const AuthState(status: AuthStatus.unauthenticated);
      return true;
    } catch (e) {
      state = state.copyWith(status: AuthStatus.unauthenticated, busy: false, error: extractErrorMessage(e));
      return false;
    }
  }

  Future<void> logout() async {
    state = state.copyWith(busy: true);
    await _auth.logout();
    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  Future<void> refreshProfile() async {
    try {
      final user = await _auth.fetchProfile();
      state = state.copyWith(user: user, status: AuthStatus.authenticated, clearError: true);
    } catch (_) {
      // keep current state; profile screen surfaces errors on actions
    }
  }

  Future<bool> updateProfile({required String fullName, required String username, required String email}) async {
    state = state.copyWith(busy: true, clearError: true);
    try {
      final user = await _auth.updateProfile(fullName: fullName, username: username, email: email);
      state = AuthState(status: AuthStatus.authenticated, user: user);
      return true;
    } catch (e) {
      state = state.copyWith(busy: false, error: extractErrorMessage(e));
      return false;
    }
  }

  Future<bool> changePassword(String current, String next) async {
    state = state.copyWith(busy: true, clearError: true);
    try {
      await _auth.changePassword(current, next);
      state = state.copyWith(busy: false);
      return true;
    } catch (e) {
      state = state.copyWith(busy: false, error: extractErrorMessage(e));
      return false;
    }
  }

  void clearError() => state = state.copyWith(clearError: true);
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier(
    ref.watch(authServiceProvider),
    ref.watch(tokenStorageProvider),
    ref.watch(apiClientProvider),
  );
});
