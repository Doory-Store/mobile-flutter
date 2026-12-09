import 'dart:convert';

import 'package:doory_mobile/app/app.dart';
import 'package:doory_mobile/app/router.dart';
import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/l10n/card_strings.dart';
import 'package:doory_mobile/core/l10n/doory_strings.dart';
import 'package:doory_mobile/core/l10n/favorites_strings.dart';
import 'package:doory_mobile/core/l10n/pdp_strings.dart';
import 'package:doory_mobile/core/l10n/search_strings.dart';
import 'package:doory_mobile/core/l10n/shop_strings.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/theme/doory_colors.dart';
import 'package:doory_mobile/core/widgets/card_image_carousel.dart';
import 'package:doory_mobile/core/widgets/product_card.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/models/catalog_models.dart';
import 'package:doory_mobile/data/models/commerce_models.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/auth/session_controller.dart';
import 'package:doory_mobile/features/favorites/alert_row_card.dart';
import 'package:doory_mobile/features/favorites/favorite_row_card.dart';
import 'package:doory_mobile/features/favorites/favorites_filter.dart';
import 'package:doory_mobile/features/favorites/favorites_screen.dart';
import 'package:doory_mobile/features/favorites/followed_store_row.dart';
import 'package:doory_mobile/features/favorites/followed_stores_switch.dart';
import 'package:doory_mobile/features/favorites/similar_products_screen.dart';
import 'package:doory_mobile/features/listing/cached_gallery.dart';
import 'package:doory_mobile/features/product/product_screen.dart';
import 'package:doory_mobile/features/search/browsing_history.dart';
import 'package:doory_mobile/features/search/history_row_card.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_transport.dart';

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

/// A signed-in session without an account API (the sample build): the
/// device favorites and follows are shown and written, as these UI tests
/// expect. Guests cannot save favorites or follow stores (MD-14; see
/// account_gate_test.dart).
class _SampleSignedIn extends SessionController {
  @override
  SessionState build() => SessionState(
    user: BuyerUser(id: 1, phone: '', name: 'تجربة'),
    status: AuthStatus.signedIn,
  );
}

final _sampleSession = sessionProvider.overrideWith(_SampleSignedIn.new);

/// Live prices returned by `GET /products/{id}` (defaults to the snapshot).
final _livePrices = <int, int>{};

Map<String, dynamic> _detail(int id) => {
  'id': id,
  'slug': '$id-item',
  'name': 'منتج $id',
  'store': {'id': 3, 'name': 'بقالية أبو سليم', 'slug': 'abu-saleem'},
  'category': {'id': 12, 'name': 'زيوت وسمون', 'slug': 'grocery-oil'},
  'photos': [
    'https://example.test/storage/products/$id/card.webp',
    if (id == 2) ...[
      'https://example.test/storage/products/$id/b.webp',
      'https://example.test/storage/products/$id/c.webp',
    ],
  ],
  'options': [
    {'id': 1, 'label': '250 مل', 'available': true},
  ],
  'price_syp': _livePrices[id] ?? 6000,
  'can_purchase': true,
  'available': true,
  'average_rating': 3.9,
  'reviews_count': 10,
  'share': {'url': 'https://example.test/ar/p/$id-item'},
};

Map<String, dynamic> _card(int id, {int price = 6000}) => {
  'id': id,
  'slug': '$id-item',
  'name': 'منتج مقترح $id',
  'store_name': 'فرن الياسمين',
  'store_slug': 'furn-al-yasmin',
  'available': true,
  'price_syp': price,
  'can_purchase': true,
};

FakeTransport _transport({
  List<Map<String, dynamic>> products = const [],
  List<String>? productQueries,
}) => FakeTransport((path, query) async {
  if (path == '/home') return {'featured': [], 'latest': []};
  if (path == '/categories') return [];
  if (path == '/meta/status') return {'maintenance_active': false};
  if (path == '/products') {
    productQueries?.add(jsonEncode(query));
    if (products.isEmpty) {
      throw const ApiException(ApiFailureKind.notFound, 'x');
    }
    return {
      'data': products,
      'meta': {
        'page': 1,
        'per_page': 10,
        'total': products.length,
        'last_page': 1,
      },
    };
  }
  if (path == '/stores/abu-saleem') {
    return {
      'id': 3,
      'name': 'بقالية أبو سليم',
      'slug': 'abu-saleem',
      'area_label': 'الإنشاءات',
      'followers_count': 1500,
      'average_rating': 4.5,
      'reviews_count': 12,
      'products': {
        'data': [
          {..._card(51), 'name': 'منتج متجر 51', 'store_slug': 'abu-saleem'},
          {..._card(52), 'name': 'منتج متجر 52', 'store_slug': 'abu-saleem'},
        ],
        'meta': {'page': 1, 'per_page': 20, 'total': 2, 'last_page': 1},
      },
    };
  }
  if (path == '/stores/furn-al-yasmin') {
    return {
      'id': 4,
      'name': 'فرن الياسمين',
      'slug': 'furn-al-yasmin',
      'products': {
        'data': [
          {..._card(61), 'name': 'منتج متجر 61'},
        ],
        'meta': {'page': 1, 'per_page': 20, 'total': 1, 'last_page': 1},
      },
    };
  }
  final product = RegExp(r'^/products/(\d+)$').firstMatch(path);
  if (product != null) return _detail(int.parse(product.group(1)!));
  throw const ApiException(ApiFailureKind.notFound, 'no');
});

