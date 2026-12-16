import 'dart:convert';

import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/l10n/catalog_strings.dart';
import 'package:doory_mobile/core/l10n/search_strings.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/models/catalog_models.dart';
import 'package:doory_mobile/data/models/product_query.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/listing/listing_screen.dart';
import 'package:doory_mobile/features/listing/listing_state.dart';
import 'package:doory_mobile/features/search/search_screen.dart';
import 'package:doory_mobile/features/store/store_feed.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_transport.dart';

// MD-64: 1 the «الماركة» list reads every page of GET /brands and never
// clips a name; 2 brands are multi-select (≤ 20) in filters.brands; 3 the
// server's filter_options become feature groups (multi-select, ≤ 24 pairs)
// in filters.features, on the category listing, search and store pages.

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

const _categories = [
  {'id': 3, 'name': 'بقالة', 'slug': 'grocery', 'parent_id': null},
  {'id': 12, 'name': 'زيوت', 'slug': 'grocery-oil', 'parent_id': 3},
];

const _longName =
    'شركة الشرق الأوسط للصناعات الغذائية والمنظفات المنزلية ومستحضرات '
    'التجميل المحدودة';

const _options = [
  {
    'label': 'الخامة',
    'values': ['طبيعية', 'قطن'],
  },
  {
    'label': 'الوزن',
    'values': ['1 كغ'],
  },
];

Map<String, dynamic> _brand(int id, String slug, String name) => {
  'id': id,
  'slug': slug,
  'name': name,
  'product_count': 1,
};

Map<String, dynamic> get _card => {
  'id': 1,
  'slug': '1',
  'name': 'منتج',
  'price_syp': 15000,
  'available': true,
  'can_purchase': true,
  'store_name': 'متجر',
};

class _Rig {
  _Rig({List<List<Map<String, dynamic>>>? brandPages, this.options = _options})
    : brandPages =
          brandPages ??
          [
            [_brand(1, 'sham', 'الشام'), _brand(2, 'noor', 'نور')],
          ];

  final List<List<Map<String, dynamic>>> brandPages;
  final List<Map<String, dynamic>> options;
  final products = <Map<String, dynamic>>[];
  final searches = <Map<String, dynamic>>[];
  final brandQueries = <Map<String, dynamic>>[];

  Map<String, dynamic> _page(Map<String, dynamic>? query) => {
    'data': [_card],
    'meta': {'page': 1, 'per_page': 24, 'total': 1, 'last_page': 1},
    // Like the live API: only requests that send `filters` get options.
    if (query?.containsKey('filters') ?? false) 'filter_options': options,
  };

  FakeTransport transport() => FakeTransport((path, query) async {
    switch (path) {
      case '/categories':
        return _categories;
      case '/brands':
        brandQueries.add({...?query});
        final page = (query?['page'] as int?) ?? 1;
        return {
          'data': brandPages[page - 1],
          'meta': {
            'page': page,
            'per_page': 60,
            'total': brandPages.fold<int>(0, (n, p) => n + p.length),
            'last_page': brandPages.length,
          },
        };
      case '/products':
        products.add({...?query});
        return _page(query);
      case '/search':
        searches.add({...?query});
        return {
          ..._page(query),
          'search': {'q': query?['q']},
        };
      case '/favorites':
      case '/product-watches':
      case '/followed-stores':
        return {
          'data': [],
          'meta': {'page': 1, 'per_page': 24, 'total': 0, 'last_page': 1},
        };
    }
    throw const ApiException(ApiFailureKind.notFound, 'no');
  });

  /// The listing request (not the filter screen's per_page=1 count).
  Map<String, dynamic> get lastListing =>
      products.lastWhere((q) => q['per_page'] != 1);
}

