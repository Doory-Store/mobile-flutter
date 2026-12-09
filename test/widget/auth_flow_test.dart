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
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/account/profile_screen.dart';
import 'package:doory_mobile/features/auth/login_screen.dart';
import 'package:doory_mobile/features/auth/session_controller.dart';
import 'package:doory_mobile/features/cart/cart_screen.dart';
import 'package:doory_mobile/features/orders/orders_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_auth.dart';
import '../support/fake_transport.dart';

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

FakeTransport _reads({bool meOk = true}) => FakeTransport((path, query) async {
  if (path == '/home') return {'featured': [], 'latest': []};
  if (path == '/categories') return [];
  if (path == '/meta/status') return {'maintenance_active': false};
  if (path == '/me') {
    if (!meOk) {
      throw const ApiException(
        ApiFailureKind.unauthorized,
        'Unauthenticated.',
        statusCode: 401,
      );
    }
    return {'id': 35, 'phone': testPhone, 'name': 'أحمد'};
  }
  throw const ApiException(ApiFailureKind.notFound, 'no');
});

class _App {
  _App(this.container);

  final ProviderContainer container;

  void go(String location) => container.read(routerProvider).go(location);
}

Future<_App> _pump(
  WidgetTester tester, {
  required FakeAuthWrites writes,
  MemoryTokenStore? store,
  FakeTransport? reads,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appConfigProvider.overrideWithValue(_config),
        tokenStoreProvider.overrideWithValue(store ?? MemoryTokenStore()),
        apiTransportProvider.overrideWith((ref) => reads ?? _reads()),
        authTransportProvider.overrideWithValue(writes),
      ],
      child: const DooryApp(),
    ),
  );
  await tester.pumpAndSettle();
  return _App(ProviderScope.containerOf(tester.element(find.byType(DooryApp))));
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

DooryPrimaryButton _button(WidgetTester tester, String key) =>
    tester.widget<DooryPrimaryButton>(
      find.descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byType(DooryPrimaryButton),
      ),
    );

