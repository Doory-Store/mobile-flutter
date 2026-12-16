import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/l10n/catalog_strings.dart';
import 'package:doory_mobile/core/l10n/search_strings.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/search/search_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_transport.dart';

// MD-56: the search results page (opened from the top search bar) filters
// like the categories listing: «فلترة» opens the slide-up filter screen with
// «السعر», «الفئات» (every category, flat, ordered by level, single pick:
// GET /search takes one integer `category`) and «الماركة»; the sort sheet
// lists only what GET /search accepts (newest, price_asc, price_desc).

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

// Listed out of level order on purpose: the filter must sort by level.
const _categories = [
  {'id': 11, 'name': 'دفاتر', 'slug': 'notebooks', 'parent_id': 1, 'level': 2},
  {'id': 111, 'name': 'دفاتر حلزونية', 'slug': 'sp', 'parent_id': 11},
  {'id': 1, 'name': 'القرطاسية والمكتب', 'slug': 'st', 'parent_id': null},
  {'id': 2, 'name': 'عام', 'slug': 'general', 'parent_id': null},
  {'id': 21, 'name': 'متنوع', 'slug': 'misc', 'parent_id': 2},
];
const _order = [1, 2, 11, 21, 111];

Map<String, dynamic> _card(int id, String name) => {
  'id': id,
  'slug': '$id-item',
  'name': name,
  'price_syp': 15000,
  'available': true,
  'can_purchase': true,
  'store_name': 'متجر',
};

late List<Map<String, dynamic>> _searchCalls;

