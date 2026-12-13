import 'package:doory_mobile/app/app.dart';
import 'package:doory_mobile/app/router.dart';
import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/l10n/catalog_strings.dart';
import 'package:doory_mobile/core/l10n/doory_strings.dart';
import 'package:doory_mobile/core/l10n/search_strings.dart';
import 'package:doory_mobile/core/l10n/store_strings.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/network/auth_token.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/categories/categories_screen.dart';
import 'package:doory_mobile/features/categories/category_tile_grid.dart';
import 'package:doory_mobile/features/listing/catalog_widgets.dart';
import 'package:doory_mobile/features/listing/listing_screen.dart';
import 'package:doory_mobile/features/search/search_screen.dart';
import 'package:doory_mobile/features/store/store_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_transport.dart';

// MD-52: in the categories rail page's depth-3 layout, each level-2 section
// no longer ends with a «عرض الكل» tile (the side «عرض الكل» in its header
// stays); one «عرض الكل» tile after all sections opens the root. The flat
// layout is unchanged. The categories listing sort chip and its sheet read
// «الترتيب»; the store page and search keep «الفرز».

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

// Shaped like the live tree: القرطاسية والمكتب and مستلزمات الحيوانات
// الأليفة have level-3 children; «عام» is flat with one child; «فارغة» is
// flat without children.
final _categories = [
  {
    'id': 51,
    'name': 'القرطاسية والمكتب',
    'slug': 'stationery',
    'parent_id': null,
  },
  {'id': 52, 'name': 'دفاتر', 'slug': 'notebooks', 'parent_id': 51},
  {'id': 53, 'name': 'دفاتر حلزونية', 'slug': 'spiral', 'parent_id': 52},
  {'id': 54, 'name': 'أقلام', 'slug': 'pens', 'parent_id': 51},
  {'id': 55, 'name': 'أقلام حبر جاف', 'slug': 'ballpoint', 'parent_id': 54},
  {'id': 61, 'name': 'أدوات مكتبية', 'slug': 'office', 'parent_id': 51},
  {
    'id': 56,
    'name': 'مستلزمات الحيوانات الأليفة',
    'slug': 'pets',
    'parent_id': null,
  },
  {'id': 57, 'name': 'طعام الحيوانات', 'slug': 'pet-food', 'parent_id': 56},
  {
    'id': 58,
    'name': 'أوعية الطعام والماء',
    'slug': 'pet-bowls',
    'parent_id': 57,
  },
  {'id': 59, 'name': 'إكسسوارات', 'slug': 'pet-accessories', 'parent_id': 56},
  {'id': 60, 'name': 'مقاود', 'slug': 'leashes', 'parent_id': 59},
  {'id': 1, 'name': 'عام', 'slug': 'general', 'parent_id': null},
  {'id': 2, 'name': 'متنوع', 'slug': 'misc', 'parent_id': 1},
  {'id': 7, 'name': 'فارغة', 'slug': 'empty-root', 'parent_id': null},
];

Map<String, dynamic> _card(int id, String name) => {
  'id': id,
  'slug': '$id-item',
  'name': name,
  'price_syp': 15000,
  'available': true,
  'can_purchase': true,
  'store_name': 'متجر',
  'store': {'id': 3, 'name': 'بقالية أبو سليم', 'slug': 'abu-saleem'},
};

Map<String, dynamic> _page(List<Object> rows) => {
  'data': rows,
  'meta': {'page': 1, 'per_page': 24, 'total': rows.length, 'last_page': 1},
};

FakeTransport _transport() => FakeTransport((path, query) async {
  switch (path) {
    case '/home':
      return {'featured': [], 'latest': []};
    case '/meta/status':
      return {'maintenance_active': false};
    case '/categories':
      return _categories;
    case '/products':
      return _page([_card(1, 'دفتر')]);
    case '/search':
      return {
        ..._page([_card(2, 'زيت زيتون')]),
        'search': {'q': query?['q']},
      };
    case '/stores/abu-saleem':
      return {
        'id': 3,
        'name': 'بقالية أبو سليم',
        'slug': 'abu-saleem',
        'area_label': 'الإنشاءات',
        'followers_count': 12,
        'is_followed': false,
        'average_rating': 3.9,
        'reviews_count': 0,
        'products': _page([_card(1, 'دفتر')]),
      };
    case '/favorites':
    case '/product-watches':
    case '/followed-stores':
      return _page(const []);
  }
  throw const ApiException(ApiFailureKind.notFound, 'no');
});

