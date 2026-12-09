import 'package:doory_mobile/app/router.dart';
import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/l10n/doory_strings.dart';
import 'package:doory_mobile/core/l10n/pdp_strings.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/network/auth_token.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/core/widgets/product_card.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/models/catalog_models.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/account/local_preferences.dart';
import 'package:doory_mobile/features/auth/account_gate.dart';
import 'package:doory_mobile/features/auth/login_screen.dart';
import 'package:doory_mobile/features/auth/session_controller.dart';
import 'package:doory_mobile/features/product/product_screen.dart';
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

Map<String, dynamic> _product() => {
  'id': 7,
  'slug': '7-zayt',
  'name': 'زيت زيتون بلدي',
  'description': 'زيت زيتون معصور على البارد.',
  'store': {'id': 3, 'name': 'بقالية أبو سليم', 'slug': 'abu-saleem'},
  'category': {'id': 12, 'name': 'زيوت وسمون', 'slug': 'grocery-oil'},
  'options': [
    {'id': 1, 'label': '250 مل', 'available': true},
  ],
  'price_syp': 42000,
  'can_purchase': true,
  'available': true,
  'average_rating': 3.9,
  'reviews_count': 10,
  'share': {'url': 'https://example.test/ar/p/7-zayt'},
};

Map<String, dynamic> _page(List<Object> rows) => {
  'data': rows,
  'meta': {'page': 1, 'per_page': 50, 'total': rows.length, 'last_page': 1},
};

FakeTransport _reads() => FakeTransport((path, query) async {
  switch (path) {
    case '/products/7':
      return _product();
    case '/favorites':
    case '/product-watches':
    case '/followed-stores':
    case '/followed-stores/products':
    case '/notifications':
      return _page(const []);
    case '/home':
      return {'featured': [], 'latest': []};
  }
  throw const ApiException(ApiFailureKind.notFound, 'no');
});

/// Auth answers from [happyAuth]; account writes succeed.
FakeAuthWrites _writes() {
  final auth = happyAuth();
  return FakeAuthWrites((method, path, data) async {
    if (path.startsWith('/auth/') || path.startsWith('/me')) {
      return auth.onWrite(method, path, data);
    }
    if (path == '/favorites') {
      return {'id': 7, 'slug': '7-zayt', 'name': 'زيت زيتون بلدي'};
    }
    return null;
  });
}

const _card = ProductCardModel(id: 7, slug: '7-zayt', name: 'زيت زيتون بلدي');

class _Host {
  _Host(this.container, this.router, this.prefs, this.writes);

  final ProviderContainer container;
  final GoRouter router;
  final SharedPreferences prefs;
  final FakeAuthWrites writes;

  List<String> get accountWrites => [
    for (final call in writes.accountCalls) '${call.method} ${call.path}',
  ];
}

Future<_Host> _pump(WidgetTester tester, {required Widget page}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final writes = _writes();
  final router = GoRouter(
    initialLocation: '/page',
    routes: [
      GoRoute(path: '/page', builder: (context, state) => page),
      ...flowRoutes(),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appConfigProvider.overrideWithValue(_config),
        tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
        apiTransportProvider.overrideWith((ref) => _reads()),
        authTransportProvider.overrideWithValue(writes),
      ],
      child: MaterialApp.router(
        theme: dooryTheme(),
        locale: const Locale('ar'),
        routerConfig: router,
        builder: (context, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
    ),
  );
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(
    tester.element(find.byType(MaterialApp)),
  );
  expect(container.read(sessionProvider).signedIn, isFalse);
  return _Host(container, router, prefs, writes);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  final scroll = find
      .descendant(
        of: find.byType(ProductScreen),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection != AxisDirection.left &&
              widget.axisDirection != AxisDirection.right,
        ),
      )
      .first;
  await tester.scrollUntilVisible(finder, 200, scrollable: scroll);
  await tester.pumpAndSettle();
}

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
  await tester.pumpAndSettle();
}

