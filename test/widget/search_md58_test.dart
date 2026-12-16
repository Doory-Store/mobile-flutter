import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/routing/nav.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/core/widgets/chrome.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/categories/categories_screen.dart';
import 'package:doory_mobile/features/listing/listing_screen.dart';
import 'package:doory_mobile/features/search/search_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_transport.dart';

// MD-58: tapping the (read-only) search pill inside a category opens search
// with the category's name already in the field, not searched yet. An
// existing query is kept as it is.

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

const _categories = [
  {'id': 5, 'name': 'خضار وفواكه', 'slug': 'veg', 'parent_id': null},
  {'id': 23, 'name': 'خضار', 'slug': 'vegetables', 'parent_id': 5},
  {'id': 36, 'name': 'خيار', 'slug': 'cucumber', 'parent_id': 23},
  {'id': 2, 'name': 'مخبوزات', 'slug': 'bakery', 'parent_id': null},
];

late List<Map<String, dynamic>> _searches;

FakeTransport _transport() => FakeTransport((path, query) async {
  if (path == '/categories') return _categories;
  if (path == '/products' || path == '/search') {
    if (path == '/search') _searches.add({...?query});
    return {
      'data': [
        {
          'id': 1,
          'slug': '1-item',
          'name': 'منتج',
          'price_syp': 15000,
          'available': true,
          'can_purchase': true,
          'store_name': 'متجر',
        },
      ],
      'meta': {'page': 1, 'per_page': 24, 'total': 1, 'last_page': 1},
    };
  }
  throw const ApiException(ApiFailureKind.notFound, 'no');
});

late GoRouter _router;

Future<void> _pump(WidgetTester tester, String initial) async {
  _searches = [];
  tester.view.physicalSize = const Size(390, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  _router = GoRouter(
    initialLocation: initial,
    routes: [
      GoRoute(
        path: '/c/:slug',
        builder: (context, state) => ListingScreen(
          slug: state.pathParameters['slug']!,
          categoriesFilterGroup: true,
        ),
      ),
      GoRoute(
        path: '/browse',
        builder: (context, state) =>
            CategoriesScreen(initialSlug: state.uri.queryParameters['root']),
      ),
      GoRoute(
        path: '/search',
        builder: (context, state) => SearchScreen(
          initialQuery: state.uri.queryParameters['q'] ?? '',
          initialText: state.uri.queryParameters['text'] ?? '',
        ),
      ),
      GoRoute(
        path: '/open',
        builder: (context, state) => Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => pushSearch(context, 'زيت', 'خيار'),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiTransportProvider.overrideWith((ref) => _transport()),
        appConfigProvider.overrideWithValue(_config),
      ],
      child: MaterialApp.router(
        theme: dooryTheme(),
        locale: const Locale('ar'),
        routerConfig: _router,
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String _fieldText(WidgetTester tester) => tester
    .widget<TextField>(
      find.descendant(
        of: find.byType(SearchScreen),
        matching: find.byType(TextField),
      ),
    )
    .controller!
    .text;

void main() {
  testWidgets('inside «خيار» the pill stays read-only and search opens with '
      '«خيار» in the field, not searched yet', (tester) async {
    await _pump(tester, '/c/cucumber');
    final pill = tester.widget<DoorySearchField>(find.byType(DoorySearchField));
    expect(pill.readOnly, isTrue);
    await tester.tap(find.byType(DoorySearchField));
    await tester.pumpAndSettle();
    expect(find.byType(SearchScreen), findsOneWidget);
    expect(_fieldText(tester), 'خيار');
    final uri = GoRouterState.of(tester.element(find.byType(SearchScreen))).uri;
    expect(uri.path, '/search');
    expect(uri.queryParameters['text'], 'خيار');
    expect(uri.queryParameters.containsKey('q'), isFalse);
    // Prefilled, not committed: no results request.
    expect(_searches, isEmpty);
    // Submitting searches for it.
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(_searches.last['q'], 'خيار');
  });

  testWidgets('the rail page prefills the selected root', (tester) async {
    await _pump(tester, '/browse?root=veg');
    final pill = tester.widget<DoorySearchField>(find.byType(DoorySearchField));
    expect(pill.readOnly, isTrue);
    await tester.tap(find.byType(DoorySearchField));
    await tester.pumpAndSettle();
    expect(_fieldText(tester), 'خضار وفواكه');
    expect(_searches, isEmpty);
  });

  testWidgets('an existing query is kept as it is', (tester) async {
    await _pump(tester, '/open');
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(_fieldText(tester), 'زيت');
    expect(_searches.last['q'], 'زيت');
  });
}