Map<String, Object?> _fav(
  int id, {
  String? name,
  String? brand,
  int? price = 6000,
  int? favoritedPrice,
  int? categoryId = 12,
  String? categoryName = 'زيوت وسمون',
  int? compareAt,
  int? discount,
  bool available = true,
}) => {
  'id': id,
  'slug': '$id-item',
  'name': name ?? 'منتج $id',
  'store_name': 'بقالية أبو سليم',
  'store_slug': 'abu-saleem',
  'available': available,
  'price_syp': price,
  'can_purchase': true,
  'average_rating': 4.0,
  'reviews_count': 270,
  'brand_name': brand,
  'compare_at_syp': compareAt,
  'discount_percent': discount,
  'favorited_price_syp': favoritedPrice ?? price,
  'favorited_at': '2026-11-28T10:00:00.000',
  'category_id': categoryId,
  'category_name': categoryName,
  'share_url': 'https://example.test/ar/p/$id-item',
};

Future<SharedPreferences> _prefs([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

Map<String, Object> _favPrefs(List<Map<String, Object?>> items) => {
  FavoriteEntriesController.storageKey: jsonEncode(items),
};

class _App {
  _App(this.container, this.tester);

  final ProviderContainer container;
  final WidgetTester tester;

  void go(String location) => container.read(routerProvider).go(location);
}

Future<_App> _pump(
  WidgetTester tester,
  SharedPreferences prefs, {
  FakeTransport? transport,
  String location = '/favorites',
  bool guest = false,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiTransportProvider.overrideWith((ref) => transport ?? _transport()),
        appConfigProvider.overrideWithValue(_config),
        if (!guest) _sampleSession,
      ],
      child: const DooryApp(),
    ),
  );
  await tester.pumpAndSettle();
  final app = _App(
    ProviderScope.containerOf(tester.element(find.byType(DooryApp))),
    tester,
  );
  app.go(location);
  await tester.pumpAndSettle();
  return app;
}

List<int> _rowOrder(WidgetTester tester) {
  final rows = tester.widgetList<FavoriteRowCard>(find.byType(FavoriteRowCard));
  final withY = [
    for (final row in rows)
      (
        row.entry.id,
        tester.getTopLeft(find.byKey(ValueKey('fav-row-${row.entry.id}'))).dy,
      ),
  ]..sort((a, b) => a.$2.compareTo(b.$2));
  return [for (final item in withY) item.$1];
}

bool _cairoLoaded = false;