void _expectNoGuestWrites(_Host host) {
  expect(host.prefs.getString(FavoriteEntriesController.storageKey), isNull);
  expect(
    host.prefs.getStringList(LocalIdSet.storageKeyFor(followedStoresKey)),
    isNull,
  );
  expect(host.accountWrites, isEmpty);
}

void main() {
  testWidgets('guest heart on the product page: login, back, then saved', (
    tester,
  ) async {
    final host = await _pump(tester, page: const ProductScreen(ref: '7-zayt'));
    await _tap(tester, find.byTooltip(DooryStrings.addFavorite).first);

    final login = tester.widget<LoginScreen>(find.byType(LoginScreen));
    expect(login.fromGate, isTrue);
    expect(login.next, '/page');
    expect(host.container.read(favoritesProvider), isEmpty);
    expect(
      host.container.read(pendingAccountActionProvider),
      isA<PendingFavorite>(),
    );
    _expectNoGuestWrites(host);

    await _passwordLogin(tester);
    expect(find.byType(LoginScreen), findsNothing);
    expect(find.byType(ProductScreen), findsOneWidget);
    expect(host.router.routerDelegate.currentConfiguration.uri.path, '/page');
    expect(host.accountWrites, contains('POST /favorites'));
    expect(
      host.writes.accountCalls.firstWhere((c) => c.path == '/favorites').data,
      {'product_id': 7},
    );
    expect(
      [for (final card in host.container.read(favoritesProvider)) card.id],
      [7],
    );
    expect(host.container.read(pendingAccountActionProvider), isNull);
    // Nothing went to the guest store.
    expect(host.prefs.getString(FavoriteEntriesController.storageKey), isNull);
  });

  testWidgets('guest follow on the product page: login, back, then followed', (
    tester,
  ) async {
    final host = await _pump(tester, page: const ProductScreen(ref: '7-zayt'));
    final follow = find.widgetWithText(OutlinedButton, PdpStrings.follow);
    await _scrollTo(tester, follow);
    await _tap(tester, follow);

    expect(
      tester.widget<LoginScreen>(find.byType(LoginScreen)).fromGate,
      isTrue,
    );
    expect(host.container.read(localIdSetProvider(followedStoresKey)), isEmpty);
    _expectNoGuestWrites(host);

    await _passwordLogin(tester);
    expect(find.byType(ProductScreen), findsOneWidget);
    expect(host.accountWrites, contains('POST /stores/abu-saleem/follow'));
    expect(host.container.read(localIdSetProvider(followedStoresKey)), {
      'abu-saleem',
    });
    // The page reloads for the account; the button now reads «متابَع».
    final following = find.widgetWithText(OutlinedButton, PdpStrings.following);
    await _scrollTo(tester, following);
    expect(following, findsOneWidget);
  });

  testWidgets('guest heart on a product card opens login, writes nothing', (
    tester,
  ) async {
    final host = await _pump(
      tester,
      page: const Scaffold(
        body: Center(child: ProductCard(product: _card, width: 180)),
      ),
    );
    await _tap(tester, find.byTooltip(DooryStrings.addFavorite));
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(tester.widget<LoginScreen>(find.byType(LoginScreen)).next, '/page');
    _expectNoGuestWrites(host);
  });

  testWidgets('leaving the gated login keeps nothing; a later login does not '
      'run the old action', (tester) async {
    final host = await _pump(
      tester,
      page: const Scaffold(
        body: Center(child: ProductCard(product: _card, width: 180)),
      ),
    );
    await _tap(tester, find.byTooltip(DooryStrings.addFavorite));
    host.router.pop();
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsNothing);
    _expectNoGuestWrites(host);

    // A normal login (not opened by the heart) drops the held action.
    host.router.push('/login');
    await tester.pumpAndSettle();
    expect(host.container.read(pendingAccountActionProvider), isNull);
    await _passwordLogin(tester);
    expect(host.container.read(sessionProvider).signedIn, isTrue);
    expect(host.accountWrites, isNot(contains('POST /favorites')));
    expect(host.container.read(favoritesProvider), isEmpty);
  });
}
