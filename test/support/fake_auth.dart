import 'package:doory_mobile/core/network/api_transport.dart';
import 'package:doory_mobile/features/auth/google_sign_in_gateway.dart';

typedef AuthCall = ({String method, String path, Object? data});

/// Records auth writes; [onWrite] answers or throws. No network.
///
/// [calls] keeps the `/auth/*` and `/me*` calls; the account-data writes a
/// signed-in app also sends (cart, favorites, …) go to [accountCalls].
class FakeAuthWrites implements AuthWriteTransport {
  FakeAuthWrites(this.onWrite);

  final Future<dynamic> Function(String method, String path, Object? data)
  onWrite;
  final List<AuthCall> calls = [];
  final List<AuthCall> accountCalls = [];

  /// Headers sent with POSTs (Idempotency-Key), in order.
  final List<Map<String, String>> headers = [];

  Future<dynamic> _record(String method, String path, Object? data) {
    final call = (method: method, path: path, data: data);
    final auth = path.startsWith('/auth/') || path.startsWith('/me');
    (auth ? calls : accountCalls).add(call);
    return onWrite(method, path, data);
  }

  @override
  Future<dynamic> post(
    String path, {
    Object? data,
    Map<String, String>? headers,
  }) {
    if (headers != null) this.headers.add(headers);
    return _record('POST', path, data);
  }

  @override
  Future<dynamic> patch(
    String path, {
    Object? data,
    Map<String, String>? headers,
  }) => _record('PATCH', path, data);

  @override
  Future<dynamic> delete(String path, {Map<String, String>? headers}) =>
      _record('DELETE', path, null);
}

const testPhone = '+963944123456';

Map<String, dynamic> tokenResponse({String token = 'tok-1'}) => {
  'token': token,
  'token_type': 'Bearer',
  'user': {'id': 35, 'phone': testPhone, 'name': 'أحمد'},
};

/// A happy-path server: OTP 202 with a simulation code, verify/login ok,
/// logout 204.
FakeAuthWrites happyAuth({String token = 'tok-1'}) =>
    FakeAuthWrites((method, path, data) async {
      switch (path) {
        case '/auth/otp':
          return {'expires_in': 300, 'simulation_code': '383514'};
        case '/auth/otp/verify':
        case '/auth/login':
          return tokenResponse(token: token);
        case '/auth/logout':
          return null;
        case '/me':
          return tokenResponse(token: token)['user'];
        case '/auth/social/google':
          return tokenResponse(token: token);
        case '/me/credentials':
          final body = Map<String, dynamic>.from(data as Map? ?? const {});
          return {
            ...tokenResponse(token: token)['user'] as Map<String, dynamic>,
            'email': body['email'],
          };
        case '/me/data-requests':
          return {'public_id': 'x', 'type': 'deletion', 'status': 'completed'};
        case '/me/phone-change/request-old':
        case '/me/phone-change/request-new':
          return {'expires_in': 300};
        case '/me/phone-change/complete':
          return {'phone': (data as Map)['new_phone']};
      }
      if (method == 'DELETE' && path.startsWith('/me/sessions/')) return null;
      throw StateError('unexpected $method $path');
    });

/// A fake Google account picker: no plugin, no network.
class FakeGoogleSignIn implements GoogleIdTokenSource {
  FakeGoogleSignIn({this.configured = true, this.token = 'google-id-token'});

  @override
  final bool configured;

  /// Null = the buyer cancels the picker.
  final String? token;
  int picks = 0;
  int signOuts = 0;

  @override
  Future<String?> idToken() async {
    picks++;
    return token;
  }

  @override
  Future<void> signOut() async => signOuts++;
}