Future<void> _ensureCairo() async {
  if (_cairoLoaded) return;
  final loader = FontLoader('Cairo');
  for (final asset in [
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-SemiBold.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    loader.addFont(rootBundle.load(asset));
  }
  await loader.load();
  _cairoLoaded = true;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _ensureCairo();
  });
  setUp(_livePrices.clear);

  group('controller', () {
    test('migrates v1 entries tolerantly and writes v2', () async {
      final prefs = await _prefs({
        FavoriteEntriesController.legacyStorageKey: jsonEncode([
          {'id': 1, 'slug': '1-a', 'name': 'زيت', 'price_syp': 6000},
          {'id': 'bad'},
          {
            'id': 2,
            'name': 'سكر',
            'price_syp': 9000,
            'price_is_estimate': true,
          },
        ]),
      });
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          _sampleSession,
        ],
      );
      addTearDown(container.dispose);
      final entries = container.read(favoriteEntriesProvider);
      expect(entries.map((e) => e.id), [1, 2]);
      expect(entries.first.favoritedPriceSyp, 6000);
      expect(entries.last.favoritedPriceSyp, isNull);
      expect(container.read(favoritesProvider).map((c) => c.id), [1, 2]);

      await container
          .read(favoritesProvider.notifier)
          .toggle(const ProductCardModel(id: 3, slug: '3', name: 'رز'));
      expect(
        prefs.getString(FavoriteEntriesController.legacyStorageKey),
        isNull,
      );
      expect(prefs.getString(FavoriteEntriesController.storageKey), isNotNull);
      expect(container.read(favoritesProvider).first.id, 3);
    });

    test(
      'insertAt restores at the same index; enrich fills category',
      () async {
        final prefs = await _prefs(
          _favPrefs([
            _fav(1),
            _fav(2, categoryId: null, categoryName: null),
            _fav(3),
          ]),
        );
        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            _sampleSession,
          ],
        );
        addTearDown(container.dispose);
        final notifier = container.read(favoriteEntriesProvider.notifier);
        final second = container.read(favoriteEntriesProvider)[1];
        await notifier.remove(2);
        await notifier.insertAt(second, 1);
        expect(container.read(favoriteEntriesProvider).map((e) => e.id), [
          1,
          2,
          3,
        ]);
        await notifier.enrich(2, categoryId: 7, categoryName: 'منظفات');
        expect(
          container.read(favoriteEntriesProvider)[1].categoryName,
          'منظفات',
        );
      },
    );

    test('filter: search normalises, price hides unpriced, sorts', () {
      FavoriteEntry entry(int id, String name, int? price, {String? brand}) =>
          FavoriteEntry.fromJson(
            _fav(id, name: name, price: price, brand: brand),
          )!;
      final items = [
        entry(1, 'زَيت أُولِيفا', 9000),
        entry(2, 'سكر', null),
        entry(3, 'رز', 3000, brand: 'الوادي'),
        entry(4, 'شاي', 6000),
      ];
      expect(
        applyFavoritesFilter(
          items,
          const FavoritesFilter(query: 'زيت اوليفا'),
        ).map((e) => e.id),
        [1],
      );
      expect(
        applyFavoritesFilter(
          items,
          const FavoritesFilter(query: 'الوادى'),
        ).map((e) => e.id),
        [3],
      );
      expect(
        applyFavoritesFilter(
          items,
          const FavoritesFilter(minPriceSyp: 4000, maxPriceSyp: 9000),
        ).map((e) => e.id),
        [1, 4],
      );
    });
  });

  testWidgets('guest layout: login card, «مقترحات لك» in red, no strip', (
    tester,
  ) async {
    await _pump(
      tester,
      await _prefs(),
      transport: _transport(products: [_card(31), _card(32)]),
      guest: true,
    );
    expect(find.byKey(const ValueKey('fav-guest-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('fav-strip')), findsNothing);
    expect(find.text(FavoritesStrings.guestTitle), findsOneWidget);
    expect(find.text(FavoritesStrings.login), findsOneWidget);
    expect(find.text(FavoritesStrings.forYou), findsOneWidget);
    final tag = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const ValueKey('fav-for-you-unsupported')),
        matching: find.text(SearchStrings.unsupported),
      ),
    );
    expect(tag.style?.color, DooryColors.backendMissing);
    expect(find.text(ShopStrings.addAllToCart), findsNothing);
    expect(find.text('إضافة الكل إلى السلة'), findsNothing);
  });

  testWidgets('bottom bar label is «المفضلات»', (tester) async {
    await _pump(tester, await _prefs());
    expect(DooryStrings.tabFavorites, 'المفضلات');
    expect(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('المفضلات'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('المفضلة'),
      ),
      findsNothing,
    );
  });

  testWidgets('strip order (RTL), switching, and ?tab= deep link', (
    tester,
  ) async {
    final app = await _pump(tester, await _prefs(_favPrefs([_fav(1)])));
    final keys = ['favorites', 'alerts', 'stores', 'history'];
    final xs = [
      for (final key in keys)
        tester.getCenter(find.byKey(ValueKey('fav-tab-$key'))).dx,
    ];
    // Right to left: المفضلات first (rightmost), سجل التصفح last.
    for (var i = 1; i < xs.length; i++) {
      expect(xs[i], lessThan(xs[i - 1]));
    }
    expect(find.text(FavoritesStrings.tabFavorites), findsWidgets);
    expect(find.text(FavoritesStrings.tabAlerts), findsOneWidget);
    expect(find.text(FavoritesStrings.tabStores), findsOneWidget);
    expect(find.text(FavoritesStrings.tabHistory), findsOneWidget);
    expect(find.byType(FavoriteRowCard), findsOneWidget);
    expect(find.text(ShopStrings.addAllToCart), findsNothing);
    expect(find.text('إضافة الكل إلى السلة'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('fav-tab-alerts')));
    await tester.pumpAndSettle();
    expect(find.text(FavoritesStrings.alertsEmptyTitle), findsOneWidget);
    expect(find.byType(FavoriteRowCard), findsNothing);
    expect(app.container.read(favoritesTabProvider), FavoritesTab.alerts);

    app.go('/favorites?tab=stores');
    await tester.pumpAndSettle();
    expect(find.text(FavoritesStrings.storesEmptyTitle), findsOneWidget);

    app.go('/favorites?tab=history');
    await tester.pumpAndSettle();
    expect(find.text(SearchStrings.historyEmpty), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('fav-tab-favorites')));
    await tester.pumpAndSettle();
    expect(find.byType(FavoriteRowCard), findsOneWidget);
  });

  testWidgets('filter bar: search, price range, category, three sorts', (
    tester,
  ) async {
    await _pump(
      tester,
      await _prefs(
        _favPrefs([
          _fav(1, name: 'زيت زيتون', price: 9000),
          _fav(
            2,
            name: 'منظف أرضيات',
            price: 3000,
            categoryId: 7,
            categoryName: 'منظفات',
          ),
          _fav(3, name: 'زيت ذرة', price: 6000),
        ]),
      ),
    );
    expect(_rowOrder(tester), [1, 2, 3]);

    // Search.
    await tester.tap(find.byKey(const ValueKey('fav-search-open')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('fav-search-field')),
      'زيت',
    );
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(_rowOrder(tester), [1, 3]);
    await tester.tap(find.byKey(const ValueKey('fav-search-close')));
    await tester.pumpAndSettle();
    expect(_rowOrder(tester), [1, 2, 3]);

    // Price range.
    await tester.tap(find.byKey(const ValueKey('fav-chip-price')));
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(fields.evaluate().length - 2), '4000');
    await tester.enterText(fields.last, '9000');
    await tester.tap(find.text(DooryStrings.apply));
    await tester.pumpAndSettle();
    expect(_rowOrder(tester), [1, 3]);
    expect(find.text(FavoritesStrings.priceRange(4000, 9000)), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('fav-chip-price')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(DooryStrings.clear));
    await tester.pumpAndSettle();
    expect(_rowOrder(tester), [1, 2, 3]);

    // Category: only the categories present in favorites.
    await tester.tap(find.byKey(const ValueKey('fav-chip-category')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('fav-category-12')), findsOneWidget);
    expect(find.byKey(const ValueKey('fav-category-7')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('fav-category-7')));
    await tester.pumpAndSettle();
    expect(_rowOrder(tester), [2]);
    await tester.tap(find.byKey(const ValueKey('fav-chip-category')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('fav-category-all')));
    await tester.pumpAndSettle();

    // Sorts.
    await tester.tap(find.byKey(const ValueKey('fav-chip-sort')));
    await tester.pumpAndSettle();
    expect(find.text(FavoritesStrings.sortNewest), findsOneWidget);
    await tester.tap(find.text(FavoritesStrings.sortPriceLow));
    await tester.pumpAndSettle();
    expect(_rowOrder(tester), [2, 3, 1]);
    await tester.tap(find.byKey(const ValueKey('fav-chip-sort')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(FavoritesStrings.sortPriceHigh).last);
    await tester.pumpAndSettle();
    expect(_rowOrder(tester), [1, 3, 2]);
    await tester.tap(find.byKey(const ValueKey('fav-chip-sort')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(FavoritesStrings.sortNewest));
    await tester.pumpAndSettle();
    expect(_rowOrder(tester), [1, 2, 3]);
  });

  testWidgets('row: 3-dot menu items, delete with undo, share, similar', (
    tester,
  ) async {
    final queries = <String>[];
    final app = await _pump(
      tester,
      await _prefs(_favPrefs([_fav(1), _fav(2), _fav(3)])),
      transport: _transport(
        products: [_card(1), _card(40), _card(41)],
        productQueries: queries,
      ),
    );
    Finder more(int id) => find.descendant(
      of: find.byKey(ValueKey('fav-row-$id')),
      matching: find.byKey(const ValueKey('fav-row-more')),
    );

    await tester.tap(more(2));
    await tester.pumpAndSettle();
    expect(find.text(FavoritesStrings.menuSimilar), findsOneWidget);
    expect(find.text(FavoritesStrings.menuShare), findsOneWidget);
    expect(find.text(FavoritesStrings.menuDelete), findsOneWidget);
    expect(find.text('إضافة إلى المجموعة'), findsNothing);

    await tester.tap(find.text(FavoritesStrings.menuDelete));
    await tester.pumpAndSettle();
    expect(_rowOrder(tester), [1, 3]);
    expect(find.text(ShopStrings.removedFromFavorites), findsOneWidget);
    await tester.tap(find.text(ShopStrings.undo));
    await tester.pumpAndSettle();
    expect(_rowOrder(tester), [1, 2, 3]);
    expect(
      app.container.read(favoriteEntriesProvider)[1].favoritedPriceSyp,
      6000,
    );

    await tester.tap(more(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text(FavoritesStrings.menuShare));
    await tester.pumpAndSettle();
    expect(find.text(PdpStrings.shareTitle), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    await tester.tap(more(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text(FavoritesStrings.menuSimilar));
    await tester.pumpAndSettle();
    expect(find.byType(SimilarProductsScreen), findsOneWidget);
    expect(
      GoRouterState.of(tester.element(find.byType(SimilarProductsScreen)))
          .uri
          .path,
      '/favorites/products/1/similar',
    );
    // Same category, without the product itself.
    expect(queries.any((q) => q.contains('"category":12')), isTrue);
    expect(
      find.textContaining('منتج مقترح 40', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining('منتج مقترح 1', findRichText: true),
      findsNothing,
    );
  });

  testWidgets('row: «منخفض من» strip, discount, unavailable', (tester) async {
    _livePrices[1] = 42000;
    _livePrices[2] = 8000;
    await _pump(
      tester,
      await _prefs(
        _favPrefs([
          _fav(1, price: 50000),
          _fav(2, price: 8000, compareAt: 10000, discount: 20, brand: 'نستله'),
          _fav(3, available: false),
        ]),
      ),
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('fav-row-1')),
        matching: find.byKey(const ValueKey('fav-row-drop-strip')),
      ),
      findsOneWidget,
    );
    expect(find.text(FavoritesStrings.droppedFrom), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('fav-row-2')),
        matching: find.byKey(const ValueKey('fav-row-struck')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('fav-row-3')),
        matching: find.byKey(const ValueKey('fav-row-unavailable')),
      ),
      findsOneWidget,
    );
  });

  testWidgets('alerts tab: local rows, red note, chip removal with undo', (
    tester,
  ) async {
    await _pump(
      tester,
      await _prefs({
        'doory.mock.price-watches.v1': ['5'],
        'doory.mock.stock-watches.v1': ['5', '6'],
      }),
      location: '/favorites?tab=alerts',
    );
    expect(find.byKey(const ValueKey('fav-strip')), findsOneWidget);
    final note = tester.widget<Text>(find.text(FavoritesStrings.alertsNote));
    expect(note.style?.color, DooryColors.backendMissing);
    expect(find.byType(AlertRowCard), findsNWidgets(2));
    final row5 = find.byKey(const ValueKey('alert-row-5'));
    expect(
      find.descendant(
        of: row5,
        matching: find.text(FavoritesStrings.alertPriceDrop),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: row5,
        matching: find.text(FavoritesStrings.alertBackInStock),
      ),
      findsOneWidget,
    );
    expect(find.text('منتج 5'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: row5,
        matching: find.byKey(const ValueKey('alert-chip-price-close')),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: row5,
        matching: find.text(FavoritesStrings.alertPriceDrop),
      ),
      findsNothing,
    );
    await tester.tap(find.text(ShopStrings.undo));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('alert-row-5')),
        matching: find.text(FavoritesStrings.alertPriceDrop),
      ),
      findsOneWidget,
    );

    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('alert-row-6')),
        matching: find.byKey(const ValueKey('alert-row-delete')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AlertRowCard), findsOneWidget);
  });

  testWidgets('stores tab: local rows, red note, unsupported numeric key', (
    tester,
  ) async {
    await _pump(
      tester,
      await _prefs({
        'doory.mock.followed-stores.v1': ['42', 'abu-saleem'],
      }),
      location: '/favorites?tab=stores',
    );
    final note = tester.widget<Text>(find.text(FavoritesStrings.storesNote));
    expect(note.style?.color, DooryColors.backendMissing);
    expect(find.byType(FollowedStoreRow), findsNWidgets(2));
    expect(find.text('بقالية أبو سليم'), findsOneWidget);
    expect(find.text('الإنشاءات'), findsOneWidget);
    expect(find.text(FavoritesStrings.storeFallback), findsOneWidget);
    expect(find.text(SearchStrings.unsupported), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('store-row-abu-saleem')),
        matching: find.byKey(const ValueKey('store-row-unfollow')),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text(FavoritesStrings.unfollowTitle('بقالية أبو سليم')),
      findsOneWidget,
    );
    await tester.tap(
      find.widgetWithText(FilledButton, FavoritesStrings.unfollow),
    );
    await tester.pumpAndSettle();
    expect(find.byType(FollowedStoreRow), findsOneWidget);
  });

  testWidgets('history tab reuses the browsing history body', (tester) async {
    final app = await _pump(tester, await _prefs(_favPrefs([_fav(1)])));
    await app.container
        .read(browsingHistoryProvider.notifier)
        .record(
          HistoryEntry(
            card: const ProductCardModel(id: 9, slug: '9-item', name: 'منتج 9'),
            viewedAt: DateTime(2026, 11, 28),
          ),
        );
    await tester.tap(find.byKey(const ValueKey('fav-tab-history')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('history-switch-card')), findsOneWidget);
    expect(find.byType(HistoryRowCard), findsOneWidget);
    expect(
      find.byKey(const ValueKey('history-tab-delete-all')),
      findsOneWidget,
    );
    // No AppBar on the tab: the strip stays on top.
    expect(find.byKey(const ValueKey('fav-strip')), findsOneWidget);
  });

  testWidgets('«مقترحات لك» closes the favorites tab, in red', (tester) async {
    await _pump(
      tester,
      await _prefs(_favPrefs([_fav(1)])),
      transport: _transport(products: [_card(1), _card(31)]),
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('fav-for-you')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text(FavoritesStrings.forYou), findsOneWidget);
    final tag = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const ValueKey('fav-for-you-unsupported')),
        matching: find.text(SearchStrings.unsupported),
      ),
    );
    expect(tag.style?.color, DooryColors.backendMissing);
    // Saved products are left out of the suggestions.
    expect(
      find.textContaining('منتج مقترح 1', findRichText: true),
      findsNothing,
    );
    expect(
      find.textContaining('منتج مقترح 31', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets(
    '«مقترحات لك»: Home card + red purchased-by, «عرض الكل» at the end edge',
    (tester) async {
      await _pump(
        tester,
        await _prefs(_favPrefs([_fav(1)])),
        transport: _transport(products: [_card(31), _card(32)]),
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('card-purchased-by')).first,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.byType(ProductCard), findsNWidgets(2));
      expect(find.byKey(const ValueKey('card-purchased-by')), findsNWidgets(2));
      final line = tester.widget<Text>(
        find.text(CardStrings.purchasedBy(20)).first,
      );
      expect(line.style?.color, DooryColors.backendMissing);
      expect(CardStrings.purchasedBy(20), 'اشترى 20 شخصاً هذا المنتج');

      // RTL: the end edge is the left; the link lines up with the grid edge.
      final link = tester.getRect(
        find.byKey(const ValueKey('fav-for-you-view-all')),
      );
      final leftCard = find
          .byType(ProductCard)
          .evaluate()
          .map((e) {
            return tester.getRect(find.byWidget(e.widget));
          })
          .reduce((a, b) => a.left < b.left ? a : b);
      expect(link.left, moreOrLessEquals(leftCard.left, epsilon: 0.5));
      expect(link.left, moreOrLessEquals(ProductCardMetrics.gap, epsilon: 0.5));
    },
  );

  test('card metrics: purchased-by adds one 14 dp row only when asked', () {
    expect(ProductCardMetrics.textBlockHeight(1), 94);
    expect(ProductCardMetrics.textBlockHeight(1, showPurchasedBy: true), 110);
  });

  testWidgets('row: store line, name under it, Home card details', (
    tester,
  ) async {
    _livePrices[2] = 8000;
    await _pump(
      tester,
      await _prefs(
        _favPrefs([
          _fav(
            2,
            name: 'قهوة عربية',
            brand: 'نستله',
            price: 8000,
            compareAt: 10000,
            discount: 20,
          ),
        ]),
      ),
    );
    Finder inRow(String key) => find.descendant(
      of: find.byKey(const ValueKey('fav-row-2')),
      matching: find.byKey(ValueKey(key)),
    );
    final seller = tester.getRect(inRow('fav-row-seller'));
    final title = tester.getRect(inRow('fav-row-title'));
    expect(title.top, greaterThanOrEqualTo(seller.bottom - 0.5));
    expect(find.text('نستله'), findsOneWidget);
    expect(find.text('قهوة عربية'), findsOneWidget);
    for (final key in [
      'fav-row-photo-reviews',
      'fav-row-net-discount',
      'fav-row-purchased-by',
      'fav-row-price',
      'fav-row-add',
    ]) {
      expect(inRow(key), findsOneWidget, reason: key);
    }
    final purchased = tester.widget<Text>(
      find.descendant(
        of: inRow('fav-row-purchased-by'),
        matching: find.byType(Text),
      ),
    );
    expect(purchased.data, CardStrings.purchasedBy(20));
    expect(purchased.style?.color, DooryColors.backendMissing);
    // Price first, then the struck old price on the same row.
    final price = tester.getRect(inRow('fav-row-price'));
    final struck = tester.getRect(inRow('fav-row-struck'));
    expect(struck.center.dy, moreOrLessEquals(price.center.dy, epsilon: 4));
    expect(struck.right, lessThanOrEqualTo(price.left + 0.5));
  });

  testWidgets('stores tab switch: «المتاجر» / «المنتجات»', (tester) async {
    final app = await _pump(
      tester,
      await _prefs({
        'doory.mock.followed-stores.v1': ['42', 'furn-al-yasmin', 'abu-saleem'],
      }),
      location: '/favorites?tab=stores',
    );
    expect(find.byKey(const ValueKey('stores-mode-switch')), findsOneWidget);
    expect(find.text(FavoritesStrings.storesModeStores), findsOneWidget);
    expect(find.text(FavoritesStrings.storesModeProducts), findsOneWidget);
    final stores = tester.getCenter(
      find.byKey(const ValueKey('stores-mode-stores')),
    );
    final products = tester.getCenter(
      find.byKey(const ValueKey('stores-mode-products')),
    );
    expect(stores.dx, greaterThan(products.dx)); // RTL: «المتاجر» first.
    expect(find.byType(FollowedStoreRow), findsNWidgets(3));

    await tester.tap(find.byKey(const ValueKey('stores-mode-products')));
    await tester.pumpAndSettle();
    expect(
      app.container.read(followedStoresModeProvider),
      FollowedStoresMode.products,
    );
    expect(find.byType(FollowedStoreRow), findsNothing);
    final note = tester.widget<Text>(
      find.textContaining(FavoritesStrings.storeProductsNote),
    );
    expect(note.style?.color, DooryColors.backendMissing);
    expect(
      find.textContaining(FavoritesStrings.storeProductsSkipped(1)),
      findsOneWidget,
    );
    expect(find.byType(ProductCard), findsNWidgets(3));
    for (final name in ['منتج متجر 51', 'منتج متجر 52', 'منتج متجر 61']) {
      expect(
        find.textContaining(name, findRichText: true),
        findsOneWidget,
        reason: name,
      );
    }
    // Newest follow first, mixed round-robin: 51, 61, 52.
    double y(String name) =>
        tester.getTopLeft(find.textContaining(name, findRichText: true)).dy;
    double x(String name) =>
        tester.getTopLeft(find.textContaining(name, findRichText: true)).dx;
    expect(y('منتج متجر 51'), moreOrLessEquals(y('منتج متجر 61'), epsilon: 1));
    expect(x('منتج متجر 51'), greaterThan(x('منتج متجر 61')));
    expect(y('منتج متجر 52'), greaterThan(y('منتج متجر 51')));

    await tester.tap(find.byKey(const ValueKey('stores-mode-stores')));
    await tester.pumpAndSettle();
    expect(find.byType(FollowedStoreRow), findsNWidgets(3));
  });

  testWidgets('stores products: empty state when stores have none', (
    tester,
  ) async {
    await _pump(
      tester,
      await _prefs({
        'doory.mock.followed-stores.v1': ['42'],
      }),
      location: '/favorites?tab=stores',
    );
    await tester.tap(find.byKey(const ValueKey('stores-mode-products')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('fav-store-products-empty')),
      findsOneWidget,
    );
  });

  testWidgets('row: purchased-by directly under the name, above the rating', (
    tester,
  ) async {
    await _pump(tester, await _prefs(_favPrefs([_fav(1, brand: 'نستله')])));
    Finder inRow(String key) => find.descendant(
      of: find.byKey(const ValueKey('fav-row-1')),
      matching: find.byKey(ValueKey(key)),
    );
    final title = tester.getRect(inRow('fav-row-title'));
    final line = tester.getRect(inRow('fav-row-purchased-by'));
    final rating = tester.getRect(inRow('fav-row-photo-reviews'));
    expect(line.top, greaterThanOrEqualTo(title.bottom - 0.5));
    expect(line.top - title.bottom, lessThan(4));
    expect(rating.top, greaterThanOrEqualTo(line.bottom - 0.5));
  });

  testWidgets('«مقترحات لك»: purchased-by directly under the title', (
    tester,
  ) async {
    await _pump(
      tester,
      await _prefs(_favPrefs([_fav(1)])),
      transport: _transport(products: [_card(31), _card(32)]),
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('card-purchased-by')).first,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    final title = tester.getRect(
      find.textContaining('منتج مقترح 31', findRichText: true),
    );
    final card = find.ancestor(
      of: find.textContaining('منتج مقترح 31', findRichText: true),
      matching: find.byType(ProductCard),
    );
    final line = tester.getRect(
      find.descendant(
        of: card,
        matching: find.byKey(const ValueKey('card-purchased-by')),
      ),
    );
    expect(line.top, greaterThanOrEqualTo(title.bottom - 0.5));
    expect(line.top - title.bottom, lessThan(4));
  });

  testWidgets('favorite rows stay static even with several photos', (
    tester,
  ) async {
    final saved = {
      ..._fav(1),
      'photos': [
        'https://example.test/storage/products/1/a.webp',
        'https://example.test/storage/products/1/b.webp',
      ],
    };
    await _pump(tester, await _prefs(_favPrefs([saved, _fav(2), _fav(3)])));
    // Product 2's detail has three photos and product 1 was saved with two,
    // yet the rows keep one static photo.
    expect(find.byKey(const ValueKey('fav-row-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('fav-row-2')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(FavoriteRowCard),
        matching: find.byKey(const ValueKey('card-gallery')),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(FavoriteRowCard),
        matching: find.byType(PageView),
      ),
      findsNothing,
    );

    // The static photo still opens the product.
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('fav-row-2')),
        matching: find.byType(CardImageCarousel),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ProductScreen), findsOneWidget);
    expect(
      GoRouterState.of(tester.element(find.byType(ProductScreen))).uri.path,
      '/favorites/p/2-item',
    );
  });

  testWidgets(
    '«مقترحات لك» card swipes with a cached gallery, no new requests',
    (tester) async {
      final transport = _transport(products: [_card(31), _card(32)]);
      await _pump(
        tester,
        await _prefs({
          ..._favPrefs([_fav(1)]),
          BrowsingHistory.storageKey: jsonEncode([
            {
              ..._card(31),
              'photo': 'https://example.test/storage/products/31/a.webp',
              'photos': [
                'https://example.test/storage/products/31/a.webp',
                'https://example.test/storage/products/31/b.webp',
                'https://example.test/storage/products/31/c.webp',
              ],
              'viewed_at': '2026-11-28T09:00:00.000',
            },
          ]),
        }),
        transport: transport,
      );
      Finder cardOf(int id) =>
          find.byWidgetPredicate((w) => w is ProductCard && w.product.id == id);
      await tester.scrollUntilVisible(
        cardOf(31),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      Finder galleryOf(int id) => find.descendant(
        of: cardOf(id),
        matching: find.byKey(const ValueKey('card-gallery')),
      );
      // 31 has three photos from the browsing history; 32 has none cached.
      expect(galleryOf(31), findsOneWidget);
      expect(galleryOf(32), findsNothing);
      Finder active(int page) => find.descendant(
        of: cardOf(31),
        matching: find.byKey(ValueKey('card-gallery-active-$page')),
      );
      expect(active(0), findsOneWidget);
      await tester.drag(galleryOf(31), const Offset(150, 0));
      await tester.pumpAndSettle();
      expect(active(1), findsOneWidget);
      // Nothing was fetched per card.
      expect(transport.calls, isNot(contains('/products/31')));
      expect(transport.calls, isNot(contains('/products/32')));
    },
  );

  test('cachedGalleryProvider: favorites, then a loaded detail only', () async {
    SharedPreferences.setMockInitialValues(
      _favPrefs([
        {
          ..._fav(7),
          'photos': [
            'https://example.test/storage/products/7/a.webp',
            'https://example.test/storage/products/7/b.webp',
          ],
        },
      ]),
    );
    final prefs = await SharedPreferences.getInstance();
    final transport = _transport();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiTransportProvider.overrideWith((ref) => transport),
        appConfigProvider.overrideWithValue(_config),
        _sampleSession,
      ],
    );
    addTearDown(container.dispose);

    expect(container.read(cachedGalleryProvider(7)), hasLength(2));
    // No detail loaded for 5: empty, and no request is made.
    expect(container.read(cachedGalleryProvider(5)), isEmpty);
    expect(transport.calls, isNot(contains('/products/5')));

    // Once the product page has loaded 2, its three photos are used.
    final sub = container.listen(productProvider(2), (_, _) {});
    addTearDown(sub.close);
    await container.read(productProvider(2).future);
    expect(container.read(cachedGalleryProvider(2)), hasLength(3));
  });
}