Future<void> _pump(
  WidgetTester tester,
  _Rig rig, {
  Widget home = const ListingScreen(slug: 'grocery'),
  Size size = const Size(390, 844),
  double scale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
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
        builder: (context, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openFilter(WidgetTester tester) async {
  await tester.tap(find.text(CatalogStrings.filter).first);
  await tester.pumpAndSettle();
}

Future<void> _openGroup(WidgetTester tester, String title) async {
  // Once picked, the row reads «title (n)» (rich text).
  final row = find.textContaining(title, findRichText: true).first;
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
}

Future<void> _tick(WidgetTester tester, Key key) async {
  final row = find.byKey(key);
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
}

/// Back to the group list, then «عرض النتائج».
Future<void> _applyAndShow(WidgetTester tester) async {
  await tester.tap(find.text(CatalogStrings.apply));
  await tester.pumpAndSettle();
  await tester.tap(find.textContaining(CatalogStrings.showResults));
  await tester.pumpAndSettle();
}

Checkbox _box(WidgetTester tester, Key key) => tester.widget<Checkbox>(
  find.descendant(of: find.byKey(key), matching: find.byType(Checkbox)),
);

Map<String, dynamic> _filters(Map<String, dynamic> query) =>
    jsonDecode(query['filters'] as String) as Map<String, dynamic>;

void main() {
  setUpAll(() async {
    final loader = FontLoader('Cairo');
    for (final a in ['Regular', 'SemiBold', 'Bold']) {
      loader.addFont(rootBundle.load('assets/fonts/Cairo-$a.ttf'));
    }
    await loader.load();
  });

  group('MD-64 filters param', () {
    test('brands and features in one JSON, deduped and capped', () {
      expect(encodeProductFilters(), isNull);
      expect(encodeProductFilters(emptyObject: true), '{}');
      expect(
        encodeProductFilters(brands: [' a ', 'a', '', 'b']),
        '{"brands":["a","b"]}',
      );
      expect(
        encodeProductFilters(
          brands: ['a'],
          features: [
            ['اللون', 'أسود'],
            ['اللون', 'أسود'],
            ['الوزن', '1 كغ'],
            ['bad'],
          ],
        ),
        '{"brands":["a"],"features":[["اللون","أسود"],["الوزن","1 كغ"]]}',
      );
      final brands =
          jsonDecode(
                encodeProductFilters(
                  brands: [for (var i = 0; i < 30; i++) 'b$i'],
                )!,
              )['brands']
              as List;
      expect(brands, hasLength(maxFilterBrands));
      final pairs =
          jsonDecode(
                encodeProductFilters(
                  features: [
                    for (var i = 0; i < 30; i++) ['ل', 'v$i'],
                  ],
                )!,
              )['features']
              as List;
      expect(pairs, hasLength(maxFilterFeatures));
    });

    test('never more than 4096 bytes', () {
      final long = 'ق' * 300;
      final json = encodeProductFilters(
        brands: [for (var i = 0; i < 20; i++) '$long$i'],
        features: [
          for (var i = 0; i < 24; i++) [long, '$long$i'],
        ],
      )!;
      expect(utf8.encode(json).length, lessThanOrEqualTo(maxFiltersBytes));
    });

    test('/products and /search both send filters; {} on request', () {
      const query = ProductsQuery(
        q: 'زيت',
        brandSlugs: ['sham', 'noor'],
        features: [
          ['الخامة', 'قطن'],
        ],
      );
      for (final search in [false, true]) {
        final params = query.toQuery(search: search)!;
        expect(
          params['filters'],
          '{"brands":["sham","noor"],"features":[["الخامة","قطن"]]}',
        );
        expect(params.containsKey('brand'), isFalse);
        expect(params.containsKey('brand_id'), isFalse);
      }
      expect(
        const ProductsQuery(withFilterOptions: true)
            .toQuery(search: false)!['filters'],
        '{}',
      );
      expect(
        const ProductsQuery().toQuery(search: false)!.containsKey('filters'),
        isFalse,
      );
      // A brand's own page keeps brand_id.
      expect(
        const ProductsQuery(brandId: 7).toQuery(search: false)!['brand_id'],
        7,
      );
    });

    test('filter_options parse as returned; blanks and repeats dropped', () {
      final groups = parseFilterOptions([
        {
          'label': 'اللون',
          'values': ['أسود', 'أسود', ' ', 'ذهبي'],
        },
        {
          'label': ' ',
          'values': ['x'],
        },
        {'label': 'فارغ', 'values': []},
        {
          'label': 'اللون',
          'values': ['أحمر'],
        },
        'junk',
      ]);
      expect(groups.map((g) => g.label), ['اللون']);
      expect(groups.single.values, ['أسود', 'ذهبي']);
      expect(parseFilterOptions(null), isEmpty);
    });

    test('active count: brands once, each feature label once; clear', () {
      const filters = ListingFilters(
        brands: [
          FilterBrand(slug: 'a', name: 'أ'),
          FilterBrand(slug: 'b', name: 'ب'),
        ],
        features: [
          FilterFeature('الخامة', 'قطن'),
          FilterFeature('الخامة', 'طبيعية'),
          FilterFeature('الوزن', '1 كغ'),
        ],
      );
      expect(filters.activeCount(), 3);
      expect(filters.brandSummary, 'أ، ب');
      expect(filters.featureValues('الخامة'), ['قطن', 'طبيعية']);
      final cleared = filters.copyWith(clearBrand: true, clearFeatures: true);
      expect(cleared.activeCount(), 0);
      expect(ListingFilters.empty.activeCount(), 0);
    });

    test('store page: features make the query non-default', () {
      const query = StoreFeedQuery();
      expect(query.isDefault, isTrue);
      final next = query.copyWith(
        features: const [FilterFeature('اللون', 'أسود')],
      );
      expect(next.isDefault, isFalse);
      expect(next.features.single.value, 'أسود');
    });
  });

  group('MD-64 item 1: every brand, in full', () {
    testWidgets('all pages of GET /brands are listed', (tester) async {
      final rig = _Rig(
        brandPages: [
          [for (var i = 1; i <= 60; i++) _brand(i, 'b$i', 'ماركة $i')],
          [_brand(61, 'b61', 'ماركة الصفحة الثانية')],
        ],
      );
      await _pump(tester, rig);
      await _openFilter(tester);
      await _openGroup(tester, CatalogStrings.brand);
      expect(rig.brandQueries.map((q) => q['page']), [1, 2]);
      expect(rig.brandQueries.every((q) => q['per_page'] == 60), isTrue);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('filter-brand-b61')),
        300,
        scrollable: find.descendant(
          of: find.byKey(const ValueKey('filter-brand-list')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text('ماركة الصفحة الثانية'), findsOneWidget);
    });

    testWidgets('a long name wraps in full at 360 dp ×1.3, never clipped', (
      tester,
    ) async {
      final rig = _Rig(
        brandPages: [
          [_brand(1, 'long', _longName), _brand(2, 'noor', 'نور')],
        ],
      );
      await _pump(tester, rig, size: const Size(360, 780), scale: 1.3);
      await _openFilter(tester);
      await _openGroup(tester, CatalogStrings.brand);
      final text = tester.widget<Text>(find.text(_longName));
      expect(text.maxLines, isNull);
      expect(text.overflow, isNull);
      final textRect = tester.getRect(find.text(_longName));
      final rowRect = tester.getRect(
        find.byKey(const ValueKey('filter-brand-long')),
      );
      expect(textRect.height, greaterThan(40)); // more than one line
      expect(textRect.top, greaterThanOrEqualTo(rowRect.top));
      expect(textRect.bottom, lessThanOrEqualTo(rowRect.bottom));
      expect(tester.takeException(), isNull);
    });
  });

  group('MD-64 item 2: brands multi-select', () {
    testWidgets('two brands go in filters.brands; «كل الماركات» clears', (
      tester,
    ) async {
      final rig = _Rig();
      await _pump(tester, rig);
      await _openFilter(tester);
      await _openGroup(tester, CatalogStrings.brand);
      expect(_box(tester, const ValueKey('filter-brand-all')).value, isTrue);
      await _tick(tester, const ValueKey('filter-brand-sham'));
      await _tick(tester, const ValueKey('filter-brand-noor'));
      expect(_box(tester, const ValueKey('filter-brand-sham')).value, isTrue);
      expect(_box(tester, const ValueKey('filter-brand-noor')).value, isTrue);
      expect(_box(tester, const ValueKey('filter-brand-all')).value, isFalse);
      await tester.tap(find.text(CatalogStrings.apply));
      await tester.pumpAndSettle();
      // The group row: « (2)» and both names.
      expect(find.text('الشام، نور'), findsOneWidget);
      expect(find.textContaining('(2)', findRichText: true), findsOneWidget);
      await tester.tap(find.textContaining(CatalogStrings.showResults));
      await tester.pumpAndSettle();
      expect(_filters(rig.lastListing), {
        'brands': ['sham', 'noor'],
      });
      expect(rig.lastListing.containsKey('brand_id'), isFalse);
      // The chip counts the brand group once.
      expect(find.text('1'), findsWidgets);

      // Unticking one keeps the other.
      await _openFilter(tester);
      await _openGroup(tester, CatalogStrings.brand);
      await _tick(tester, const ValueKey('filter-brand-sham'));
      await _applyAndShow(tester);
      expect(_filters(rig.lastListing), {
        'brands': ['noor'],
      });

      await _openFilter(tester);
      await _openGroup(tester, CatalogStrings.brand);
      await _tick(tester, const ValueKey('filter-brand-all'));
      await _applyAndShow(tester);
      expect(rig.lastListing['filters'], '{}');
    });

    testWidgets('at 20 the unticked brands are disabled, with a note', (
      tester,
    ) async {
      final rig = _Rig(
        brandPages: [
          [for (var i = 1; i <= 22; i++) _brand(i, 'b$i', 'ماركة $i')],
        ],
      );
      await _pump(tester, rig, size: const Size(390, 3000));
      await _openFilter(tester);
      await _openGroup(tester, CatalogStrings.brand);
      for (var i = 1; i <= 20; i++) {
        await _tick(tester, ValueKey('filter-brand-b$i'));
      }
      expect(find.byKey(const ValueKey('filter-brand-cap')), findsOneWidget);
      expect(find.text(CatalogStrings.brandLimit(20)), findsOneWidget);
      final b21 = _box(tester, const ValueKey('filter-brand-b21'));
      expect(b21.value, isFalse);
      expect(b21.onChanged, isNull);
      await tester.tap(find.byKey(const ValueKey('filter-brand-b21')));
      await tester.pumpAndSettle();
      expect(_box(tester, const ValueKey('filter-brand-b21')).value, isFalse);
      // A ticked one can still be unticked, which frees a slot.
      await _tick(tester, const ValueKey('filter-brand-b1'));
      expect(find.byKey(const ValueKey('filter-brand-cap')), findsNothing);
      expect(
        _box(tester, const ValueKey('filter-brand-b21')).onChanged,
        isNotNull,
      );
      await _applyAndShow(tester);
      expect((_filters(rig.lastListing)['brands'] as List), hasLength(19));
    });
  });

  group('MD-64 feature filters from filter_options', () {
    testWidgets('only the server labels show; OR within, AND across', (
      tester,
    ) async {
      final rig = _Rig();
      await _pump(tester, rig);
      expect(rig.lastListing['filters'], '{}'); // asks for filter_options
      await _openFilter(tester);
      expect(find.text('الخامة'), findsOneWidget);
      expect(find.text('الوزن'), findsOneWidget);
      // No made-up groups (the other spec labels are not in the answer).
      expect(find.text(CatalogStrings.color), findsNothing);
      expect(find.text(CatalogStrings.size), findsNothing);

      await _openGroup(tester, 'الخامة');
      expect(find.text('طبيعية'), findsOneWidget);
      expect(find.text('قطن'), findsOneWidget);
      await _tick(tester, const ValueKey('filter-feature-الخامة-طبيعية'));
      await _tick(tester, const ValueKey('filter-feature-الخامة-قطن'));
      await tester.tap(find.text(CatalogStrings.apply));
      await tester.pumpAndSettle();
      expect(find.text('طبيعية، قطن'), findsOneWidget);
      await _openGroup(tester, 'الوزن');
      await _tick(tester, const ValueKey('filter-feature-الوزن-1 كغ'));
      await tester.tap(find.text(CatalogStrings.apply));
      await tester.pumpAndSettle();
      // The live count already carries the draft.
      expect(_filters(rig.products.last)['features'], hasLength(3));
      await tester.tap(find.textContaining(CatalogStrings.showResults));
      await tester.pumpAndSettle();
      expect(_filters(rig.lastListing), {
        'features': [
          ['الخامة', 'طبيعية'],
          ['الخامة', 'قطن'],
          ['الوزن', '1 كغ'],
        ],
      });
      // Two feature labels → the chip shows 2.
      expect(find.text('2'), findsWidgets);

      // «مسح» on the filter screen clears brands and features too.
      await _openFilter(tester);
      await tester.tap(find.text(CatalogStrings.clear).first);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining(CatalogStrings.showResults));
      await tester.pumpAndSettle();
      expect(rig.lastListing['filters'], '{}');
    });

    testWidgets('brands and features share one filters JSON', (tester) async {
      final rig = _Rig();
      await _pump(tester, rig);
      await _openFilter(tester);
      await _openGroup(tester, CatalogStrings.brand);
      await _tick(tester, const ValueKey('filter-brand-noor'));
      await tester.tap(find.text(CatalogStrings.apply));
      await tester.pumpAndSettle();
      await _openGroup(tester, 'الوزن');
      await _tick(tester, const ValueKey('filter-feature-الوزن-1 كغ'));
      await _applyAndShow(tester);
      expect(
        rig.lastListing['filters'],
        '{"brands":["noor"],"features":[["الوزن","1 كغ"]]}',
      );
    });

    testWidgets('no filter_options → no feature rows', (tester) async {
      final rig = _Rig(options: const []);
      await _pump(tester, rig);
      await _openFilter(tester);
      expect(find.text('الخامة'), findsNothing);
      expect(find.text('الوزن'), findsNothing);
    });

    testWidgets('at 24 pairs the unticked values are disabled, with a note', (
      tester,
    ) async {
      final rig = _Rig(
        options: [
          {
            'label': 'المقاس',
            'values': [for (var i = 1; i <= 26; i++) 'م$i'],
          },
        ],
      );
      await _pump(tester, rig, size: const Size(390, 3000));
      await _openFilter(tester);
      await _openGroup(tester, 'المقاس');
      for (var i = 1; i <= 24; i++) {
        await _tick(tester, ValueKey('filter-feature-المقاس-م$i'));
      }
      expect(find.byKey(const ValueKey('filter-feature-cap')), findsOneWidget);
      expect(find.text(CatalogStrings.featureLimit(24)), findsOneWidget);
      final v25 = _box(tester, const ValueKey('filter-feature-المقاس-م25'));
      expect(v25.value, isFalse);
      expect(v25.onChanged, isNull);
      await _applyAndShow(tester);
      expect((_filters(rig.lastListing)['features'] as List), hasLength(24));
    });

    testWidgets('search: options from GET /search, picks sent back to it', (
      tester,
    ) async {
      final rig = _Rig();
      await _pump(
        tester,
        rig,
        home: const SearchScreen(initialQuery: 'زيت'),
        size: const Size(411, 1400),
      );
      expect(rig.searches.last['filters'], '{}');
      await tester.tap(find.text(SearchStrings.filter));
      await tester.pumpAndSettle();
      await _openGroup(tester, 'الخامة');
      await _tick(tester, const ValueKey('filter-feature-الخامة-قطن'));
      await tester.tap(find.text(CatalogStrings.apply));
      await tester.pumpAndSettle();
      await _openGroup(tester, CatalogStrings.brand);
      await _tick(tester, const ValueKey('filter-brand-sham'));
      await tester.tap(find.text(CatalogStrings.apply));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining(CatalogStrings.showResults));
      await tester.pumpAndSettle();
      final call = rig.searches.lastWhere((q) => q['per_page'] != 1);
      expect(call['q'], 'زيت');
      expect(
        call['filters'],
        '{"brands":["sham"],"features":[["الخامة","قطن"]]}',
      );
      expect(call.containsKey('brand'), isFalse);
      expect(find.text('2'), findsWidgets);
    });
  });
}
