import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/l10n/catalog_strings.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/listing/listing_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_transport.dart';

// MD-46: every sort and filter on the categories listing sends the query
// param GET /products accepts, and nothing else is offered.

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

const _categories = [
  {'id': 3, 'name': 'بقالة', 'slug': 'grocery', 'parent_id': null},
  {'id': 11, 'name': 'حبوب', 'slug': 'grocery-grains', 'parent_id': 3},
  {'id': 12, 'name': 'زيوت', 'slug': 'grocery-oil', 'parent_id': 3},
];

const _brands = [
  {'id': 11, 'name': 'دار المونة', 'slug': 'dar', 'product_count': 1},
  {'id': 6, 'name': 'الوردة', 'slug': 'warda', 'product_count': 4},
];

class _Rig {
  final products = <Map<String, dynamic>>[];
  var brandCalls = 0;

  FakeTransport transport() => FakeTransport((path, query) async {
    if (path == '/categories') return _categories;
    if (path == '/brands') {
      brandCalls++;
      return {
        'data': _brands,
        'meta': {'page': 1, 'per_page': 60, 'total': 2, 'last_page': 1},
      };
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

Future<void> _pump(WidgetTester tester, _Rig rig, String slug) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiTransportProvider.overrideWith((ref) => rig.transport()),
        appConfigProvider.overrideWithValue(_config),
      ],
      child: MaterialApp(
        theme: dooryTheme(),
        locale: const Locale('ar'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: ListingScreen(slug: slug),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openFilter(WidgetTester tester) async {
  await tester.tap(find.text(CatalogStrings.filter));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('first load sends category, page and per_page only', (
    tester,
  ) async {
    final rig = _Rig();
    await _pump(tester, rig, 'grocery');
    expect(rig.products, hasLength(1));
    // MD-64: page 1 also sends `filters={}` to get `filter_options`.
    expect(rig.last, {
      'page': 1,
      'per_page': 24,
      'category': 3,
      'filters': '{}',
    });
  });

  testWidgets(
    'sort sends sort=price_desc / price_asc and drops it for newest',
    (tester) async {
      final rig = _Rig();
      await _pump(tester, rig, 'grocery');

      Future<void> pick(String label) async {
        // MD-52: the listing sort chip reads «الترتيب».
        await tester.tap(find.text(CatalogStrings.listingSort));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      await pick(CatalogStrings.sortPriceHigh);
      expect(rig.last['sort'], 'price_desc');
      expect(rig.last['category'], 3);
      expect(rig.last['page'], 1);

      await pick(CatalogStrings.sortPriceLow);
      expect(rig.last['sort'], 'price_asc');

      await pick(CatalogStrings.sortNewest);
      expect(rig.last.containsKey('sort'), isFalse);
    },
  );

  testWidgets('price chip sends min_price_syp and max_price_syp', (
    tester,
  ) async {
    final rig = _Rig();
    await _pump(tester, rig, 'grocery');

    await tester.tap(find.text(CatalogStrings.price));
    await tester.pumpAndSettle();
    // The sheet's own price fields (the search pill is a TextField too).
    final fields = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.at(0), '25000');
    await tester.enterText(fields.at(1), '100000');
    await tester.tap(find.text(CatalogStrings.apply));
    await tester.pumpAndSettle();

    expect(rig.last['min_price_syp'], 25000);
    expect(rig.last['max_price_syp'], 100000);
    expect(rig.last['category'], 3);
  });

  testWidgets('category chip sends the picked subcategory as category', (
    tester,
  ) async {
    final rig = _Rig();
    await _pump(tester, rig, 'grocery');

    // MD-52: «الترتيب» is wider than «الفرز», so «الفئة» can sit past the
    // edge of its horizontal scroller; scroll it into view first.
    await tester.ensureVisible(find.text(CatalogStrings.category));
    await tester.pumpAndSettle();
    await tester.tap(find.text(CatalogStrings.category));
    await tester.pumpAndSettle();
    await tester.tap(find.text('زيوت'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(CatalogStrings.apply));
    await tester.pumpAndSettle();

    expect(rig.last['category'], 12);
  });

  // MD-64: the brand filter sends slugs in `filters.brands`, not brand_id.
  testWidgets('filter screen brand sends filters.brands from GET /brands', (
    tester,
  ) async {
    final rig = _Rig();
    await _pump(tester, rig, 'grocery');
    expect(rig.last.containsKey('brand_id'), isFalse);

    await _openFilter(tester);
    await tester.tap(find.text(CatalogStrings.brand));
    await tester.pumpAndSettle();
    expect(rig.brandCalls, 1);
    expect(find.text(CatalogStrings.allBrands), findsOneWidget);
    await tester.tap(find.text('دار المونة'));
    await tester.pumpAndSettle();
    // Back to the group list (footer «تطبيق»), then show results.
    await tester.tap(find.text(CatalogStrings.apply));
    await tester.pumpAndSettle();
    expect(find.text('دار المونة'), findsOneWidget); // summary under the row
    await tester.tap(find.textContaining(CatalogStrings.showResults));
    await tester.pumpAndSettle();

    expect(rig.last['filters'], '{"brands":["dar"]}');
    expect(rig.last.containsKey('brand_id'), isFalse);
    expect(rig.last['category'], 3);
    // The filter chip counts the brand.
    expect(find.text('1'), findsWidgets);

    // «كل الماركات» clears it.
    await _openFilter(tester);
    await tester.tap(find.textContaining(CatalogStrings.brand));
    await tester.pumpAndSettle();
    await tester.tap(find.text(CatalogStrings.allBrands));
    await tester.pumpAndSettle();
    await tester.tap(find.text(CatalogStrings.apply));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(CatalogStrings.showResults));
    await tester.pumpAndSettle();
    expect(rig.last.containsKey('brand_id'), isFalse);
    expect(rig.last['filters'], '{}');
  });

  testWidgets('filter screen sends brand with price and category together', (
    tester,
  ) async {
    final rig = _Rig();
    await _pump(tester, rig, 'grocery');
    await _openFilter(tester);

    await tester.tap(find.text(CatalogStrings.price));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), '1000');
    await tester.tap(find.text(CatalogStrings.apply));
    await tester.pumpAndSettle();

    await tester.tap(find.text(CatalogStrings.brand));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الوردة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(CatalogStrings.apply));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(CatalogStrings.showResults));
    await tester.pumpAndSettle();

    expect(rig.last['filters'], '{"brands":["warda"]}');
    expect(rig.last['min_price_syp'], 1000);
    expect(rig.last['category'], 3);
  });

  testWidgets('a brand page has no brand filter row (brand_id comes from it)', (
    tester,
  ) async {
    final rig = _Rig();
    await _pump(tester, rig, 'brand:11');
    expect(rig.last['brand_id'], 11);

    await _openFilter(tester);
    expect(find.text(CatalogStrings.price), findsOneWidget);
    expect(find.text(CatalogStrings.brand), findsNothing);
    expect(find.text(CatalogStrings.unsupported), findsNothing);
  });
}
