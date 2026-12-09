import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:doory_mobile/app/router.dart';
import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/network/api_transport.dart';
import 'package:doory_mobile/core/network/auth_token.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/models/commerce_models.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/auth/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_auth.dart';
import '../support/fake_transport.dart';

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

Future<(ProviderContainer, MemoryTokenStore, SharedPreferences)> _container({
  required FakeAuthWrites writes,
  String? storedToken,
  Future<dynamic> Function(String path)? onGet,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final store = MemoryTokenStore(storedToken);
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      appConfigProvider.overrideWithValue(_config),
      tokenStoreProvider.overrideWithValue(store),
      apiTransportProvider.overrideWith(
        (ref) => FakeTransport((path, query) async {
          if (onGet != null) return onGet(path);
          throw const ApiException(ApiFailureKind.notFound, 'no');
        }),
      ),
      authTransportProvider.overrideWithValue(writes),
    ],
  );
  addTearDown(container.dispose);
  return (container, store, prefs);
}

const _uuid = '9b2f6c1e-1a2b-4c3d-8e9f-0a1b2c3d4e5f';

Future<void> _settle(ProviderContainer container) async {
  container.read(sessionProvider);
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// Answers every Dio request with [status] (and records the options).
class _Adapter implements HttpClientAdapter {
  _Adapter(
    this.status, {
    this.headers = const {},
    this.body = const {},
    this.beforeRespond,
  });

  final int status;
  final Map<String, List<String>> headers;
  final Map<String, dynamic> body;
  final Future<void> Function()? beforeRespond;
  final List<RequestOptions> seen = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    seen.add(options);
    await beforeRespond?.call();
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
        ...headers,
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('auth controller', () {
    test('OTP request then verify stores the token and signs in', () async {
      final writes = happyAuth();
      final (container, store, prefs) = await _container(writes: writes);
      await _settle(container);
      expect(container.read(sessionProvider).status, AuthStatus.guest);

      final session = container.read(sessionProvider.notifier);
      final challenge = await session.requestOtp(testPhone);
      expect(challenge.expiresIn, 300);
      expect(writes.calls.single.path, '/auth/otp');
      expect(writes.calls.single.data, {
        'phone': testPhone,
        'purpose': 'login',
      });

      final user = await session.verifyOtp(testPhone, '383514');
      expect(user.name, 'أحمد');
      expect(writes.calls.last.path, '/auth/otp/verify');
      expect(writes.calls.last.data, {
        'phone': testPhone,
        'code': '383514',
        'purpose': 'login',
      });
      expect(store.value, 'tok-1');
      final state = container.read(sessionProvider);
      expect(state.signedIn, isTrue);
      expect(state.user?.phone, testPhone);
      // Nothing about the session goes to SharedPreferences.
      for (final key in prefs.getKeys()) {
        expect('${prefs.get(key)}', isNot(contains('tok-1')));
      }
    });

    test('verify sends the referral code only when given', () async {
      final writes = happyAuth();
      final (container, _, _) = await _container(writes: writes);
      await container
          .read(sessionProvider.notifier)
          .verifyOtp(testPhone, '383514', referralCode: ' FRIEND1 ');
      expect((writes.calls.single.data as Map)['referral_code'], 'FRIEND1');
    });

    test('password login signs in; wrong credentials stay a guest', () async {
      var wrong = true;
      final writes = FakeAuthWrites((method, path, data) async {
        if (wrong) {
          throw const ApiException(
            ApiFailureKind.validation,
            'invalid',
            statusCode: 422,
            fieldErrors: {'credentials': 'invalid'},
          );
        }
        return tokenResponse(token: 'tok-pw');
      });
      final (container, store, _) = await _container(writes: writes);
      await _settle(container);
      final session = container.read(sessionProvider.notifier);
      await expectLater(
        session.loginWithPassword(testPhone, 'secret123'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.fieldErrors['credentials'],
            'credentials',
            'invalid',
          ),
        ),
      );
      expect(container.read(sessionProvider).signedIn, isFalse);
      expect(store.value, isNull);

      wrong = false;
      await session.loginWithPassword(testPhone, 'secret123');
      expect(writes.calls.last.path, '/auth/login');
      expect(writes.calls.last.data, {
        'phone': testPhone,
        'password': 'secret123',
      });
      expect(store.value, 'tok-pw');
      expect(container.read(sessionProvider).signedIn, isTrue);
    });

    test('restore: a stored token loads the user from GET /me', () async {
      final gets = <String>[];
      final (container, _, _) = await _container(
        writes: happyAuth(),
        storedToken: 'tok-old',
        onGet: (path) async {
          gets.add(path);
          return {'id': 35, 'phone': testPhone, 'name': 'أحمد'};
        },
      );
      expect(container.read(sessionProvider).restoring, isTrue);
      await _settle(container);
      expect(gets, ['/me']);
      final state = container.read(sessionProvider);
      expect(state.signedIn, isTrue);
      expect(state.user?.name, 'أحمد');
    });

    test('restore: a 401 clears the token and leaves a guest', () async {
      final (container, store, _) = await _container(
        writes: happyAuth(),
        storedToken: 'tok-revoked',
        onGet: (path) async => throw const ApiException(
          ApiFailureKind.unauthorized,
          'Unauthenticated.',
          statusCode: 401,
        ),
      );
      await _settle(container);
      expect(store.value, isNull);
      expect(container.read(sessionProvider).status, AuthStatus.guest);
    });

    test('restore: no token means no GET /me', () async {
      final gets = <String>[];
      final (container, _, _) = await _container(
        writes: happyAuth(),
        onGet: (path) async {
          gets.add(path);
          return const {};
        },
      );
      await _settle(container);
      expect(gets, isEmpty);
      expect(container.read(sessionProvider).status, AuthStatus.guest);
    });

    test('logout calls /auth/logout and always clears the token', () async {
      var fail = false;
      final writes = FakeAuthWrites((method, path, data) async {
        if (path == '/auth/logout') {
          if (fail) {
            throw const ApiException(ApiFailureKind.network, 'offline');
          }
          return null;
        }
        return tokenResponse();
      });
      final (container, store, _) = await _container(writes: writes);
      final session = container.read(sessionProvider.notifier);

      await session.verifyOtp(testPhone, '383514');
      await session.signOut();
      expect(writes.calls.last.path, '/auth/logout');
      expect(store.value, isNull);
      expect(container.read(sessionProvider).signedIn, isFalse);

      fail = true;
      await session.verifyOtp(testPhone, '383514');
      expect(store.value, 'tok-1');
      await session.signOut(); // the call fails; local sign-out still happens
      expect(store.value, isNull);
      expect(container.read(sessionProvider).signedIn, isFalse);
    });

    test('a token cleared by a 401 elsewhere signs the session out', () async {
      final (container, _, _) = await _container(writes: happyAuth());
      await container
          .read(sessionProvider.notifier)
          .verifyOtp(testPhone, '383514');
      expect(container.read(sessionProvider).signedIn, isTrue);
      await container.read(authTokenHolderProvider).clear();
      expect(container.read(sessionProvider).status, AuthStatus.guest);
    });
  });

  group('auth interceptor', () {
    Dio dio(AuthTokenHolder tokens, _Adapter adapter) =>
        buildDio(_config, tokens: tokens)..httpClientAdapter = adapter;

    test('adds Bearer and Accept-Language; a 401 clears the token', () async {
      final store = MemoryTokenStore('tok-1');
      final tokens = AuthTokenHolder(store);
      await tokens.load();
      var notified = 0;
      tokens.addListener(() => notified++);
      final adapter = _Adapter(401, body: {'message': 'Unauthenticated.'});
      final transport = DioApiTransport(_config, dio: dio(tokens, adapter));

      await expectLater(
        transport.get('/me'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.kind,
            'kind',
            ApiFailureKind.unauthorized,
          ),
        ),
      );
      final sent = adapter.seen.single;
      expect(sent.headers['Authorization'], 'Bearer tok-1');
      expect(sent.headers['Accept-Language'], 'ar');
      expect(tokens.token, isNull);
      expect(store.value, isNull);
      expect(notified, 1);
    });

    test('no token: no Authorization header, a 401 changes nothing', () async {
      final tokens = AuthTokenHolder(MemoryTokenStore());
      await tokens.load();
      final adapter = _Adapter(401);
      final transport = DioApiTransport(_config, dio: dio(tokens, adapter));
      await expectLater(transport.get('/me'), throwsA(isA<ApiException>()));
      expect(adapter.seen.single.headers.containsKey('Authorization'), isFalse);
    });

    test('a late 401 for an old token keeps a newer login', () async {
      final tokens = AuthTokenHolder(MemoryTokenStore('old'));
      await tokens.load();
      // A new login lands while the old-token request is in flight.
      final adapter = _Adapter(401, beforeRespond: () => tokens.save('new'));
      final transport = DioApiTransport(_config, dio: dio(tokens, adapter));
      await expectLater(transport.get('/me'), throwsA(isA<ApiException>()));
      expect(adapter.seen.single.headers['Authorization'], 'Bearer old');
      expect(tokens.token, 'new');
    });

    test('there is no LogInterceptor (no headers or bodies logged)', () {
      final built = buildDio(
        _config,
        tokens: AuthTokenHolder(MemoryTokenStore()),
      );
      expect(built.interceptors.whereType<LogInterceptor>(), isEmpty);
      expect(built.interceptors.whereType<AuthInterceptor>(), hasLength(1));
    });

    test(
      'writes are allowed only for the exact auth / me / account calls',
      () async {
        for (final (method, path) in [
          ('POST', '/auth/otp'),
          ('POST', '/auth/otp/verify'),
          ('POST', '/auth/login'),
          ('POST', '/auth/social/google'),
          ('POST', '/auth/logout'),
          ('PATCH', '/me'),
          ('PATCH', '/me/credentials'),
          ('DELETE', '/me/sessions/5'),
          ('POST', '/me/phone-change/request-old'),
          ('POST', '/me/phone-change/request-new'),
          ('POST', '/me/phone-change/complete'),
          ('POST', '/me/data-requests'),
          // MD-13 account data.
          ('POST', '/favorites'),
          ('DELETE', '/favorites/12'),
          ('POST', '/product-watches'),
          ('DELETE', '/product-watches/12'),
          ('POST', '/stores/fresh-market/follow'),
          ('DELETE', '/stores/fresh-market/follow'),
          ('POST', '/notifications/7/read'),
          ('POST', '/carts'),
          ('POST', '/carts/$_uuid/lines'),
          ('PATCH', '/carts/$_uuid/lines/3'),
          ('DELETE', '/carts/$_uuid/lines/3'),
          ('POST', '/carts/$_uuid/attach'),
          ('POST', '/carts/$_uuid/coupons'),
          ('DELETE', '/carts/$_uuid/coupons/SAVE10'),
          // MD-22 checkout.
          ('POST', '/addresses'),
          ('PATCH', '/addresses/4'),
          ('DELETE', '/addresses/4'),
          ('POST', '/checkouts'),
          ('POST', '/checkouts/$_uuid/payment'),
        ]) {
          expect(
            isAuthWritePath(method, path),
            isTrue,
            reason: '$method $path',
          );
        }
        for (final (method, path) in [
          ('POST', '/media'),
          ('DELETE', '/favorites'),
          ('DELETE', '/favorites/abc'),
          ('PATCH', '/favorites/12'),
          ('POST', '/favorites/12'),
          ('POST', '/favorites/sync'),
          ('PATCH', '/product-watches/12'),
          ('POST', '/stores/a/b/follow'),
          ('PATCH', '/stores/fresh-market/follow'),
          ('POST', '/notifications/read-all'),
          ('POST', '/notifications/x/read'),
          ('DELETE', '/notifications/7'),
          ('POST', '/carts/not-a-uuid/lines'),
          ('PATCH', '/carts/$_uuid/lines'),
          ('POST', '/carts/$_uuid/checkout'),
          ('DELETE', '/carts/$_uuid'),
          ('POST', '/checkouts/not-a-uuid/payment'),
          ('POST', '/checkouts/$_uuid/cancel'),
          ('PATCH', '/checkouts'),
          ('PATCH', '/addresses/x'),
          ('POST', '/addresses/check-pin'),
          ('POST', '/orders'),
          ('POST', '/carts/$_uuid/lines?x=1'),
          ('POST', '/auth/social/apple'),
          ('POST', '/auth/../favorites'),
          ('POST', '/auth/otp?x=1'),
          ('DELETE', '/me'),
          ('DELETE', '/me/sessions/abc'),
          ('DELETE', '/me/sessions/5/x'),
          ('PATCH', '/me/notification-preferences'),
          ('POST', '/me'),
          ('GET', '/auth/otp'),
          ('PATCH', '/auth/login'),
          ('POST', '/referrals/apply'),
        ]) {
          expect(
            isAuthWritePath(method, path),
            isFalse,
            reason: '$method $path',
          );
        }

        final adapter = _Adapter(200);
        final transport = DioApiTransport(
          _config,
          dio: dio(AuthTokenHolder(MemoryTokenStore()), adapter),
        );
        await expectLater(transport.post('/media'), throwsArgumentError);
        await expectLater(
          transport.post('/favorites/sync'),
          throwsArgumentError,
        );
        await expectLater(transport.delete('/cart'), throwsArgumentError);
        expect(adapter.seen, isEmpty);
        await transport.post('/auth/otp', data: {'phone': testPhone});
        expect(adapter.seen.single.method, 'POST');
      },
    );
  });

  group('error mapping', () {
    test('422 keeps the errors map; 429 keeps Retry-After', () async {
      final tokens = AuthTokenHolder(MemoryTokenStore());
      final invalid = DioApiTransport(
        _config,
        dio: buildDio(_config, tokens: tokens)
          ..httpClientAdapter = _Adapter(
            422,
            body: {
              'message': 'The given data was invalid.',
              'errors': {
                'code': ['الرمز غير صحيح.'],
                'phone': ['الرقم غير صالح.', 'second'],
              },
            },
          ),
      );
      await expectLater(
        invalid.post('/auth/otp/verify'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.kind, 'kind', ApiFailureKind.validation)
              .having((e) => e.fieldErrors, 'fields', {
                'code': 'الرمز غير صحيح.',
                'phone': 'الرقم غير صالح.',
              }),
        ),
      );

      final limited = DioApiTransport(
        _config,
        dio: buildDio(_config, tokens: tokens)
          ..httpClientAdapter = _Adapter(
            429,
            headers: {
              'retry-after': ['42'],
            },
          ),
      );
      await expectLater(
        limited.post('/auth/otp'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.kind, 'kind', ApiFailureKind.rateLimited)
              .having(
                (e) => e.retryAfter,
                'retryAfter',
                const Duration(seconds: 42),
              ),
        ),
      );
    });
  });

  group('guest gating rules', () {
    test('account-only pages; buying stays open', () {
      for (final path in ['/orders', '/orders/abc', '/profile', '/addresses']) {
        expect(requiresAccount(path), isTrue, reason: path);
      }
      for (final path in [
        '/',
        '/cart',
        '/checkout',
        '/addresses/new',
        '/favorites',
        '/p/7-zayt',
        '/login',
      ]) {
        expect(requiresAccount(path), isFalse, reason: path);
      }
    });

    test('return paths stay inside the app', () {
      expect(safeNext('/orders'), '/orders');
      expect(safeNext('/orders?tab=1'), '/orders?tab=1');
      expect(safeNext('https://evil.test'), isNull);
      expect(safeNext('//evil.test'), isNull);
      expect(safeNext('/login?next=/x'), isNull);
      expect(safeNext(null), isNull);
      expect(loginLocation('/orders'), '/login?next=%2Forders');
    });
  });

  group('account endpoints', () {
    test('Google: POST /auth/social/google {id_token} signs in', () async {
      final writes = happyAuth(token: '12|secret');
      final (container, store, _) = await _container(writes: writes);
      await _settle(container);
      final user = await container
          .read(sessionProvider.notifier)
          .loginWithGoogle('google-id-token');
      expect(user.id, 35);
      expect(writes.calls.single.path, '/auth/social/google');
      expect(writes.calls.single.data, {'id_token': 'google-id-token'});
      expect(store.value, '12|secret');
      expect(container.read(sessionProvider).signedIn, isTrue);
      expect(container.read(sessionProvider.notifier).currentTokenId, 12);
    });

    test('revoking this device\'s session signs out without /logout', () async {
      final writes = happyAuth(token: '7|abc');
      final (container, store, _) = await _container(
        writes: writes,
        storedToken: '7|abc',
        onGet: (path) async => {'id': 35, 'phone': testPhone, 'name': 'أحمد'},
      );
      await _settle(container);
      final session = container.read(sessionProvider.notifier);
      expect(container.read(sessionProvider).signedIn, isTrue);

      await session.revokeSession(9);
      expect(writes.calls.last.method, 'DELETE');
      expect(writes.calls.last.path, '/me/sessions/9');
      expect(container.read(sessionProvider).signedIn, isTrue);

      await session.revokeSession(7);
      expect(writes.calls.last.path, '/me/sessions/7');
      expect(writes.calls.where((c) => c.path == '/auth/logout'), isEmpty);
      expect(store.value, isNull);
      expect(container.read(sessionProvider).status, AuthStatus.guest);
    });

    test('credentials and phone change update the user', () async {
      final writes = happyAuth();
      final (container, _, _) = await _container(
        writes: writes,
        storedToken: 'tok-1',
        onGet: (path) async => {'id': 35, 'phone': testPhone, 'name': 'أحمد'},
      );
      await _settle(container);
      final session = container.read(sessionProvider.notifier);
      await session.updateCredentials(email: 'a@b.com');
      expect(writes.calls.last.method, 'PATCH');
      expect(writes.calls.last.path, '/me/credentials');
      expect(writes.calls.last.data, {'email': 'a@b.com'});
      expect(container.read(sessionProvider).user?.email, 'a@b.com');

      await session.requestPhoneChangeOld();
      expect(writes.calls.last.path, '/me/phone-change/request-old');
      await session.requestPhoneChangeNew('+963955000111');
      expect(writes.calls.last.data, {'phone': '+963955000111'});
      await session.completePhoneChange('+963955000111', '111111', '222222');
      expect(writes.calls.last.data, {
        'new_phone': '+963955000111',
        'old_code': '111111',
        'new_code': '222222',
      });
      expect(container.read(sessionProvider).user?.phone, '+963955000111');
    });

    test('account deletion posts a deletion request then signs out', () async {
      final writes = happyAuth();
      final (container, store, _) = await _container(
        writes: writes,
        storedToken: 'tok-1',
        onGet: (path) async => {'id': 35, 'phone': testPhone, 'name': 'أحمد'},
      );
      await _settle(container);
      await container.read(sessionProvider.notifier).requestAccountDeletion();
      expect(writes.calls.first.path, '/me/data-requests');
      expect(writes.calls.first.data, {'type': 'deletion'});
      expect(writes.calls.last.path, '/auth/logout');
      expect(store.value, isNull);
    });
  });

  group('router after sign-in', () {
    test('only becoming a guest or finishing restore refreshes', () {
      const guest = SessionState();
      const restoring = SessionState(status: AuthStatus.restoring);
      const user = SessionState(
        status: AuthStatus.signedIn,
        user: BuyerUser(id: 1, phone: testPhone, name: 'أ'),
      );
      expect(refreshesRouter(guest, user), isFalse);
      expect(refreshesRouter(user, guest), isTrue);
      expect(refreshesRouter(restoring, user), isTrue);
      expect(refreshesRouter(restoring, guest), isTrue);
      expect(refreshesRouter(user, user), isFalse);
    });
  });
}
