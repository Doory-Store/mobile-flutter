import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Where the buyer's Sanctum token lives. Only [SecureTokenStore]
/// (Keychain / Keystore) is used in the app; never SharedPreferences.
abstract interface class TokenStore {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> clear();
}

class SecureTokenStore implements TokenStore {
  const SecureTokenStore([this._storage = const FlutterSecureStorage()]);

  static const key = 'doory_token';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() async {
    try {
      final value = await _storage.read(key: key);
      return value == null || value.isEmpty ? null : value;
    } catch (_) {
      // Unreadable keystore (e.g. restored backup): treat as signed out.
      return null;
    }
  }

  @override
  Future<void> write(String token) => _storage.write(key: key, value: token);

  @override
  Future<void> clear() async {
    try {
      await _storage.delete(key: key);
    } catch (_) {}
  }
}

/// Test double; also handy for previews.
class MemoryTokenStore implements TokenStore {
  MemoryTokenStore([this.value]);

  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String token) async => value = token;

  @override
  Future<void> clear() async => value = null;
}

/// In-memory copy of the token so every request does not hit the keystore.
/// Notifies when the token appears or is cleared (login, logout, a 401).
class AuthTokenHolder extends ChangeNotifier {
  AuthTokenHolder(this._store);

  final TokenStore _store;
  String? _token;
  bool _loaded = false;

  String? get token => _token;
  bool get hasToken => _token != null;
  bool get loaded => _loaded;

  Future<String?> load() async {
    if (_loaded) return _token;
    _token = await _store.read();
    _loaded = true;
    return _token;
  }

  Future<void> save(String token) async {
    await _store.write(token);
    _token = token;
    _loaded = true;
    notifyListeners();
  }

  /// Always clears the in-memory copy, even when the keystore delete fails.
  Future<void> clear() async {
    final had = _token != null;
    _token = null;
    _loaded = true;
    try {
      await _store.clear();
    } finally {
      if (had) notifyListeners();
    }
  }

  // Never print the token.
  @override
  String toString() => 'AuthTokenHolder(hasToken: $hasToken)';
}

/// Adds `Authorization: Bearer …` when a token is held, and clears it on a
/// 401 from a request that carried it (revoked, expired, or replaced by a
/// login on another device: one active token per buyer).
///
/// Logs nothing: no headers, bodies, phone numbers, codes or tokens.
class AuthInterceptor extends Interceptor {
  AuthInterceptor(this.tokens);

  final AuthTokenHolder tokens;

  static const _flag = 'doory.auth.bearer';

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.headers['Accept-Language'] = 'ar';
    final token = tokens.token;
    if (token != null) {
      options.headers['Authorization'] = 'Bearer $token';
      options.extra[_flag] = token;
    } else {
      options.headers.remove('Authorization');
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final sent = err.requestOptions.extra[_flag];
    // Only when the token that failed is still the current one (a newer
    // login must not be undone by a late 401 for the old token).
    if (err.response?.statusCode == 401 &&
        sent != null &&
        sent == tokens.token) {
      await tokens.clear();
    }
    handler.next(err);
  }
}
