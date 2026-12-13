import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/l10n/catalog_strings.dart';
import 'package:doory_mobile/core/l10n/doory_strings.dart';
import 'package:doory_mobile/core/l10n/search_strings.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/routing/home_collection.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/core/widgets/chrome.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/models/product_query.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/categories/categories_landing_screen.dart';
import 'package:doory_mobile/features/categories/categories_screen.dart';
import 'package:doory_mobile/features/search/search_screen.dart';
import 'package:doory_mobile/features/listing/listing_filter_screen.dart';
import 'package:doory_mobile/features/listing/listing_screen.dart';
import 'package:doory_mobile/features/listing/listing_state.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_transport.dart';

// MD-54: (1) the categories filter screen has a live «الفئات» group (GET
// /categories → the `category` param of GET /products), opt-in so brand and
// «عرض الكل» listings keep their groups; (2) the categories pages' search bar
// lists stores whose name matches (GET /search/suggest → stores[]) and a tap
// opens the store page.

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

const _longName = 'مستلزمات المطبخ والأدوات المنزلية المتنوعة للعائلة الكبيرة';

const _categories = [
  {'id': 3, 'name': 'بقالة', 'slug': 'grocery', 'parent_id': null},
  {'id': 11, 'name': 'حبوب', 'slug': 'grocery-grains', 'parent_id': 3},
  {'id': 12, 'name': 'زيوت', 'slug': 'grocery-oil', 'parent_id': 3},
  {'id': 20, 'name': 'ألبان', 'slug': 'dairy', 'parent_id': null},
  {'id': 21, 'name': 'أجبان', 'slug': 'cheese', 'parent_id': 20},
  {'id': 30, 'name': _longName, 'slug': 'kitchen', 'parent_id': null},
];

Future<void> _cairo() async {
  final loader = FontLoader('Cairo');
  for (final a in ['Regular', 'SemiBold', 'Bold']) {
    loader.addFont(rootBundle.load('assets/fonts/Cairo-$a.ttf'));
  }
  await loader.load();
}

class _Rig {
  _Rig({this.stores = const [], this.suggestFails = false});

  final products = <Map<String, dynamic>>[];
  final suggestQueries = <String>[];
  final List<Map<String, dynamic>> stores;
  final bool suggestFails;

