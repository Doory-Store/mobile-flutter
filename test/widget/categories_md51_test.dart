import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/format/price_format.dart';
import 'package:doory_mobile/core/l10n/catalog_strings.dart';
import 'package:doory_mobile/core/l10n/doory_strings.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/models/product_query.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/listing/listing_filter_screen.dart';
import 'package:doory_mobile/features/listing/listing_screen.dart';
import 'package:doory_mobile/features/listing/listing_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_transport.dart';

// MD-51: on the categories listing the «السعر» sheet and the «السعر» group of
// the filter screen look like the Favorites price sheet, and the filter
// screen slides up from the bottom. The store page keeps the old look.

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

const _categories = [
  {'id': 3, 'name': 'بقالة', 'slug': 'grocery', 'parent_id': null},
  {'id': 11, 'name': 'حبوب', 'slug': 'grocery-grains', 'parent_id': 3},
];

const _brands = [
  {'id': 11, 'name': 'دار المونة', 'slug': 'dar', 'product_count': 1},
  {'id': 6, 'name': 'الوردة', 'slug': 'warda', 'product_count': 4},
];

class _Rig {
  final products = <Map<String, dynamic>>[];

  FakeTransport transport() => FakeTransport((path, query) async {
    if (path == '/categories') return _categories;
    if (path == '/brands') {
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

Future<void> _pumpListing(
  WidgetTester tester,
  _Rig rig, {
  String slug = 'grocery',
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

Finder _sheetFields() => find.descendant(
  of: find.byType(BottomSheet),
  matching: find.byType(TextField),
);

String _presetKey(int? min, int? max) =>
    'price-preset-${min ?? ''}-${max ?? ''}';

String _presetLabel(int? min, int? max) {
  if (min != null && max != null) {
    return '${formatSyp(min)} – ${formatSyp(max)}';
  }
  if (min != null) return '${formatSyp(min)}+';
  return formatSyp(max ?? 0);
}

/// Title, «من», «إلى» under it, full-width «تطبيق», «مسح», then presets.
void _expectFavoritesOrder(WidgetTester tester, Finder scope) {
  final fields = find.descendant(of: scope, matching: find.byType(TextField));
  expect(fields, findsNWidgets(2));
  final min = tester.getRect(fields.at(0));
  final max = tester.getRect(fields.at(1));
  expect(max.top, greaterThanOrEqualTo(min.bottom), reason: 'stacked');
  expect(min.left, moreOrLessEquals(max.left, epsilon: 0.5));
  expect(min.width, moreOrLessEquals(max.width, epsilon: 0.5));
  // Favorites labels: «الحد الأدنى» / «الحد الأعلى».
  expect(
    find.descendant(of: scope, matching: find.text(DooryStrings.maxPrice)),
    findsWidgets,
  );

  final apply = find.descendant(
    of: scope,
    matching: find.widgetWithText(FilledButton, DooryStrings.apply),
  );
  final clear = find.descendant(
    of: scope,
    matching: find.widgetWithText(TextButton, DooryStrings.clear),
  );
  expect(apply, findsOneWidget);
  expect(clear, findsOneWidget);
  final applyRect = tester.getRect(apply);
  final clearRect = tester.getRect(clear);
  expect(applyRect.top, greaterThanOrEqualTo(max.bottom));
  expect(clearRect.top, greaterThanOrEqualTo(applyRect.bottom));
  // Full width of the sheet content (16 dp side padding).
  expect(applyRect.width, moreOrLessEquals(390 - 32, epsilon: 1));

  double previousBottom = clearRect.bottom;
  for (final preset in PriceFilterEditor.presets) {
    final row = find.byKey(ValueKey(_presetKey(preset.$1, preset.$2)));
    expect(row, findsOneWidget);
    final rect = tester.getRect(row);
    expect(rect.height, 64);
    expect(rect.top, greaterThanOrEqualTo(previousBottom - 0.5));
    previousBottom = rect.bottom;
    expect(
      find.descendant(
        of: row,
        matching: find.text(_presetLabel(preset.$1, preset.$2)),
      ),
      findsOneWidget,
    );
  }
}

void main() {
  // ---- 1. «السعر» sheet -------------------------------------------------
  testWidgets('MD-51 categories price sheet looks like the Favorites sheet', (
    tester,
  ) async {
    final rig = _Rig();
    await _pumpListing(tester, rig);
    await tester.tap(find.text(CatalogStrings.price));
    await tester.pumpAndSettle();

    final sheet = find.byType(BottomSheet);
    expect(sheet, findsOneWidget);
    expect(tester.widget<BottomSheet>(sheet).showDragHandle, isTrue);
    expect(
      find.descendant(of: sheet, matching: find.text(DooryStrings.priceFilter)),
      findsOneWidget,
    );
    _expectFavoritesOrder(tester, sheet);
    // The old side-by-side fields and the header «تطبيق» are gone.
    expect(find.text('–'), findsNothing);
    expect(find.text(CatalogStrings.maxPrice), findsNothing);
  });

  testWidgets('MD-51 price sheet: a preset + «تطبيق» sends the range and '
      'keeps the other filters', (tester) async {
    final rig = _Rig();
    await _pumpListing(tester, rig);

    // Pick a brand in the filter screen first.
    await tester.tap(find.text(CatalogStrings.filter));
    await tester.pumpAndSettle();
    await tester.tap(find.text(CatalogStrings.brand));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الوردة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(CatalogStrings.apply));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(CatalogStrings.showResults));
    await tester.pumpAndSettle();
    // MD-64: brands go in filters.brands (slugs).
    expect(rig.last['filters'], '{"brands":["warda"]}');

    await tester.tap(find.text(CatalogStrings.price));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('price-preset-25000-50000')),
    );
    await tester.tap(find.byKey(const ValueKey('price-preset-25000-50000')));
    await tester.pumpAndSettle();
    final fields = tester.widgetList<TextField>(_sheetFields()).toList();
    expect(fields.map((f) => f.controller!.text), ['25000', '50000']);
    await tester.tap(find.widgetWithText(FilledButton, DooryStrings.apply));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsNothing);
    expect(rig.last['min_price_syp'], 25000);
    expect(rig.last['max_price_syp'], 50000);
    // MD-64: brands go in filters.brands (slugs).
    expect(rig.last['filters'], '{"brands":["warda"]}');
    expect(rig.last['category'], 3);

    // «مسح» removes the price only; the brand stays.
    await tester.tap(find.text(CatalogStrings.price));
    await tester.pumpAndSettle();
    final again = tester.widgetList<TextField>(_sheetFields()).toList();
    expect(again.map((f) => f.controller!.text), ['25000', '50000']);
    await tester.tap(find.widgetWithText(TextButton, DooryStrings.clear));
    await tester.pumpAndSettle();
    expect(rig.last.containsKey('min_price_syp'), isFalse);
    expect(rig.last.containsKey('max_price_syp'), isFalse);
    // MD-64: brands go in filters.brands (slugs).
    expect(rig.last['filters'], '{"brands":["warda"]}');
  });

  testWidgets('MD-51 price sheet: min above max shows the range error', (
    tester,
  ) async {
    final rig = _Rig();
    await _pumpListing(tester, rig);
    final before = rig.products.length;
    await tester.tap(find.text(CatalogStrings.price));
    await tester.pumpAndSettle();
    await tester.enterText(_sheetFields().at(0), '90000');
    await tester.enterText(_sheetFields().at(1), '1000');
    await tester.tap(find.widgetWithText(FilledButton, DooryStrings.apply));
    await tester.pumpAndSettle();
    expect(find.text(DooryStrings.invalidRange), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(rig.products.length, before);
  });

  testWidgets('MD-51 brand page gets the same Favorites-style price sheet', (
    tester,
  ) async {
    final rig = _Rig();
    await _pumpListing(tester, rig, slug: 'brand:11');
    await tester.tap(find.text(CatalogStrings.price));
    await tester.pumpAndSettle();
    expect(
      tester.widget<BottomSheet>(find.byType(BottomSheet)).showDragHandle,
      isTrue,
    );
    _expectFavoritesOrder(tester, find.byType(BottomSheet));
  });

  // ---- 2. «السعر» inside the filter screen ------------------------------
  testWidgets('MD-51 filter screen price group: stacked fields then presets', (
    tester,
  ) async {
    final rig = _Rig();
    await _pumpListing(tester, rig);
    await tester.tap(find.text(CatalogStrings.filter));
    await tester.pumpAndSettle();
    await tester.tap(find.text(CatalogStrings.price).last);
    await tester.pumpAndSettle();

    final editor = find.byType(PriceFilterEditor);
    expect(editor, findsOneWidget);
    expect(tester.widget<PriceFilterEditor>(editor).stacked, isTrue);
    final fields = find.descendant(
      of: editor,
      matching: find.byType(TextField),
    );
    expect(fields, findsNWidgets(2));
    final min = tester.getRect(fields.at(0));
    final max = tester.getRect(fields.at(1));
    expect(max.top, greaterThanOrEqualTo(min.bottom));
    expect(min.left, moreOrLessEquals(max.left, epsilon: 0.5));
    expect(find.text('–'), findsNothing);
    expect(
      find.descendant(of: editor, matching: find.text(DooryStrings.maxPrice)),
      findsOneWidget,
    );

    double previousBottom = max.bottom;
    for (final preset in PriceFilterEditor.presets) {
      final label = find.descendant(
        of: editor,
        matching: find.text(_presetLabel(preset.$1, preset.$2)),
      );
      expect(label, findsOneWidget);
      final top = tester.getTopLeft(label).dy;
      expect(top, greaterThan(previousBottom));
      previousBottom = top;
    }
    // Apply stays in the screen's footer only; nothing repeated inside.
    expect(find.text(CatalogStrings.apply), findsOneWidget);
    expect(find.text(DooryStrings.clear), findsNothing);

    // A preset still fills the draft; footer «تطبيق» then «عرض النتائج».
    await tester.tap(
      find.descendant(
        of: editor,
        matching: find.text(_presetLabel(50000, 100000)),
      ),
    );
    await tester.pumpAndSettle();
    final filled = tester.widgetList<TextField>(fields).toList();
    expect(filled.map((f) => f.controller!.text), ['50000', '100000']);
    await tester.tap(find.text(CatalogStrings.apply));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(CatalogStrings.showResults));
    await tester.pumpAndSettle();
    expect(rig.last['min_price_syp'], 50000);
    expect(rig.last['max_price_syp'], 100000);
  });

  // ---- 3. Filter screen animation ---------------------------------------
  testWidgets('MD-51 categories filter screen slides up and closes down', (
    tester,
  ) async {
    final rig = _Rig();
    await _pumpListing(tester, rig);
    await tester.tap(find.text(CatalogStrings.filter));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    final screen = find.byType(ListingFilterScreen);
    expect(screen, findsOneWidget);
    final mid = tester.getTopLeft(screen);
    expect(mid.dy, greaterThan(0), reason: 'still below its final place');
    expect(mid.dx, moreOrLessEquals(0, epsilon: 0.5), reason: 'no sideways');

    await tester.pump(const Duration(milliseconds: 60));
    final later = tester.getTopLeft(screen);
    expect(later.dy, lessThan(mid.dy), reason: 'moving upward');
    expect(later.dx, moreOrLessEquals(0, epsilon: 0.5));

    await tester.pumpAndSettle();
    expect(tester.getTopLeft(screen), Offset.zero);

    // Close: the screen moves downward.
    await tester.tap(find.byIcon(Icons.close).last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final closing = tester.getTopLeft(screen);
    expect(closing.dy, greaterThan(0));
    expect(closing.dx, moreOrLessEquals(0, epsilon: 0.5));
    await tester.pumpAndSettle();
    expect(screen, findsNothing);
  });

  testWidgets('MD-51 brand page filter screen also slides up', (tester) async {
    final rig = _Rig();
    await _pumpListing(tester, rig, slug: 'brand:11');
    await tester.tap(find.text(CatalogStrings.filter));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final mid = tester.getTopLeft(find.byType(ListingFilterScreen));
    expect(mid.dy, greaterThan(0));
    expect(mid.dx, moreOrLessEquals(0, epsilon: 0.5));
    await tester.pumpAndSettle();
  });

  // ---- Other pages unchanged --------------------------------------------
  testWidgets('MD-51 store page keeps the old price sheet, price group and '
      'filter transition', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appConfigProvider.overrideWithValue(_config)],
        child: MaterialApp(
          theme: dooryTheme(),
          locale: const Locale('ar'),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Builder(
              builder: (context) => Scaffold(
                body: Column(
                  children: [
                    TextButton(
                      onPressed: () => showPriceFilterSheet(
                        context,
                        initial: ListingFilters.empty,
                      ),
                      child: const Text('price'),
                    ),
                    TextButton(
                      onPressed: () => ListingFilterScreen.open(
                        context,
                        initial: ListingFilters.empty,
                        sort: ProductSort.newest,
                        children: const [],
                        storeId: 3,
                      ),
                      child: const Text('filter'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    // Old sheet: no drag handle, «تطبيق» in the header, side-by-side fields.
    await tester.tap(find.text('price'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<BottomSheet>(find.byType(BottomSheet)).showDragHandle ??
          false,
      isFalse,
    );
    expect(find.byType(FilledButton), findsNothing);
    expect(find.text(DooryStrings.clear), findsNothing);
    final fields = _sheetFields();
    expect(fields, findsNWidgets(2));
    expect(
      tester.getTopLeft(fields.at(0)).dy,
      moreOrLessEquals(tester.getTopLeft(fields.at(1)).dy, epsilon: 0.5),
    );
    expect(find.text('–'), findsOneWidget);
    await tester.tapAt(const Offset(195, 20));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);

    // Old transition: horizontal, not from below.
    await tester.tap(find.text('filter'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final screen = find.byType(ListingFilterScreen);
    expect(screen, findsOneWidget);
    final mid = tester.getTopLeft(screen);
    expect(mid.dy, moreOrLessEquals(0, epsilon: 0.5));
    await tester.pumpAndSettle();

    // Old price group: side-by-side fields.
    await tester.tap(find.text(CatalogStrings.price).last);
    await tester.pumpAndSettle();
    final editor = find.byType(PriceFilterEditor);
    expect(tester.widget<PriceFilterEditor>(editor).stacked, isFalse);
    final pf = find.descendant(of: editor, matching: find.byType(TextField));
    expect(
      tester.getTopLeft(pf.at(0)).dy,
      moreOrLessEquals(tester.getTopLeft(pf.at(1)).dy, epsilon: 0.5),
    );
  });
}
