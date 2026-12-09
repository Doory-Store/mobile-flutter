import 'package:doory_mobile/app/app.dart';
import 'package:doory_mobile/app/router.dart';
import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/l10n/auth_strings.dart';
import 'package:doory_mobile/core/l10n/shop_strings.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/network/auth_token.dart';
import 'package:doory_mobile/core/theme/doory_colors.dart';
import 'package:doory_mobile/core/widgets/ui_kit.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/repositories/commerce/commerce_contracts.dart';
import 'package:doory_mobile/data/repositories/commerce/commerce_providers.dart';
import 'package:doory_mobile/data/repositories/commerce/live_repositories.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/account/account_screen.dart';
import 'package:doory_mobile/features/account/profile_screen.dart';
import 'package:doory_mobile/features/account/sessions_screen.dart';
import 'package:doory_mobile/features/auth/google_sign_in_gateway.dart';
import 'package:doory_mobile/features/auth/login_screen.dart';
import 'package:doory_mobile/features/auth/session_controller.dart';
import 'package:doory_mobile/features/orders/orders_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_auth.dart';
import '../support/fake_transport.dart';

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

const _user = {'id': 35, 'phone': testPhone, 'name': 'أحمد', 'email': null};

FakeTransport _reads({List<Map<String, dynamic>>? sessions}) =>
    FakeTransport((path, query) async {
      switch (path) {
        case '/home':
          return {'featured': [], 'latest': []};
        case '/categories':
          return [];
        case '/meta/status':
          return {'maintenance_active': false};
        case '/me':
          return _user;
        case '/me/sessions':
          return {'sessions': sessions ?? const []};
        case '/referrals/me':
          return {'code': 'AHMAD7', 'redeemed_count': 1, 'max_redemptions': 5};
      }
      throw const ApiException(ApiFailureKind.notFound, 'no');
    });

/// The live repository with no deletion endpoint (what the app does when the
/// server has none).
class _NoDeleteRepository extends LiveAuthRepository {
  _NoDeleteRepository(super.writes, super.reads);

  @override
  bool get supportsAccountDeletion => false;
}

class _App {
  _App(this.container);

  final ProviderContainer container;

  GoRouter get router => container.read(routerProvider);
  void go(String location) => router.go(location);
  String get location =>
      router.routerDelegate.currentConfiguration.uri.toString();
}

Future<_App> _pump(
  WidgetTester tester, {
  required FakeAuthWrites writes,
  MemoryTokenStore? store,
  FakeTransport? reads,
  GoogleIdTokenSource? google,
  bool noDelete = false,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final transport = reads ?? _reads();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appConfigProvider.overrideWithValue(_config),
        tokenStoreProvider.overrideWithValue(store ?? MemoryTokenStore()),
        apiTransportProvider.overrideWith((ref) => transport),
        authTransportProvider.overrideWithValue(writes),
        if (google != null)
          googleIdTokenSourceProvider.overrideWithValue(google),
        if (noDelete)
          authRepositoryProvider.overrideWith(
            (ref) => _NoDeleteRepository(writes, transport) as AuthRepository,
          ),
      ],
      child: const DooryApp(),
    ),
  );
  await tester.pumpAndSettle();
  return _App(ProviderScope.containerOf(tester.element(find.byType(DooryApp))));
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    // Lazily built list rows further down the page.
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _confirm(WidgetTester tester, String label) => _tap(
  tester,
  find.descendant(of: find.byType(AlertDialog), matching: find.text(label)),
);

Future<void> _passwordLogin(WidgetTester tester) async {
  await _tap(tester, find.byKey(const ValueKey('login-mode-password')));
  await tester.enterText(
    find.byKey(const ValueKey('login-phone')),
    '944123456',
  );
  await tester.enterText(
    find.byKey(const ValueKey('login-password')),
    'secret123',
  );
  await _tap(tester, find.byKey(const ValueKey('login-submit')));
}

String? _errorText(WidgetTester tester, String key) => tester
    .widget<TextField>(
      find.descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byType(TextField),
      ),
    )
    .decoration
    ?.errorText;

