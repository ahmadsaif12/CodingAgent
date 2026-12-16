import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/models/user.dart';
import 'package:frontend/providers/auth_provider.dart';
import 'package:frontend/services/api_client.dart';
import 'package:frontend/services/auth_service.dart';
import 'package:frontend/services/token_storage.dart';

class _FakeTokens extends TokenStorage {
  String? access;
  String? refresh;
  int saveCalls = 0;
  int clearCalls = 0;

  @override
  Future<String?> readAccess() async => access;

  @override
  Future<String?> readRefresh() async => refresh;

  @override
  Future<void> save({required String access, required String refresh}) async {
    saveCalls++;
    this.access = access;
    this.refresh = refresh;
  }

  @override
  Future<void> saveAccess(String access) async {
    saveCalls++;
    this.access = access;
  }

  @override
  Future<void> clear() async {
    clearCalls++;
    access = null;
    refresh = null;
  }
}

class _FakeAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    const user = {'id': 1, 'username': 'alice', 'email': 'alice@example.com', 'full_name': 'Alice'};
    final isRegister = options.path.contains('/auth/register/');
    final body = isRegister
        ? jsonEncode({'user': user})
        : jsonEncode({'user': user, 'access': 'access-1', 'refresh': 'refresh-1'});
    return ResponseBody.fromString(
      body,
      isRegister ? 201 : 200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  ({AuthNotifier notifier, _FakeTokens tokens}) buildNotifier() {
    final tokens = _FakeTokens();
    final api = ApiClient(tokens, 'http://test.local');
    api.dio.httpClientAdapter = _FakeAdapter();
    final auth = AuthService(api, tokens);
    return (notifier: AuthNotifier(auth, tokens, api), tokens: tokens);
  }

  test('register creates the account but stays unauthenticated', () async {
    final (:notifier, :tokens) = buildNotifier();
    await Future<void>.delayed(Duration.zero);
    expect(notifier.state.status, AuthStatus.unauthenticated);

    final ok = await notifier.register(
      fullName: 'Alice',
      username: 'alice',
      email: 'alice@example.com',
      password: 'Str0ng!Pass99',
    );

    expect(ok, isTrue);
    expect(notifier.state.status, AuthStatus.unauthenticated);
    expect(tokens.saveCalls, 0);
    expect(tokens.clearCalls, greaterThanOrEqualTo(1));
    expect(tokens.access, isNull);
  });

  test('login authenticates and stores tokens', () async {
    final (:notifier, :tokens) = buildNotifier();
    await Future<void>.delayed(Duration.zero);

    await notifier.login('alice@example.com', 'Str0ng!Pass99');

    expect(notifier.state.status, AuthStatus.authenticated);
    expect(notifier.state.user, isA<AppUser>());
    expect(tokens.access, 'access-1');
    expect(tokens.refresh, 'refresh-1');
  });
}