  FakeTransport transport() => FakeTransport((path, query) async {
    if (path == '/categories') return _categories;
    if (path == '/search/suggest') {
      suggestQueries.add('${query?['q']}');
      if (suggestFails) {
        throw const ApiException(ApiFailureKind.server, 'down');
      }
      return {'products': [], 'categories': [], 'stores': stores, 'recent': []};
    }
    if (path == '/products') {
      products.add(Map<String, dynamic>.from(query ?? const {}));
      return {
        'data': [
          {
            'id': 1,
            'slug': '1',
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

  Map<String, dynamic> get last => products.last;
}

void _view(WidgetTester tester, double width, double scale) {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<List<Override>> _overrides(_Rig rig) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return [
    sharedPreferencesProvider.overrideWithValue(prefs),
    apiTransportProvider.overrideWith((ref) => rig.transport()),
    appConfigProvider.overrideWithValue(_config),
  ];
}

Future<void> _pumpListing(
  WidgetTester tester,
  _Rig rig, {
  String slug = 'grocery',
  bool categoriesGroup = true,
  double width = 390,
  double scale = 1,
}) async {
  _view(tester, width, scale);
  await tester.pumpWidget(
    ProviderScope(
      overrides: await _overrides(rig),
      child: MaterialApp(
        theme: dooryTheme(),
        locale: const Locale('ar'),
        // RTL above the navigator, so the pushed filter screen is RTL too.
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: ListingScreen(slug: slug, categoriesFilterGroup: categoriesGroup),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openFilter(WidgetTester tester) async {
  await tester.tap(find.text(CatalogStrings.filter));
  await tester.pumpAndSettle();
}

void _expectInside(WidgetTester tester, Finder finder, double width) {
  for (final element in finder.evaluate()) {
    final rect = tester.getRect(find.byElementPredicate((e) => e == element));
    expect(rect.left, greaterThanOrEqualTo(-0.5));
    expect(rect.right, lessThanOrEqualTo(width + 0.5));
  }
}

void main() {
  setUpAll(_cairo);

  group('«الفئات» filter group', () {
    testWidgets('category routes: lists live categories, sends category', (
      tester,
    ) async {
      final rig = _Rig();
      await _pumpListing(tester, rig);
      expect(rig.last, {'page': 1, 'per_page': 24, 'category': 3});

      await _openFilter(tester);
      expect(find.text(CatalogStrings.categories), findsOneWidget);
      // It stands in for the older sub-category «الفئة» row.
      expect(find.text(CatalogStrings.category), findsNothing);
      expect(find.text(CatalogStrings.price), findsOneWidget);

      await tester.tap(find.text(CatalogStrings.categories));
      await tester.pumpAndSettle();
      for (final name in ['بقالة', 'حبوب', 'زيوت', 'ألبان', 'أجبان']) {
        expect(find.text(name), findsOneWidget, reason: name);
      }
      // The page's own category is the default pick.
      expect(find.byIcon(Icons.radio_button_checked), findsOneWidget);

      await tester.tap(find.text('أجبان'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(CatalogStrings.apply));
      await tester.pumpAndSettle();
      // The pick shows under the row.
      expect(find.text('أجبان'), findsOneWidget);
      await tester.tap(find.textContaining(CatalogStrings.showResults));
      await tester.pumpAndSettle();

      expect(rig.last['category'], 21);
      expect(rig.last['page'], 1);
    });

    testWidgets('a root of another branch applies its own id', (tester) async {
      final rig = _Rig();
      await _pumpListing(tester, rig);
      await _openFilter(tester);
      await tester.tap(find.text(CatalogStrings.categories));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ألبان'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(CatalogStrings.apply));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining(CatalogStrings.showResults));
      await tester.pumpAndSettle();
      expect(rig.last['category'], 20);
    });

    testWidgets('«مسح» goes back to the page category', (tester) async {
      final rig = _Rig();
      await _pumpListing(tester, rig);
      await _openFilter(tester);
      await tester.tap(find.text(CatalogStrings.categories));
      await tester.pumpAndSettle();
      await tester.tap(find.text('زيوت'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(CatalogStrings.apply));
      await tester.pumpAndSettle();
      await tester.tap(find.text(CatalogStrings.clear));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining(CatalogStrings.showResults));
      await tester.pumpAndSettle();
      expect(rig.last['category'], 3);
    });

    testWidgets('opt-in: brand and «عرض الكل» listings keep their groups', (
      tester,
    ) async {
      // ListingScreen defaults to no «الفئات» group; only the `c/:slug`
      // route turns it on.
      for (final slug in ['grocery', 'brand:6', allProductsKey]) {
        await _pumpListing(tester, _Rig(), slug: slug, categoriesGroup: false);
        await _openFilter(tester);
        expect(
          find.text(CatalogStrings.categories),
          findsNothing,
          reason: slug,
        );
        expect(find.text(CatalogStrings.price), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    for (final width in [411.0, 360.0]) {
      for (final scale in [1.0, 1.15]) {
        testWidgets('layout at ${width.toInt()} dp, text x$scale', (
          tester,
        ) async {
          final rig = _Rig();
          await _pumpListing(
            tester,
            rig,
            slug: 'kitchen',
            width: width,
            scale: scale,
          );
          await _openFilter(tester);
          expect(tester.takeException(), isNull);
          expect(find.text(CatalogStrings.categories), findsOneWidget);
          _expectInside(tester, find.byType(ListTile), width);

          await tester.tap(find.text(CatalogStrings.categories));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          // Long names wrap instead of overflowing, and rows keep 56 dp.
          final row = find.byKey(const ValueKey('filter-category-30'));
          expect(row, findsOneWidget);
          final rect = tester.getRect(row);
          expect(rect.height, greaterThanOrEqualTo(56));
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(width + 0.5));
          final nested = find.byKey(const ValueKey('filter-category-21'));
          expect(nested, findsOneWidget);
          expect(tester.getRect(nested).right, lessThanOrEqualTo(width + 0.5));
          // Children are indented under their root (start side = right, RTL).
          final rootIcon = tester.getRect(
            find.descendant(
              of: find.byKey(const ValueKey('filter-category-20')),
              matching: find.byType(Icon),
            ),
          );
          final childIcon = tester.getRect(
            find.descendant(of: nested, matching: find.byType(Icon)),
          );
          expect(rootIcon.right, moreOrLessEquals(width - 16, epsilon: 0.5));
          expect(childIcon.right, moreOrLessEquals(width - 36, epsilon: 0.5));
        });
      }
    }

    testWidgets('a failed GET /categories shows retry, not a crash', (
      tester,
    ) async {
      _view(tester, 390, 1);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...await _overrides(_Rig()),
            categoriesProvider.overrideWith(
              (ref) async => throw StateError('down'),
            ),
          ],
          child: MaterialApp(
            theme: dooryTheme(),
            locale: const Locale('ar'),
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => ListingFilterScreen.open(
                      context,
                      initial: ListingFilters.empty,
                      sort: ProductSort.newest,
                      children: const [],
                      categoriesGroup: true,
                    ),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(CatalogStrings.categories));
      await tester.pumpAndSettle();
      expect(find.text(DooryStrings.retry), findsOneWidget);
    });
  });

  group('categories search bar: stores', () {
    final stores = [
      {'id': 12, 'name': 'متجر الشام', 'slug': 'sham-store'},
      {'id': 13, 'name': _longName, 'slug': 'kitchen-store'},
    ];

    Future<List<String>> pump(
      WidgetTester tester,
      _Rig rig, {
      String location = '/categories',
      double width = 390,
      double scale = 1,
    }) async {
      _view(tester, width, scale);
      final log = <String>[];
      final router = GoRouter(
        initialLocation: location,
        routes: [
          GoRoute(
            path: '/categories',
            builder: (_, _) => const CategoriesLandingScreen(),
            routes: [
              GoRoute(
                path: 'browse',
                builder: (_, _) => const CategoriesScreen(),
              ),
              GoRoute(
                path: 'search',
                builder: (_, state) => SearchScreen(
                  initialQuery: state.uri.queryParameters['q'] ?? '',
                ),
              ),
              GoRoute(
                path: 's/:slug',
                builder: (_, state) {
                  log.add('store:${state.pathParameters['slug']}');
                  return const Scaffold(body: Text('store-page'));
                },
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: await _overrides(rig),
          child: MaterialApp.router(
            theme: dooryTheme(),
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            routerConfig: router,
            builder: (context, child) => Directionality(
              textDirection: TextDirection.rtl,
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return log;
    }

    Future<void> openSearchAndType(WidgetTester tester, String text) async {
      await tester.tap(find.byType(DoorySearchField));
      await tester.pumpAndSettle();
      expect(find.byType(SearchScreen), findsOneWidget);
      await tester.enterText(find.byType(TextField), text);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
    }

    for (final (name, location) in [
      ('landing', '/categories'),
      ('rail page', '/categories/browse'),
    ]) {
      testWidgets(
        '$name: the bar opens search; a store match opens the store',
        (tester) async {
          final rig = _Rig(stores: stores);
          final log = await pump(tester, rig, location: location);
          // The bar stays a read-only pill that opens the search page.
          expect(
            tester
                .widget<DoorySearchField>(find.byType(DoorySearchField))
                .readOnly,
            isTrue,
          );

          await openSearchAndType(tester, 'الشام');
          expect(rig.suggestQueries, contains('الشام'));
          final row = find.ancestor(
            of: find.byIcon(Icons.storefront_outlined),
            matching: find.byType(InkWell),
          );
          expect(row, findsNWidgets(2));
          expect(find.text(SearchStrings.storeTag), findsNWidgets(2));

          await tester.tap(row.first);
          await tester.pumpAndSettle();
          expect(find.text('store-page'), findsOneWidget);
          expect(log, ['store:sham-store']);
        },
      );
    }

    testWidgets('store rows are tagged «المتجر», never «الفئة»', (
      tester,
    ) async {
      final rig = _Rig(stores: stores);
      await pump(tester, rig);
      await openSearchAndType(tester, 'الشام');
      // The first row is the typed keyword; it has no store icon or tag.
      expect(find.byIcon(Icons.search), findsWidgets);
      expect(find.text(SearchStrings.categoryTag), findsNothing);
    });

    testWidgets('no matching store: no store rows', (tester) async {
      final rig = _Rig();
      await pump(tester, rig);
      await openSearchAndType(tester, 'xyz');
      expect(find.byIcon(Icons.storefront_outlined), findsNothing);
      expect(find.text(SearchStrings.storeTag), findsNothing);
    });

    testWidgets('a failed suggest call leaves the typed suggestion only', (
      tester,
    ) async {
      final rig = _Rig(suggestFails: true);
      await pump(tester, rig);
      await openSearchAndType(tester, 'متجر');
      expect(tester.takeException(), isNull);
      expect(find.byIcon(Icons.storefront_outlined), findsNothing);
    });

    for (final width in [411.0, 360.0]) {
      for (final scale in [1.0, 1.15]) {
        testWidgets('store rows fit at ${width.toInt()} dp, text x$scale', (
          tester,
        ) async {
          final rig = _Rig(stores: stores);
          await pump(
            tester,
            rig,
            location: '/categories/browse',
            width: width,
            scale: scale,
          );
          await openSearchAndType(tester, 'متجر');
          expect(tester.takeException(), isNull);
          final rows = find.ancestor(
            of: find.byIcon(Icons.storefront_outlined),
            matching: find.byType(InkWell),
          );
          expect(rows, findsNWidgets(2));
          for (final element in rows.evaluate()) {
            final rect = tester.getRect(
              find.byElementPredicate((e) => e == element),
            );
            expect(rect.left, greaterThanOrEqualTo(0));
            expect(rect.right, lessThanOrEqualTo(width + 0.5));
          }
        });
      }
    }
  });
}