Future<SharedPreferences> _prefs() {
  SharedPreferences.setMockInitialValues({});
  return SharedPreferences.getInstance();
}

void _size(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// The real app; opens the rail page on [root].
Future<void> _pumpRail(WidgetTester tester, String root) async {
  _size(tester);
  final prefs = await _prefs();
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
  final router = ProviderScope.containerOf(
    tester.element(find.byType(DooryApp)),
  ).read(routerProvider);
  router.go('/categories/browse?root=$root');
  await tester.pumpAndSettle();
  expect(find.byType(CategoriesScreen), findsOneWidget);
}

Future<void> _pumpHome(
  WidgetTester tester,
  Widget home, {
  bool rtlWrap = true,
}) async {
  _size(tester);
  final prefs = await _prefs();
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
        home: rtlWrap
            ? Directionality(textDirection: TextDirection.rtl, child: home)
            : home,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _sideViewAll() => find.widgetWithText(TextButton, DooryStrings.viewAll);

void main() {
  // ---- 1. Depth-3 layout ------------------------------------------------
  testWidgets('MD-52 depth-3: no «عرض الكل» tile per section, side buttons '
      'stay, one end tile', (tester) async {
    await _pumpRail(tester, 'stationery');

    // Three level-2 sections, each with its side «عرض الكل».
    for (final name in ['دفاتر', 'أقلام', 'أدوات مكتبية']) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    expect(_sideViewAll(), findsNWidgets(3));
    // Level-3 tiles.
    expect(find.text('دفاتر حلزونية'), findsOneWidget);
    expect(find.text('أقلام حبر جاف'), findsOneWidget);
    // Only the end tile is left (3 section tiles removed).
    expect(find.byType(ShowAllCategoryTile), findsOneWidget);
    // Side buttons + end tile label.
    expect(find.text(DooryStrings.viewAll), findsNWidgets(4));

    // The end tile comes after every section.
    final tile = tester.getRect(find.byType(ShowAllCategoryTile));
    for (final name in ['دفاتر حلزونية', 'أقلام حبر جاف', 'أدوات مكتبية']) {
      expect(
        tile.top,
        greaterThanOrEqualTo(tester.getRect(find.text(name)).bottom),
        reason: name,
      );
    }
  });

  testWidgets('MD-52 depth-3: a side «عرض الكل» opens its level-2 child', (
    tester,
  ) async {
    await _pumpRail(tester, 'stationery');
    // Second section header: «أقلام».
    final header = find.ancestor(
      of: find.text('أقلام'),
      matching: find.byType(Row),
    );
    await tester.tap(
      find.descendant(of: header.first, matching: _sideViewAll()),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ListingScreen), findsOneWidget);
    expect(
      tester.widget<ListingScreen>(find.byType(ListingScreen)).slug,
      'pens',
    );
  });

  testWidgets('MD-52 depth-3: the end tile opens the selected root', (
    tester,
  ) async {
    await _pumpRail(tester, 'pets');
    expect(_sideViewAll(), findsNWidgets(2));
    expect(find.byType(ShowAllCategoryTile), findsOneWidget);
    await tester.tap(find.byType(ShowAllCategoryTile));
    await tester.pumpAndSettle();
    expect(find.byType(ListingScreen), findsOneWidget);
    expect(
      tester.widget<ListingScreen>(find.byType(ListingScreen)).slug,
      'pets',
    );
  });

  // ---- Flat layout unchanged -------------------------------------------
  testWidgets('MD-52 flat layout keeps its trailing «عرض الكل» tile and has '
      'no side button', (tester) async {
    await _pumpRail(tester, 'general');
    expect(find.text('متنوع'), findsOneWidget);
    expect(_sideViewAll(), findsNothing);
    expect(find.byType(ShowAllCategoryTile), findsOneWidget);
    expect(find.text(DooryStrings.viewAll), findsOneWidget);
    await tester.tap(find.byType(ShowAllCategoryTile));
    await tester.pumpAndSettle();
    expect(
      tester.widget<ListingScreen>(find.byType(ListingScreen)).slug,
      'general',
    );
  });

  testWidgets('MD-52 flat root without children still shows only «عرض الكل»', (
    tester,
  ) async {
    await _pumpRail(tester, 'empty-root');
    expect(_sideViewAll(), findsNothing);
    expect(find.byType(ShowAllCategoryTile), findsOneWidget);
  });

  // ---- 2. «الترتيب» -----------------------------------------------------
  testWidgets('MD-52 categories listing sort chip and sheet read «الترتيب»', (
    tester,
  ) async {
    await _pumpHome(tester, const ListingScreen(slug: 'stationery'));
    expect(
      find.widgetWithText(DooryFilterChip, CatalogStrings.listingSort),
      findsOneWidget,
    );
    expect(find.text(CatalogStrings.sort), findsNothing);
    expect(CatalogStrings.listingSort, 'الترتيب');

    await tester.tap(find.text(CatalogStrings.listingSort));
    await tester.pumpAndSettle();
    final sheet = find.byType(BottomSheet);
    expect(sheet, findsOneWidget);
    expect(
      find.descendant(of: sheet, matching: find.text('الترتيب')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.text(CatalogStrings.sort)),
      findsNothing,
    );
    expect(find.text(CatalogStrings.sortNewest), findsOneWidget);
  });

  testWidgets('MD-52 brand page listing also reads «الترتيب»', (tester) async {
    await _pumpHome(tester, const ListingScreen(slug: 'brand:11'));
    expect(find.text(CatalogStrings.listingSort), findsOneWidget);
    expect(find.text(CatalogStrings.sort), findsNothing);
  });

  // ---- Other pages keep «الفرز» -----------------------------------------
  testWidgets('MD-52 search keeps «الفرز» on its chip and sort sheet', (
    tester,
  ) async {
    await _pumpHome(
      tester,
      const SearchScreen(initialQuery: 'زيت'),
      rtlWrap: false,
    );
    expect(find.text(SearchStrings.sort), findsOneWidget);
    expect(find.text(CatalogStrings.listingSort), findsNothing);
    await tester.tap(find.text(SearchStrings.sort));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('الفرز'),
      ),
      findsOneWidget,
    );
    expect(find.text(CatalogStrings.listingSort), findsNothing);
  });

  testWidgets('MD-52 store products tab keeps «الفرز» on its chip and sheet', (
    tester,
  ) async {
    _size(tester);
    final prefs = await _prefs();
    final router = GoRouter(
      initialLocation: '/s/abu-saleem',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(),
          routes: browseRoutes(),
        ),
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
          apiTransportProvider.overrideWith((ref) => _transport()),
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
    expect(find.byType(StoreScreen), findsOneWidget);
    final tab = find.descendant(
      of: find.byKey(const ValueKey('store-tabs')),
      matching: find.text(StoreStrings.tabProducts),
    );
    await tester.ensureVisible(tab);
    await tester.tap(tab);
    await tester.pumpAndSettle();

    final chips = find.byKey(const ValueKey('store-product-chips'));
    expect(tester.widget<ListingChipBar>(chips).sortLabel, CatalogStrings.sort);
    expect(
      find.descendant(of: chips, matching: find.text('الفرز')),
      findsOneWidget,
    );
    expect(find.text(CatalogStrings.listingSort), findsNothing);
    await tester.tap(
      find.descendant(of: chips, matching: find.text(CatalogStrings.sort)),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('الفرز'),
      ),
      findsOneWidget,
    );
    expect(find.text(CatalogStrings.listingSort), findsNothing);
  });
}