void main() {
  testWidgets('a guest opening orders signs in by OTP and comes back', (
    tester,
  ) async {
    final writes = happyAuth();
    final app = await _pump(tester, writes: writes);
    app.go('/orders');
    await tester.pumpAndSettle();

    expect(find.byType(OrdersScreen), findsNothing);
    final login = tester.widget<LoginScreen>(find.byType(LoginScreen));
    expect(login.next, '/orders');
    expect(find.byKey(const ValueKey('login-phone-prefix')), findsOneWidget);
    expect(find.text(AuthStrings.phonePrefix), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('login-phone')),
      '944123456',
    );
    await _tap(tester, find.byKey(const ValueKey('login-submit')));
    expect(writes.calls.single.path, '/auth/otp');
    expect(writes.calls.single.data, {'phone': testPhone, 'purpose': 'login'});

    expect(find.byKey(const ValueKey('otp-step')), findsOneWidget);
    expect(find.text(AuthStrings.expiresIn('05:00')), findsOneWidget);
    // Resend waits for the code to expire.
    final resend = tester.widget<TextButton>(
      find.byKey(const ValueKey('otp-resend')),
    );
    expect(resend.onPressed, isNull);
    // simulation_code is auto-filled in debug builds (tests run in debug).
    final code = tester.widget<TextField>(
      find.byKey(const ValueKey('otp-code')),
    );
    expect(code.controller?.text, '383514');
    expect(find.byKey(const ValueKey('otp-debug-code')), findsOneWidget);
    final whatsapp = tester.widget<Text>(
      find.byKey(const ValueKey('otp-whatsapp-missing')),
    );
    expect(whatsapp.style?.color, DooryColors.backendMissing);

    await _tap(tester, find.byKey(const ValueKey('otp-verify')));
    expect(writes.calls.last.path, '/auth/otp/verify');
    expect(find.byType(OrdersScreen), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
    final state = app.container.read(sessionProvider);
    expect(state.signedIn, isTrue);
  });

  testWidgets('cart checkout is open to guests', (tester) async {
    final app = await _pump(tester, writes: happyAuth());
    app.go('/checkout');
    await tester.pumpAndSettle();
    // MD-22: no login screen; an empty selection goes back to the cart.
    expect(find.byType(LoginScreen), findsNothing);
    expect(find.byType(CartScreen), findsOneWidget);
    expect(app.container.read(sessionProvider).signedIn, isFalse);
  });

  testWidgets('422 errors show under the field; 429 waits Retry-After', (
    tester,
  ) async {
    var call = 0;
    final writes = FakeAuthWrites((method, path, data) async {
      call++;
      if (call == 1) {
        throw const ApiException(
          ApiFailureKind.validation,
          'invalid',
          statusCode: 422,
          fieldErrors: {'phone': 'رقم الجوال غير مسجّل لدى المزوّد.'},
        );
      }
      throw const ApiException(
        ApiFailureKind.rateLimited,
        '',
        statusCode: 429,
        retryAfter: Duration(seconds: 3),
      );
    });
    final app = await _pump(tester, writes: writes);
    app.go('/login');
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('login-phone')),
      '944123456',
    );
    await _tap(tester, find.byKey(const ValueKey('login-submit')));
    final phone = tester.widget<TextField>(
      find.byKey(const ValueKey('login-phone')),
    );
    expect(phone.decoration?.errorText, 'رقم الجوال غير مسجّل لدى المزوّد.');

    await _tap(tester, find.byKey(const ValueKey('login-submit')));
    expect(find.byKey(const ValueKey('login-retry-after')), findsOneWidget);
    expect(_button(tester, 'login-submit').onPressed, isNull);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('login-retry-after')), findsNothing);
    expect(_button(tester, 'login-submit').onPressed, isNotNull);
    expect(call, 2);
  });

  testWidgets('password login: wrong credentials show under the password', (
    tester,
  ) async {
    final writes = FakeAuthWrites((method, path, data) async {
      throw const ApiException(
        ApiFailureKind.validation,
        'invalid',
        statusCode: 422,
        fieldErrors: {'credentials': 'invalid'},
      );
    });
    final app = await _pump(tester, writes: writes);
    app.go('/login');
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(const ValueKey('login-mode-password')));
    await tester.enterText(
      find.byKey(const ValueKey('login-phone')),
      '0944123456',
    );
    await tester.enterText(
      find.byKey(const ValueKey('login-password')),
      'secret123',
    );
    await _tap(tester, find.byKey(const ValueKey('login-submit')));
    expect(writes.calls.single.path, '/auth/login');
    final password = tester.widget<TextField>(
      find.byKey(const ValueKey('login-password')),
    );
    expect(password.decoration?.errorText, AuthStrings.invalidCredentials);
    expect(password.obscureText, isTrue);
  });

  testWidgets('Google without a client ID is «غير مفعّل»; Apple «غير مدعوم»', (
    tester,
  ) async {
    final app = await _pump(tester, writes: happyAuth());
    app.go('/login');
    await tester.pumpAndSettle();
    final cases = {
      'login-social-google': AuthStrings.notEnabled,
      'login-social-apple': AuthStrings.unsupported,
    };
    for (final MapEntry(:key, :value) in cases.entries) {
      final tag = tester.widget<Text>(
        find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.text(value),
        ),
      );
      expect(tag.style?.color, DooryColors.backendMissing);
      final button = tester.widget<OutlinedButton>(
        find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.byType(OutlinedButton),
        ),
      );
      expect(button.onPressed, isNull);
    }
  });

  testWidgets('account: restored user, logout always clears the token', (
    tester,
  ) async {
    final store = MemoryTokenStore('tok-1');
    final writes = FakeAuthWrites((method, path, data) async {
      throw const ApiException(ApiFailureKind.network, 'offline');
    });
    final app = await _pump(tester, writes: writes, store: store);
    app.go('/account');
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('account-user-card')), findsOneWidget);
    expect(find.text(ShopStrings.welcomeUser('أحمد')), findsOneWidget);
    expect(find.text(formatPhone(testPhone)), findsOneWidget);

    await _tap(tester, find.byKey(const ValueKey('account-logout')));
    await _tap(
      tester,
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(ShopStrings.logout),
      ),
    );
    expect(writes.calls.single.path, '/auth/logout');
    expect(store.value, isNull);
    expect(find.byKey(const ValueKey('account-guest-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('account-logout')), findsNothing);
  });

  testWidgets('a 401 on an account page sends the buyer to login', (
    tester,
  ) async {
    final store = MemoryTokenStore('tok-1');
    final app = await _pump(tester, writes: happyAuth(), store: store);
    app.go('/profile');
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsOneWidget);

    // What AuthInterceptor does on a 401 for the current token.
    await app.container.read(authTokenHolderProvider).clear();
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsNothing);
    expect(
      tester.widget<LoginScreen>(find.byType(LoginScreen)).next,
      '/profile',
    );
  });

  testWidgets('a revoked stored token restores as a guest', (tester) async {
    final store = MemoryTokenStore('tok-revoked');
    final app = await _pump(
      tester,
      writes: happyAuth(),
      store: store,
      reads: _reads(meOk: false),
    );
    app.go('/account');
    await tester.pumpAndSettle();
    expect(store.value, isNull);
    expect(find.byKey(const ValueKey('account-guest-card')), findsOneWidget);
  });
}
