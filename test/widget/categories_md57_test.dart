import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/l10n/catalog_strings.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/listing/listing_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_transport.dart';

// MD-57: on c/:slug the «الفئات» filter group lists every descendant of the
// entered category in one flat list ordered by depth (all level 2, then all
// level 3, then level 4), not only the direct children. MD-58: one pick
// (radio) with «الكل», no multi-pick.

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

// Mixed order on purpose; ids grouped by depth below 3 (بقالة).
const _categories = [
  {'id': 111, 'name': 'أرز', 'slug': 'rice', 'parent_id': 11},
  {'id': 3, 'name': 'بقالة', 'slug': 'grocery', 'parent_id': null},
  {'id': 1111, 'name': 'أرز بسمتي', 'slug': 'basmati', 'parent_id': 111},
  {'id': 11, 'name': 'حبوب وبقوليات', 'slug': 'grains', 'parent_id': 3},
  {'id': 121, 'name': 'زيت زيتون', 'slug': 'olive', 'parent_id': 12},
  {'id': 12, 'name': 'زيوت وسمون', 'slug': 'oils', 'parent_id': 3},
  {'id': 112, 'name': 'عدس', 'slug': 'lentils', 'parent_id': 11},
  {'id': 13, 'name': 'سكر', 'slug': 'sugar', 'parent_id': 3},
  {'id': 20, 'name': 'ألبان', 'slug': 'dairy', 'parent_id': null},
  {'id': 21, 'name': 'جبنة', 'slug': 'cheese', 'parent_id': 20},
];
const _level2 = [11, 12, 13];
const _level3 = [111, 112, 121];
const _level4 = [1111];

Future<void> _cairo() async {
  final loader = FontLoader('Cairo');
  for (final a in ['Regular', 'SemiBold', 'Bold']) {
    loader.addFont(rootBundle.load('assets/fonts/Cairo-$a.ttf'));
  }
  await loader.load();
}

late List<Map<String, dynamic>> _products;

FakeTransport _transport() => FakeTransport((path, query) async {
  if (path == '/categories') return _categories;
  if (path == '/products') {
    _products.add(Map<String, dynamic>.from(query ?? const {}));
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

Future<void> _pump(WidgetTester tester, {bool categoriesGroup = true}) async {
  _products = [];
  tester.view.physicalSize = const Size(390, 1200);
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
      child: MaterialApp(
        theme: dooryTheme(),
        locale: const Locale('ar'),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: ListingScreen(
          slug: 'grocery',
          categoriesFilterGroup: categoriesGroup,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openGroup(WidgetTester tester) async {
  await tester.tap(find.text(CatalogStrings.filter));
  await tester.pumpAndSettle();
  // A group with a pick reads «الفئات (1)» (rich text).
  await tester.tap(
    find.textContaining(CatalogStrings.categories, findRichText: true).first,
  );
  await tester.pumpAndSettle();
}

Finder _row(Object id) => find.byKey(ValueKey('filter-category-$id'));

// MD-58: single-select radios (were checkboxes in MD-57).
Finder _checked(Object id) => find.descendant(
  of: _row(id),
  matching: find.byIcon(Icons.radio_button_checked),
);

Future<void> _applyAndShow(WidgetTester tester) async {
  await tester.tap(find.text(CatalogStrings.apply));
  await tester.pumpAndSettle();
  await tester.tap(find.textContaining(CatalogStrings.showResults));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(_cairo);

  testWidgets('every descendant shows, flat, level 2 then 3 then 4', (
    tester,
  ) async {
    await _pump(tester);
    await _openGroup(tester);
    expect(tester.takeException(), isNull);
    expect(_row('all'), findsOneWidget);
    final all = [..._level2, ..._level3, ..._level4];
    for (final id in all) {
      expect(_row(id), findsOneWidget, reason: '$id');
    }
    // Not the entered category itself, nor another root's branch.
    for (final id in [3, 20, 21]) {
      expect(_row(id), findsNothing, reason: '$id');
    }
    double top(int id) => tester.getTopLeft(_row(id)).dy;
    final allTop = tester.getTopLeft(_row('all')).dy;
    final last2 = _level2.map(top).reduce((a, b) => a > b ? a : b);
    final first3 = _level3.map(top).reduce((a, b) => a < b ? a : b);
    final last3 = _level3.map(top).reduce((a, b) => a > b ? a : b);
    final first4 = _level4.map(top).reduce((a, b) => a < b ? a : b);
    expect(allTop, lessThan(_level2.map(top).reduce((a, b) => a < b ? a : b)));
    expect(last2, lessThan(first3), reason: 'level 3 after all level 2');
    expect(last3, lessThan(first4), reason: 'level 4 after all level 3');
    // Within a depth, the tree order is kept (11's children before 12's).
    expect(top(111), lessThan(top(112)));
    expect(top(112), lessThan(top(121)));
    // Flat: no indentation.
    final lefts = {for (final id in all) tester.getTopLeft(_row(id)).dx};
    expect(lefts.length, 1);
    // MD-58: radios with «الكل» picked by default.
    expect(find.byIcon(Icons.check_box_outline_blank), findsNothing);
    expect(_checked('all'), findsOneWidget);
  });

  testWidgets('one level-3 tick sends it as category', (tester) async {
    await _pump(tester);
    await _openGroup(tester);
    await tester.tap(_row(111));
    await tester.pump();
    expect(_checked(111), findsOneWidget);
    expect(_checked('all'), findsNothing);
    await _applyAndShow(tester);
    expect(_products.last['category'], 111);
  });

  testWidgets('MD-58: a level-4 pick replaces a level-2 pick; «الكل» clears', (
    tester,
  ) async {
    await _pump(tester);
    await _openGroup(tester);
    await tester.tap(_row(12));
    await tester.pump();
    await tester.tap(_row(1111));
    await tester.pump();
    expect(_checked(12), findsNothing);
    expect(_checked(1111), findsOneWidget);
    expect(find.byIcon(Icons.radio_button_checked), findsOneWidget);
    await _applyAndShow(tester);
    expect(_products.last['category'], 1111);

    await _openGroup(tester);
    await tester.tap(_row('all'));
    await tester.pump();
    expect(_checked('all'), findsOneWidget);
    expect(find.byIcon(Icons.radio_button_checked), findsOneWidget);
    await _applyAndShow(tester);
    expect(_products.last['category'], 3);
  });

  testWidgets('the other listings keep their single-level «الفئة» group', (
    tester,
  ) async {
    await _pump(tester, categoriesGroup: false);
    await tester.tap(find.text(CatalogStrings.filter));
    await tester.pumpAndSettle();
    expect(find.text(CatalogStrings.categories), findsNothing);
    expect(find.text(CatalogStrings.category), findsOneWidget);
  });
}