void main() {
  group('leaving the login screen after sign-in', () {
    testWidgets('login opened from Account pops back to Account', (
      tester,
    ) async {
      final writes = happyAuth();
      final app = await _pump(tester, writes: writes);
      app.go('/account');
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(const ValueKey('account-login')));
      expect(find.byType(LoginScreen), findsOneWidget);

      await _passwordLogin(tester);
      expect(writes.calls.single.path, '/auth/login');
      expect(find.byType(LoginScreen), findsNothing);
      expect(find.byType(AccountScreen), findsOneWidget);
      expect(find.byKey(const ValueKey('account-user-card')), findsOneWidget);
      expect(app.location, '/account');
      expect(app.router.canPop(), isFalse);
    });

    testWidgets('login for an account page is replaced by that page', (
      tester,
    ) async {
      final app = await _pump(tester, writes: happyAuth());
      app.go('/account');
      await tester.pumpAndSettle();
      // Orders from the Account menu → login?next=/orders.
      await _tap(tester, find.byKey(const ValueKey('account-orders')));
      expect(find.byType(LoginScreen), findsOneWidget);

      await _passwordLogin(tester);
      expect(find.byType(OrdersScreen), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);

      // Back goes to Account, never to the login screen.
      app.router.pop();
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsNothing);
      expect(find.byType(AccountScreen), findsOneWidget);
    });

    testWidgets('a signed-in buyer opening /login is sent on', (tester) async {
      final app = await _pump(
        tester,
        writes: happyAuth(),
        store: MemoryTokenStore('tok-1'),
      );
      app.go('/login');
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsNothing);
      expect(app.location, '/account');

      app.go('/login?next=%2Forders');
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsNothing);
      expect(find.byType(OrdersScreen), findsOneWidget);
    });
  });

  group('Google sign-in', () {
    testWidgets('posts the ID token and leaves the login screen', (
      tester,
    ) async {
      final writes = happyAuth();
      final google = FakeGoogleSignIn();
      final app = await _pump(tester, writes: writes, google: google);
      app.go('/account');
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(const ValueKey('account-login')));
      expect(
        find.byKey(const ValueKey('login-google-not-enabled')),
        findsNothing,
      );

      await _tap(tester, find.byKey(const ValueKey('login-social-google')));
      expect(google.picks, 1);
      expect(writes.calls.single.method, 'POST');
      expect(writes.calls.single.path, '/auth/social/google');
      expect(writes.calls.single.data, {'id_token': 'google-id-token'});
      expect(app.container.read(sessionProvider).signedIn, isTrue);
      expect(find.byType(LoginScreen), findsNothing);
      expect(find.byType(AccountScreen), findsOneWidget);

      // Logout also forgets the Google account.
      await app.container.read(sessionProvider.notifier).signOut();
      await tester.pumpAndSettle();
      expect(google.signOuts, 1);
    });

    testWidgets('cancelling the picker sends nothing', (tester) async {
      final writes = happyAuth();
      final app = await _pump(
        tester,
        writes: writes,
        google: FakeGoogleSignIn(token: null),
      );
      app.go('/login');
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(const ValueKey('login-social-google')));
      expect(writes.calls, isEmpty);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byKey(const ValueKey('login-error')), findsNothing);
    });

    testWidgets('server without Google set up shows a message', (tester) async {
      final writes = FakeAuthWrites((method, path, data) async {
        throw const ApiException(
          ApiFailureKind.validation,
          'invalid',
          statusCode: 422,
          fieldErrors: {'provider': 'social_login_not_configured'},
        );
      });
      final app = await _pump(
        tester,
        writes: writes,
        google: FakeGoogleSignIn(),
      );
      app.go('/login');
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(const ValueKey('login-social-google')));
      expect(find.text(AuthStrings.googleServerOff), findsOneWidget);
      expect(app.container.read(sessionProvider).signedIn, isFalse);
    });

    testWidgets('no client ID: disabled «غير مفعّل», no crash', (tester) async {
      final google = FakeGoogleSignIn(configured: false);
      final app = await _pump(tester, writes: happyAuth(), google: google);
      app.go('/login');
      await tester.pumpAndSettle();
      final tag = tester.widget<Text>(
        find.byKey(const ValueKey('login-google-not-enabled')),
      );
      expect(tag.data, AuthStrings.notEnabled);
      expect(tag.style?.color, DooryColors.backendMissing);
      await _tap(tester, find.byKey(const ValueKey('login-social-google')));
      expect(google.picks, 0);
    });
  });

  group('account settings', () {
    testWidgets('guests are sent to login', (tester) async {
      final app = await _pump(tester, writes: happyAuth());
      app.go('/profile');
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsNothing);
      expect(
        tester.widget<LoginScreen>(find.byType(LoginScreen)).next,
        '/profile',
      );
    });

    testWidgets('name, email and password with inline errors', (tester) async {
      var emailTaken = true;
      final happy = happyAuth();
      final writes = FakeAuthWrites((method, path, data) async {
        if (path == '/me/credentials' &&
            (data as Map).containsKey('email') &&
            emailTaken) {
          emailTaken = false;
          throw const ApiException(
            ApiFailureKind.validation,
            'invalid',
            statusCode: 422,
            fieldErrors: {'email': 'البريد مستخدم.'},
          );
        }
        return happy.onWrite(method, path, data);
      });
      final app = await _pump(
        tester,
        writes: writes,
        store: MemoryTokenStore('tok-1'),
      );
      app.go('/profile');
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(find.text('AHMAD7'), findsOneWidget);

      // Name: PATCH /me.
      await tester.enterText(
        find.byKey(const ValueKey('profile-name')),
        'سامر',
      );
      await _tap(tester, find.byKey(const ValueKey('profile-name-save')));
      expect(writes.calls.last.method, 'PATCH');
      expect(writes.calls.last.path, '/me');
      expect(writes.calls.last.data, {'name': 'سامر'});

      // Email: the server's 422 shows under the field, then it saves.
      await tester.enterText(
        find.byKey(const ValueKey('credentials-email')),
        'a@b.com',
      );
      await _tap(tester, find.byKey(const ValueKey('credentials-email-save')));
      expect(_errorText(tester, 'credentials-email'), 'البريد مستخدم.');
      await _tap(tester, find.byKey(const ValueKey('credentials-email-save')));
      expect(writes.calls.last.data, {'email': 'a@b.com'});
      expect(_errorText(tester, 'credentials-email'), isNull);
      expect(app.container.read(sessionProvider).user?.email, 'a@b.com');

      // Password: length and confirmation are checked before any request.
      final before = writes.calls.length;
      await tester.enterText(
        find.byKey(const ValueKey('credentials-password')),
        'short',
      );
      await _tap(
        tester,
        find.byKey(const ValueKey('credentials-password-save')),
      );
      expect(
        _errorText(tester, 'credentials-password'),
        AuthStrings.passwordLength,
      );
      await tester.enterText(
        find.byKey(const ValueKey('credentials-password')),
        'longenough1',
      );
      await tester.enterText(
        find.byKey(const ValueKey('credentials-confirm')),
        'different1',
      );
      await _tap(
        tester,
        find.byKey(const ValueKey('credentials-password-save')),
      );
      expect(_errorText(tester, 'credentials-confirm'), AuthStrings.mismatch);
      expect(writes.calls.length, before);
      await tester.enterText(
        find.byKey(const ValueKey('credentials-confirm')),
        'longenough1',
      );
      await _tap(
        tester,
        find.byKey(const ValueKey('credentials-password-save')),
      );
      expect(writes.calls.last.path, '/me/credentials');
      expect(writes.calls.last.data, {'password': 'longenough1'});
      expect(_errorText(tester, 'credentials-confirm'), isNull);
    });

    testWidgets('429 disables the save buttons for Retry-After', (
      tester,
    ) async {
      final happy = happyAuth();
      final writes = FakeAuthWrites((method, path, data) async {
        if (path == '/me') {
          throw const ApiException(
            ApiFailureKind.rateLimited,
            '',
            statusCode: 429,
            retryAfter: Duration(seconds: 3),
          );
        }
        return happy.onWrite(method, path, data);
      });
      final app = await _pump(
        tester,
        writes: writes,
        store: MemoryTokenStore('tok-1'),
      );
      app.go('/profile');
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(const ValueKey('profile-name-save')));
      expect(find.byKey(const ValueKey('profile-error-name')), findsOneWidget);
      DooryPrimaryButton button(String key) =>
          tester.widget<DooryPrimaryButton>(find.byKey(ValueKey(key)));
      expect(button('profile-name-save').onPressed, isNull);
      expect(button('credentials-email-save').onPressed, isNull);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(button('profile-name-save').onPressed, isNotNull);
    });

    testWidgets('sessions: this device is marked; revoke others and own', (
      tester,
    ) async {
      final writes = happyAuth(token: '7|abc');
      final store = MemoryTokenStore('7|abc');
      final app = await _pump(
        tester,
        writes: writes,
        store: store,
        reads: _reads(
          sessions: [
            {
              'id': 7,
              'name': 'buyer-api',
              'last_used_at': '2026-11-29T17:00:00+03:00',
            },
            {
              'id': 9,
              'name': 'buyer-api',
              'last_used_at': '2026-11-20T10:00:00+03:00',
            },
          ],
        ),
      );
      app.go('/profile');
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(const ValueKey('profile-sessions')));
      expect(find.byType(SessionsScreen), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('session-7')),
          matching: find.byKey(const ValueKey('session-current')),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('session-9')),
          matching: find.byKey(const ValueKey('session-current')),
        ),
        findsNothing,
      );

      await _tap(tester, find.byKey(const ValueKey('session-revoke-9')));
      await _confirm(tester, AuthStrings.revoke);
      expect(writes.calls.last.method, 'DELETE');
      expect(writes.calls.last.path, '/me/sessions/9');
      expect(find.byKey(const ValueKey('session-9')), findsNothing);
      expect(app.container.read(sessionProvider).signedIn, isTrue);

      await _tap(tester, find.byKey(const ValueKey('session-revoke-7')));
      await _confirm(tester, AuthStrings.revoke);
      expect(writes.calls.last.path, '/me/sessions/7');
      expect(writes.calls.where((c) => c.path == '/auth/logout'), isEmpty);
      expect(store.value, isNull);
      expect(app.container.read(sessionProvider).signedIn, isFalse);
      expect(find.byType(AccountScreen), findsOneWidget);
      expect(find.byKey(const ValueKey('account-guest-card')), findsOneWidget);
    });

    testWidgets('delete account sends a deletion request and signs out', (
      tester,
    ) async {
      final writes = happyAuth();
      final store = MemoryTokenStore('tok-1');
      final app = await _pump(tester, writes: writes, store: store);
      app.go('/profile');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('profile-delete-unsupported')),
        findsNothing,
      );
      await _tap(tester, find.byKey(const ValueKey('profile-delete')));
      await _confirm(tester, AuthStrings.deleteConfirm);
      expect(writes.calls.first.path, '/me/data-requests');
      expect(writes.calls.first.data, {'type': 'deletion'});
      expect(store.value, isNull);
      expect(app.container.read(sessionProvider).signedIn, isFalse);
      expect(find.byType(AccountScreen), findsOneWidget);
    });

    testWidgets('delete shows red «غير مدعوم» when the server has none', (
      tester,
    ) async {
      final writes = happyAuth();
      final app = await _pump(
        tester,
        writes: writes,
        store: MemoryTokenStore('tok-1'),
        noDelete: true,
      );
      app.go('/profile');
      await tester.pumpAndSettle();
      final tag = tester.widget<Text>(
        find.byKey(const ValueKey('profile-delete-unsupported')),
      );
      expect(tag.data, AuthStrings.unsupported);
      expect(tag.style?.color, DooryColors.backendMissing);
      await _tap(tester, find.byKey(const ValueKey('profile-delete')));
      expect(find.byType(AlertDialog), findsNothing);
      expect(writes.calls, isEmpty);
    });

    testWidgets('logout from settings clears the token', (tester) async {
      final writes = happyAuth();
      final store = MemoryTokenStore('tok-1');
      final app = await _pump(tester, writes: writes, store: store);
      app.go('/profile');
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(const ValueKey('profile-logout')));
      await _confirm(tester, ShopStrings.logout);
      expect(writes.calls.single.path, '/auth/logout');
      expect(store.value, isNull);
      expect(find.byType(AccountScreen), findsOneWidget);
    });

    testWidgets('phone change: old code, new code, complete', (tester) async {
      final writes = happyAuth();
      final app = await _pump(
        tester,
        writes: writes,
        store: MemoryTokenStore('tok-1'),
      );
      app.go('/profile');
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(const ValueKey('profile-change-phone')));
      await _tap(
        tester,
        find.byKey(const ValueKey('phone-change-request-old')),
      );
      expect(writes.calls.last.path, '/me/phone-change/request-old');
      await tester.enterText(find.byKey(const ValueKey('old_code')), '111111');
      await tester.enterText(
        find.byKey(const ValueKey('phone-change-new-phone')),
        '0955000111',
      );
      await _tap(
        tester,
        find.byKey(const ValueKey('phone-change-request-new')),
      );
      expect(writes.calls.last.data, {'phone': '+963955000111'});
      await tester.enterText(find.byKey(const ValueKey('new_code')), '222222');
      await _tap(tester, find.byKey(const ValueKey('phone-change-complete')));
      expect(writes.calls.last.path, '/me/phone-change/complete');
      expect(app.container.read(sessionProvider).user?.phone, '+963955000111');
      expect(find.byType(ProfileScreen), findsOneWidget);
    });
  });
}