FakeTransport _transport() => FakeTransport((path, query) async {
  switch (path) {
    case '/categories':
      return _categories;
    case '/brands':
      return {
        'data': [
          {'id': 5, 'name': 'ماركة س', 'slug': 'brand-s'},
        ],
        'meta': {'page': 1, 'per_page': 60, 'total': 1, 'last_page': 1},
      };
    case '/search':
      _searchCalls.add({...?query});
      return {
        'data': [_card(2, 'زيت زيتون')],
        'meta': {'page': 1, 'per_page': 24, 'total': 1, 'last_page': 1},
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

Future<void> _cairo() async {
  final loader = FontLoader('Cairo');
  for (final a in ['Regular', 'SemiBold', 'Bold']) {
    loader.addFont(rootBundle.load('assets/fonts/Cairo-$a.ttf'));
  }
  await loader.load();
}

Future<void> _pump(
  WidgetTester tester, {
  double width = 411,
  double scale = 1,
}) async {
  _searchCalls = [];
  tester.view.physicalSize = Size(width, 1400);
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
        apiTransportProvider.overrideWith((ref) => _transport()),
        appConfigProvider.overrideWithValue(_config),
      ],
      child: MaterialApp(
        theme: dooryTheme(),
        locale: const Locale('ar'),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: const SearchScreen(initialQuery: 'زيت'),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openFilter(WidgetTester tester) async {
  await tester.tap(find.text(SearchStrings.filter));
  await tester.pumpAndSettle();
}

Finder _row(Object id) => find.byKey(ValueKey('filter-category-$id'));

final _grey120 = find.byWidgetPredicate(
  (w) => w is SizedBox && w.height == 120 && w.child == null,
);

void main() {
  setUpAll(_cairo);

  testWidgets('the bar has «الفرز», «فلترة» and «السعر» chips', (tester) async {
    await _pump(tester);
    expect(find.text(SearchStrings.sort), findsOneWidget);
    expect(find.text(SearchStrings.filter), findsOneWidget);
    expect(find.text(SearchStrings.priceChip), findsOneWidget);
  });

  testWidgets('the sort sheet lists only the sorts GET /search accepts', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.text(SearchStrings.sort));
    await tester.pumpAndSettle();
    expect(find.text(CatalogStrings.sortNewest), findsOneWidget);
    expect(find.text(CatalogStrings.sortPriceHigh), findsOneWidget);
    expect(find.text(CatalogStrings.sortPriceLow), findsOneWidget);
    for (final unsupported in [
      CatalogStrings.sortRelevance,
      CatalogStrings.sortBestSelling,
      CatalogStrings.sortFavorites,
      CatalogStrings.sortMostRated,
    ]) {
      expect(find.text(unsupported), findsNothing, reason: unsupported);
    }
    await tester.tap(find.text(CatalogStrings.sortPriceLow));
    await tester.pumpAndSettle();
    expect(_searchCalls.last['sort'], 'price_asc');
  });

  group('filter screen', () {
    testWidgets('slides up with exactly «السعر», «الفئات», «الماركة»', (
      tester,
    ) async {
      await _pump(tester);
      await _openFilter(tester);
      expect(find.text(CatalogStrings.price), findsOneWidget);
      expect(find.text(CatalogStrings.categories), findsOneWidget);
      expect(find.text(CatalogStrings.brand), findsOneWidget);
      // No group /search cannot serve.
      expect(find.text('الفئة'), findsNothing);
      expect(find.byKey(const ValueKey('filter-more')), findsNothing);
      // Same look as the categories filter: no 120 dp grey block.
      expect(_grey120, findsNothing);
    });

    testWidgets('«الفئات» lists every category flat, by level, single pick', (
      tester,
    ) async {
      await _pump(tester);
      await _openFilter(tester);
      await tester.tap(find.text(CatalogStrings.categories));
      await tester.pumpAndSettle();
      expect(find.text(CatalogStrings.categoriesAll), findsOneWidget);
      expect(
        find.byKey(const ValueKey('filter-category-multi-note')),
        findsNothing,
      );
      // Roots (1, 2), then level 2 (11, 21), then level 3 (111).
      final tops = [for (final id in _order) tester.getTopLeft(_row(id)).dy];
      expect(tops, [...tops]..sort());
      expect(tops.toSet().length, _order.length);
      // Flat: no indentation, every row starts at the same x.
      final lefts = {for (final id in _order) tester.getTopLeft(_row(id)).dx};
      expect(lefts.length, 1);
      // Radio, not checkboxes.
      expect(find.byIcon(Icons.radio_button_off), findsWidgets);
      expect(find.byIcon(Icons.check_box_outline_blank), findsNothing);
      // Single pick: the second pick replaces the first.
      await tester.tap(_row(11));
      await tester.pump();
      await tester.tap(_row(111));
      await tester.pump();
      expect(find.byIcon(Icons.radio_button_checked), findsOneWidget);
      expect(
        find.descendant(
          of: _row(111),
          matching: find.byIcon(Icons.radio_button_checked),
        ),
        findsOneWidget,
      );
      // «الكل» clears it.
      await tester.tap(find.text(CatalogStrings.categoriesAll));
      await tester.pump();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('filter-category-all')),
          matching: find.byIcon(Icons.radio_button_checked),
        ),
        findsOneWidget,
      );
    });

    testWidgets('category, brand and price reach GET /search', (tester) async {
      await _pump(tester);
      await _openFilter(tester);
      await tester.tap(find.text(CatalogStrings.categories));
      await tester.pumpAndSettle();
      await tester.tap(_row(21));
      await tester.pump();
      await tester.tap(find.text(CatalogStrings.apply));
      await tester.pumpAndSettle();
      await tester.tap(find.text(CatalogStrings.brand));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ماركة س'));
      await tester.pump();
      await tester.tap(find.text(CatalogStrings.apply));
      await tester.pumpAndSettle();
      await tester.tap(find.text(CatalogStrings.price));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '1000');
      await tester.enterText(find.byType(TextField).last, '9000');
      await tester.tap(find.text(CatalogStrings.apply));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining(CatalogStrings.showResults));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final call = _searchCalls.last;
      expect(call['q'], 'زيت');
      expect(call['category'], 21);
      // MD-64: brands go in filters.brands (slugs), not `brand`.
      expect(call['filters'], '{"brands":["brand-s"]}');
      expect(call.containsKey('brand'), isFalse);
      expect(call['min_price_syp'], 1000);
      expect(call['max_price_syp'], 9000);
      expect(call.containsKey('category_ids'), isFalse);
      // The chip shows the number of applied filters.
      expect(find.text('3'), findsWidgets);
    });

    for (final width in [411.0, 360.0]) {
      for (final scale in [1.0, 1.15]) {
        testWidgets('price fields sit 16 dp below the bar, categories fit, at '
            '${width.toInt()} dp x$scale', (tester) async {
          await _pump(tester, width: width, scale: scale);
          await _openFilter(tester);
          expect(tester.takeException(), isNull);
          await tester.tap(find.text(CatalogStrings.categories));
          await tester.pumpAndSettle();
          expect(find.text('القرطاسية والمكتب'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.tap(find.text(CatalogStrings.apply));
          await tester.pumpAndSettle();
          await tester.tap(find.text(CatalogStrings.price));
          await tester.pumpAndSettle();
          final bar = tester.getRect(
            find
                .ancestor(
                  of: find.byTooltip(CatalogStrings.close),
                  matching: find.byType(Material),
                )
                .first,
          );
          final field = tester.getRect(find.byType(TextField).first);
          expect(field.top - bar.bottom, greaterThanOrEqualTo(16));
          expect(field.top - bar.bottom, lessThan(24));
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
