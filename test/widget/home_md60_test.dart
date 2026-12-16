import 'package:doory_mobile/app/app.dart';
import 'package:doory_mobile/app/router.dart';
import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/l10n/catalog_strings.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/categories/categories_screen.dart';
import 'package:doory_mobile/features/home/home_banner_carousel.dart';
import 'package:doory_mobile/features/home/home_categories.dart';
import 'package:doory_mobile/features/home/home_sections.dart';
import 'package:doory_mobile/features/listing/listing_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_transport.dart';

// MD-60: every category entry point on Home opens that category's listing
// (`/c/<slug>` on the Home tab) with the «الفئات» filter group and «الكل»
// picked — never the Categories tab, the rail (`browse`) or anywhere else.

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

const _categories = [
  {'id': 3, 'name': 'بقالة', 'slug': 'grocery', 'parent_id': null, 'level': 1},
  {'id': 31, 'name': 'حبوب', 'slug': 'grains', 'parent_id': 3, 'level': 2},
  {'id': 32, 'name': 'زيوت', 'slug': 'oils', 'parent_id': 3, 'level': 2},
  {'id': 311, 'name': 'أرز', 'slug': 'rice', 'parent_id': 31, 'level': 3},
  {
    'id': 321,
    'name': 'زيت زيتون',
    'slug': 'olive',
    'parent_id': 32,
    'level': 3,
  },
];

const _ids = {'grocery': 3, 'grains': 31, 'oils': 32};

Map<String, dynamic> _card(int id) => {
  'id': id,
  'slug': '$id-item',
  'name': 'منتج $id',
  'store_name': 'متجر',
  'available': true,
  'price_syp': 6000,
  'can_purchase': true,
};

late List<Map<String, dynamic>> _products;

FakeTransport _transport() => FakeTransport((path, query) async {
  switch (path) {
    case '/home':
      return {
        'banners': [
          {
            'id': 1,
            'image_url': 'https://example.test/banner.webp',
            'title': 'بقالة',
            'link_url': 'https://doory.elogyc.com/ar/c/grocery',
          },
        ],
        'featured': [],
        'latest': [],
        'flash_sales': [],
        'flash_sale_products': [],
        'brands': [],
      };
    case '/categories':
      return _categories;
    case '/meta/status':
      return {'maintenance_active': false};
    case '/products':
      _products.add(Map<String, dynamic>.from(query ?? const {}));
      return {
        'data': [for (var i = 0; i < 4; i++) _card(100 + i)],
        'meta': {'page': 1, 'per_page': 24, 'total': 4, 'last_page': 1},
      };
  }
  throw const ApiException(ApiFailureKind.notFound, 'no');
});

Future<ProviderContainer> _pumpHome(WidgetTester tester) async {
  _products = [];
  tester.view.physicalSize = const Size(1200, 9000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiTransportProvider.overrideWith((ref) => _transport()),
        appConfigProvider.overrideWithValue(_config),
      ],
      child: const DooryApp(),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(DooryApp)));
}

Future<void> _expectListing(
  WidgetTester tester,
  ProviderContainer container,
  String slug,
) async {
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  final listing = find.byType(ListingScreen);
  expect(listing, findsOneWidget);
  expect(tester.widget<ListingScreen>(listing).slug, slug);
  expect(tester.widget<ListingScreen>(listing).categoriesFilterGroup, isTrue);
  expect(GoRouterState.of(tester.element(listing)).uri.path, '/c/$slug');
  // Still on the Home tab: not the Categories tab, not the rail.
  final base = container.read(routerProvider).routerDelegate;
  expect(base.currentConfiguration.uri.path, isNot(startsWith('/categories')));
  expect(base.currentConfiguration.uri.path, isNot(contains('browse')));
  expect(find.byType(CategoriesScreen), findsNothing);
  // The parent's full results: `category=<its id>` (descendants included).
  expect(_products.last['category'], _ids[slug]);

  // «الفئات» group present, «الكل» picked.
  await tester.tap(find.text(CatalogStrings.filter).last);
  await tester.pumpAndSettle();
  final group = find.textContaining(
    CatalogStrings.categories,
    findRichText: true,
  );
  expect(group, findsWidgets);
  await tester.tap(group.last);
  await tester.pumpAndSettle();
  final all = find.byKey(const ValueKey('filter-category-all'));
  expect(all, findsOneWidget);
  expect(
    find.descendant(of: all, matching: find.byIcon(Icons.radio_button_checked)),
    findsOneWidget,
  );
  expect(find.byIcon(Icons.radio_button_checked), findsOneWidget);
}

void main() {
  testWidgets('§1 category strip chip → /c/<root>', (tester) async {
    final container = await _pumpHome(tester);
    final chip = find.byType(HomeCategoryChip);
    expect(chip, findsOneWidget);
    await tester.tap(chip);
    await _expectListing(tester, container, 'grocery');
  });

  testWidgets('§2 banner linking to /ar/c/<slug> → /c/<slug>', (tester) async {
    final container = await _pumpHome(tester);
    await tester.tap(find.byType(HomeBannerCarousel));
    await _expectListing(tester, container, 'grocery');
  });

  testWidgets('§7 «مجموعات للتصفح» card → /c/<level 2>', (tester) async {
    final container = await _pumpHome(tester);
    final card = find.descendant(
      of: find.byType(HomeBundlesSection),
      matching: find.byType(InkWell),
    );
    expect(card, findsNWidgets(2));
    await tester.tap(card.first);
    await _expectListing(tester, container, 'grains');
  });

  testWidgets('§9 «فئات شائعة» root row → /c/<root>', (tester) async {
    final container = await _pumpHome(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(HomePopularCategories),
        matching: find.text('بقالة'),
      ),
    );
    await _expectListing(tester, container, 'grocery');
  });

  testWidgets('§9 «فئات شائعة» sub-category chip → /c/<level 2>', (
    tester,
  ) async {
    final container = await _pumpHome(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(HomePopularCategories),
        matching: find.text('زيوت'),
      ),
    );
    await _expectListing(tester, container, 'oils');
  });
}
