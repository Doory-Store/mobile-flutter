import 'dart:convert';

import 'package:doory_mobile/app/app.dart';
import 'package:doory_mobile/app/router.dart';
import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/l10n/card_strings.dart';
import 'package:doory_mobile/core/l10n/favorites_strings.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/theme/doory_colors.dart';
import 'package:doory_mobile/core/widgets/product_card.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/models/commerce_models.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/auth/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_transport.dart';

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

class _SampleSignedIn extends SessionController {
  @override
  SessionState build() => SessionState(
    user: BuyerUser(id: 1, phone: '', name: 'تجربة'),
    status: AuthStatus.signedIn,
  );
}

final _sampleSession = sessionProvider.overrideWith(_SampleSignedIn.new);

/// Live prices returned by GET /products/{id} (defaults to the snapshot).
final _livePrices = <int, int>{};

Map<String, dynamic> _detail(int id) => {
  'id': id,
  'slug': '$id-item',
  'name': 'منتج $id',
  'store': {'id': 3, 'name': 'بقالية أبو سليم', 'slug': 'abu-saleem'},
  'category': {'id': 12, 'name': 'زيوت وسمون', 'slug': 'grocery-oil'},
  'photos': ['https://example.test/storage/products/$id/card.webp'],
  'options': [
    {'id': 1, 'label': '250 مل', 'available': true},
  ],
  'price_syp': _livePrices[id] ?? 8000,
  'can_purchase': true,
  'available': true,
  'average_rating': 4.0,
  'reviews_count': 270,
  'share': {'url': 'https://example.test/ar/p/$id-item'},
};

/// Products the sample «مقترحات لك» grid used to read from GET /products.
Map<String, dynamic> _suggested(int id) => {
  'id': id,
  'slug': '$id-item',
  'name': 'منتج مقترح $id',
  'store_name': 'فرن الياسمين',
  'store_slug': 'furn-al-yasmin',
  'available': true,
  'price_syp': 6000,
  'can_purchase': true,
};

FakeTransport _transport() => FakeTransport((path, query) async {
  if (path == '/home') return {'featured': [], 'latest': []};
  if (path == '/categories') return [];
  if (path == '/meta/status') return {'maintenance_active': false};
  if (path == '/products') {
    return {
      'data': [_suggested(31), _suggested(32)],
      'meta': {'page': 1, 'per_page': 10, 'total': 2, 'last_page': 1},
    };
  }
  final product = RegExp(r'^/products/(\d+)$').firstMatch(path);
  if (product != null) return _detail(int.parse(product.group(1)!));
  throw const ApiException(ApiFailureKind.notFound, 'no');
});

Map<String, Object?> _fav(
  int id, {
  String? brand,
  int? price = 8000,
  int? favoritedPrice,
  int? compareAt,
  int? discount,
}) => {
  'id': id,
  'slug': '$id-item',
  'name': 'منتج $id',
  'store_name': 'بقالية أبو سليم',
  'store_slug': 'abu-saleem',
  'available': true,
  'price_syp': price,
  'can_purchase': true,
  'average_rating': 4.0,
  'reviews_count': 270,
  'brand_name': brand,
  'compare_at_syp': compareAt,
  'discount_percent': discount,
  'favorited_price_syp': favoritedPrice ?? price,
  'favorited_at': '2026-11-28T10:00:00.000',
  'category_id': 12,
  'category_name': 'زيوت وسمون',
  'share_url': 'https://example.test/ar/p/$id-item',
};

Future<void> _pump(
  WidgetTester tester, {
  List<Map<String, Object?>> favorites = const [],
  bool guest = false,
}) async {
  SharedPreferences.setMockInitialValues({
    if (favorites.isNotEmpty)
      FavoriteEntriesController.storageKey: jsonEncode(favorites),
  });
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiTransportProvider.overrideWith((ref) => _transport()),
        appConfigProvider.overrideWithValue(_config),
        if (!guest) _sampleSession,
      ],
      child: const DooryApp(),
    ),
  );
  await tester.pumpAndSettle();
  ProviderScope.containerOf(tester.element(find.byType(DooryApp)))
      .read(routerProvider)
      .go('/favorites');
  await tester.pumpAndSettle();
}

Finder _row(int id) => find.byKey(ValueKey('fav-row-$id'));

Finder _inRow(int id, String key) =>
    find.descendant(of: _row(id), matching: find.byKey(ValueKey(key)));

/// No red sample text anywhere on screen.
void _expectNoSamples(WidgetTester tester) {
  expect(find.text(FavoritesStrings.forYou), findsNothing);
  expect(find.byKey(const ValueKey('fav-for-you')), findsNothing);
  expect(find.byKey(const ValueKey('fav-for-you-unsupported')), findsNothing);
  expect(find.byKey(const ValueKey('fav-for-you-view-all')), findsNothing);
  expect(find.text(CardStrings.purchasedBy(20)), findsNothing);
  expect(find.text(CardStrings.netDiscountPlaceholder), findsNothing);
  expect(find.textContaining('خصم صاف'), findsNothing);
  expect(find.textContaining('اشترى'), findsNothing);
  expect(find.byKey(const ValueKey('card-purchased-by')), findsNothing);
  for (final key in ['fav-row-purchased-by', 'fav-row-net-discount']) {
    expect(find.byKey(ValueKey(key)), findsNothing, reason: key);
  }
  // MD-48: the photo-reviews camera (fav-row-photo-reviews) was put back at
  // Muaz's request, so it is no longer asserted absent (see
  // favorites_md48_test.dart).
}

void main() {
  setUp(_livePrices.clear);

  testWidgets('MD-47 guest page: login card only, no «مقترحات لك»', (
    tester,
  ) async {
    await _pump(tester, guest: true);
    expect(find.byKey(const ValueKey('fav-guest-card')), findsOneWidget);
    expect(find.text(FavoritesStrings.login), findsOneWidget);
    _expectNoSamples(tester);
    expect(find.byType(ProductCard), findsNothing);
    expect(find.textContaining('منتج مقترح', findRichText: true), findsNothing);
  });

  testWidgets('MD-47 favorites tab: no «مقترحات لك» at the end', (
    tester,
  ) async {
    await _pump(tester, favorites: [_fav(1), _fav(2)]);
    _expectNoSamples(tester);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
    await tester.pumpAndSettle();
    _expectNoSamples(tester);
    expect(find.byType(ProductCard), findsNothing);
    expect(find.textContaining('منتج مقترح', findRichText: true), findsNothing);
  });

  testWidgets('MD-47 row: samples gone, supported details kept', (
    tester,
  ) async {
    _livePrices[1] = 42000;
    await _pump(
      tester,
      favorites: [
        _fav(1, price: 50000),
        _fav(2, brand: 'نستله', price: 8000, compareAt: 10000, discount: 20),
      ],
    );
    _expectNoSamples(tester);

    // Row 2: brand, name, rating + review count, price, struck price,
    // normal discount badge, quantity, add to cart, 3-dot menu.
    expect(_inRow(2, 'fav-row-seller'), findsOneWidget);
    expect(find.text('نستله'), findsOneWidget);
    expect(_inRow(2, 'fav-row-title'), findsOneWidget);
    expect(
      find.descendant(of: _row(2), matching: find.text('4.0')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: _row(2),
        matching: find.text(CardStrings.reviewCount(270)),
      ),
      findsOneWidget,
    );
    expect(_inRow(2, 'fav-row-price'), findsOneWidget);
    expect(_inRow(2, 'fav-row-struck'), findsOneWidget);
    expect(_inRow(2, 'fav-row-discount'), findsOneWidget);
    expect(
      find.descendant(
        of: _row(2),
        matching: find.text(CardStrings.discountBadge(20)),
      ),
      findsOneWidget,
    );
    expect(_inRow(2, 'fav-row-quantity'), findsOneWidget);
    expect(_inRow(2, 'fav-row-add'), findsOneWidget);
    expect(find.text(FavoritesStrings.addToCart), findsWidgets);
    expect(_inRow(2, 'fav-row-more'), findsOneWidget);

    // Row 1: the «منخفض من» strip (saved 50000, live 42000).
    expect(_inRow(1, 'fav-row-drop-strip'), findsOneWidget);
    expect(find.text(FavoritesStrings.droppedFrom), findsOneWidget);
  });

  testWidgets('MD-47 row spacing: even 4 dp gaps, height follows content', (
    tester,
  ) async {
    await _pump(
      tester,
      favorites: [_fav(2, brand: 'نستله', compareAt: 10000, discount: 20)],
    );
    final title = tester.getRect(_inRow(2, 'fav-row-title'));
    final rating = tester.getRect(
      find.descendant(of: _row(2), matching: find.text('4.0')),
    );
    final price = tester.getRect(_inRow(2, 'fav-row-price'));
    final add = tester.getRect(_inRow(2, 'fav-row-add'));
    expect(rating.top - title.bottom, moreOrLessEquals(4, epsilon: 0.5));
    expect(price.top - rating.bottom, moreOrLessEquals(4, epsilon: 0.5));

    // The card is as tall as the 179 dp photo plus 8 dp padding each side;
    // nothing is reserved for the removed lines.
    final card = tester.getRect(_row(2));
    final image = tester.getRect(_inRow(2, 'fav-row-image'));
    expect(image.height, 179);
    expect(card.height, moreOrLessEquals(179 + 16, epsilon: 0.5));
    // Controls stay at the bottom, level with the photo's bottom.
    expect(add.bottom, moreOrLessEquals(image.bottom, epsilon: 0.5));
    // No red sample colour left inside the row.
    final reds = tester
        .widgetList<Text>(
          find.descendant(of: _row(2), matching: find.byType(Text)),
        )
        .where((t) => t.style?.color == DooryColors.backendMissing);
    expect(reds, isEmpty);
  });
}
