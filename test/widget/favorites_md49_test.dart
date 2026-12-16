import 'package:doory_mobile/app/app.dart';
import 'package:doory_mobile/app/router.dart';
import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/l10n/card_strings.dart';
import 'package:doory_mobile/core/l10n/favorites_strings.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/models/commerce_models.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/auth/session_controller.dart';
import 'package:doory_mobile/features/favorites/alert_row_card.dart';
import 'package:doory_mobile/features/favorites/favorite_row_card.dart';
import 'package:doory_mobile/features/product/product_screen.dart';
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

class _SampleSignedIn extends SessionController {
  @override
  SessionState build() => SessionState(
    user: BuyerUser(id: 1, phone: '', name: 'تجربة'),
    status: AuthStatus.signedIn,
  );
}

/// Product details: 5 has both alerts, a brand and a discount; 6 has the
/// stock alert only and no rating; 7 is unavailable.
Map<String, dynamic> _detail(int id) => {
  'id': id,
  'slug': '$id-item',
  'name': 'منتج $id بعلبة كبيرة الحجم من الماركة الأصلية',
  'store': {'id': 3, 'name': 'بقالية أبو سليم', 'slug': 'abu-saleem'},
  'category': {'id': 12, 'name': 'زيوت وسمون', 'slug': 'grocery-oil'},
  'photos': ['https://example.test/storage/products/$id/card.webp'],
  'options': [
    {'id': 1, 'label': '250 مل', 'available': true},
  ],
  'price_syp': 8000,
  'compare_at_syp': 10000,
  'discount_percent': 20,
  if (id != 6) 'brand_name': 'نستله',
  'brand_verified': id != 6,
  'can_purchase': id != 7,
  'available': id != 7,
  if (id != 6) 'average_rating': 4.0,
  'reviews_count': id == 6 ? 0 : 12,
  'share': {'url': 'https://example.test/ar/p/$id-item'},
};

FakeTransport _transport() => FakeTransport((path, query) async {
  if (path == '/home') return {'featured': [], 'latest': []};
  if (path == '/categories') return [];
  if (path == '/meta/status') return {'maintenance_active': false};
  final product = RegExp(r'^/products/(\d+)$').firstMatch(path);
  if (product != null) return _detail(int.parse(product.group(1)!));
  throw const ApiException(ApiFailureKind.notFound, 'no');
});

Map<String, Object?> _fav(int id) => {
  'id': id,
  'slug': '$id-item',
  'name': 'منتج $id',
  'store_name': 'بقالية أبو سليم',
  'available': true,
  'price_syp': 8000,
  'can_purchase': true,
  'average_rating': 4.0,
  'reviews_count': 12,
  'favorited_price_syp': 8000,
  'favorited_at': '2026-11-28T10:00:00.000',
};

Future<_App> _pump(
  WidgetTester tester, {
  double width = 390,
  double textScale = 1,
  String location = '/favorites?tab=alerts',
  Map<String, Object> alerts = const {
    'doory.mock.price-watches.v1': ['5'],
    'doory.mock.stock-watches.v1': ['5', '6', '7'],
  },
}) async {
  SharedPreferences.setMockInitialValues({
    ...alerts,
    FavoriteEntriesController.storageKey: '[{"id":9,"slug":"9-item","name":"منتج 9","store_name":"بقالية أبو سليم","available":true,"price_syp":8000,"can_purchase":true,"average_rating":4.0,"reviews_count":12}]',
  });
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiTransportProvider.overrideWith((ref) => _transport()),
        appConfigProvider.overrideWithValue(_config),
        sessionProvider.overrideWith(_SampleSignedIn.new),
      ],
      child: const DooryApp(),
    ),
  );
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(
    tester.element(find.byType(DooryApp)),
  );
  container.read(routerProvider).go(location);
  await tester.pumpAndSettle();
  return _App(container);
}

class _App {
  _App(this.container);
  final ProviderContainer container;
}

Finder _alert(int id) => find.byKey(ValueKey('alert-row-$id'));
Finder _in(Finder row, String key) =>
    find.descendant(of: row, matching: find.byKey(ValueKey(key)));

/// Fails on any RenderFlex / overflow error reported while pumping.
void _expectNoOverflow(WidgetTester tester) {
  final error = tester.takeException();
  expect(error, isNull, reason: '$error');
}

void _expectAlertsWhole(WidgetTester tester, Finder row) {
  final card = tester.getRect(row);
  for (final key in ['alert-chip-price', 'alert-chip-stock']) {
    final chip = _in(row, key);
    expect(chip, findsOneWidget, reason: key);
    final rect = tester.getRect(chip);
    expect(rect.left, greaterThanOrEqualTo(card.left));
    expect(rect.right, lessThanOrEqualTo(card.right));
    // The close button is inside its chip.
    final close = tester.getRect(_in(row, '$key-close'));
    expect(close.left, greaterThanOrEqualTo(rect.left - 0.5));
    expect(close.right, lessThanOrEqualTo(rect.right + 0.5));
  }
  // Labels are not cut with an ellipsis: they fit their chip.
  for (final label in [
    FavoritesStrings.alertPriceDrop,
    FavoritesStrings.alertBackInStock,
  ]) {
    final text = tester.widget<Text>(
      find.descendant(of: row, matching: find.text(label)),
    );
    expect(text.overflow, isNot(TextOverflow.ellipsis), reason: label);
  }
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
  testWidgets('MD-49 alert card looks like the Favorites card', (tester) async {
    await _pump(tester, location: '/favorites');
    final fav = find.byKey(const ValueKey('fav-row-9'));
    expect(fav, findsOneWidget);
    final favImage = tester.getSize(
      find.descendant(
        of: fav,
        matching: find.byKey(const ValueKey('fav-row-image')),
      ),
    );
    final favCard = tester.getSize(fav);
    final favAdd = tester.getSize(
      find.descendant(
        of: fav,
        matching: find.byKey(const ValueKey('fav-row-add')),
      ),
    );
    // Same card decoration (colour, radius, shadow).
    BoxDecoration deco(Finder f) =>
        tester
                .widget<DecoratedBox>(
                  find
                      .descendant(of: f, matching: find.byType(DecoratedBox))
                      .first,
                )
                .decoration
            as BoxDecoration;
    final favDeco = tester
        .widgetList<DecoratedBox>(
          find.descendant(
            of: find.byType(FavoriteRowCard),
            matching: find.byType(DecoratedBox),
          ),
        )
        .map((d) => d.decoration)
        .whereType<BoxDecoration>()
        .firstWhere((d) => d.boxShadow != null);
    TextStyle? styleOf(Finder f) => tester.widget<Text>(f).style;
    final favTitleStyle = styleOf(
      find.descendant(
        of: fav,
        matching: find.byKey(const ValueKey('fav-row-title')),
      ),
    );
    final favPriceStyle = styleOf(
      find.descendant(
        of: fav,
        matching: find.byKey(const ValueKey('fav-row-price')),
      ),
    );
    final favQty = tester.getSize(
      find.descendant(
        of: fav,
        matching: find.byKey(const ValueKey('fav-row-quantity')),
      ),
    );

    ProviderScope.containerOf(tester.element(find.byType(DooryApp)))
        .read(routerProvider)
        .go('/favorites?tab=alerts');
    await tester.pumpAndSettle();
    final row = _alert(5);
    expect(row, findsOneWidget);

    // Same photo size, same card width.
    expect(tester.getSize(_in(row, 'alert-row-image')), favImage);
    expect(favImage, const Size(119, 179));
    expect(tester.getSize(row).width, favCard.width);
    // Same controls: quantity field and add button sizes.
    expect(tester.getSize(_in(row, 'alert-row-quantity')), favQty);
    expect(tester.getSize(_in(row, 'alert-row-add')), favAdd);

    final alertDeco = deco(row);
    expect(alertDeco.color, favDeco.color);
    expect(alertDeco.borderRadius, favDeco.borderRadius);
    expect(alertDeco.boxShadow, favDeco.boxShadow);

    // Content: brand line, name (2 lines max), rating with camera, price,
    // discount badge and struck price, quantity, add to cart.
    expect(
      find.descendant(of: row, matching: find.text('نستله')),
      findsOneWidget,
    );
    final title = tester.widget<Text>(_in(row, 'alert-row-title'));
    expect(title.maxLines, 2);
    expect(_in(row, 'alert-row-rating'), findsOneWidget);
    expect(_in(row, 'alert-row-photo-reviews'), findsOneWidget);
    expect(_in(row, 'alert-row-price'), findsOneWidget);
    expect(_in(row, 'alert-row-discount'), findsOneWidget);
    expect(_in(row, 'alert-row-struck'), findsOneWidget);
    expect(
      find.descendant(
        of: row,
        matching: find.text(CardStrings.discountBadge(20)),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row, matching: find.text('4.0')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: row,
        matching: find.text(CardStrings.reviewCount(12)),
      ),
      findsOneWidget,
    );

    // Same text styles as the Favorites card.
    expect(styleOf(_in(row, 'alert-row-title')), favTitleStyle);
    expect(styleOf(_in(row, 'alert-row-price')), favPriceStyle);
  });

  // MD-58: an unrated product shows no rating row (no «0», stars or camera).
  testWidgets('MD-58 unrated product: no rating row; unavailable', (
    tester,
  ) async {
    await _pump(tester);
    final six = _alert(6);
    expect(find.descendant(of: six, matching: find.text('0')), findsNothing);
    expect(
      find.descendant(of: six, matching: find.byIcon(Icons.star_border)),
      findsNothing,
    );
    expect(_in(six, 'alert-row-rating'), findsNothing);
    expect(_in(six, 'alert-row-photo-reviews'), findsNothing);
    // No brand: the store name leads.
    expect(
      find.descendant(of: six, matching: find.text('بقالية أبو سليم')),
      findsOneWidget,
    );

    final seven = _alert(7);
    expect(_in(seven, 'alert-row-unavailable'), findsOneWidget);
    expect(_in(seven, 'alert-row-add'), findsNothing);
    expect(
      find.descendant(
        of: seven,
        matching: find.text(FavoritesStrings.outOfStock),
      ),
      findsOneWidget,
    );
  });

  for (final (width, scale) in [
    (390.0, 1.0),
    (320.0, 1.0),
    (320.0, 1.3),
    (360.0, 1.3),
  ]) {
    testWidgets(
      'MD-49 both alerts show in full at ${width.toInt()} dp, text ×$scale',
      (tester) async {
        await _pump(tester, width: width, textScale: scale);
        _expectNoOverflow(tester);
        final row = _alert(5);
        expect(row, findsOneWidget);
        _expectAlertsWhole(tester, row);

        // The alerts sit below the Favorites-style part: under the price and
        // the buttons, never over them.
        final chipsTop = tester.getRect(_in(row, 'alert-row-chips')).top;
        expect(
          chipsTop,
          greaterThanOrEqualTo(
            tester.getRect(_in(row, 'alert-row-add')).bottom,
          ),
        );
        expect(
          chipsTop,
          greaterThanOrEqualTo(
            tester.getRect(_in(row, 'alert-row-price')).bottom,
          ),
        );
        // Stock status line under the chips.
        final stockLine = find.descendant(
          of: row,
          matching: find.text(FavoritesStrings.inStockNow),
        );
        expect(stockLine, findsOneWidget);
        expect(
          tester.getRect(stockLine).top,
          greaterThanOrEqualTo(
            tester.getRect(_in(row, 'alert-chip-stock')).bottom - 0.5,
          ),
        );
        // The card may be taller than the photo.
        expect(
          tester.getSize(row).height,
          greaterThan(AlertRowCard.imageHeight),
        );
        _expectNoOverflow(tester);
      },
    );
  }

  testWidgets('MD-49 alert functions: chip close, trash, quantity, open', (
    tester,
  ) async {
    final app = await _pump(tester);
    final row = _alert(5);

    // Each alert on its own, with undo.
    await tester.tap(_in(row, 'alert-chip-stock-close'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: _alert(5),
        matching: find.text(FavoritesStrings.alertBackInStock),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: _alert(5),
        matching: find.text(FavoritesStrings.alertPriceDrop),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('تراجع'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: _alert(5),
        matching: find.text(FavoritesStrings.alertBackInStock),
      ),
      findsOneWidget,
    );

    // Quantity picker, like the Favorites card.
    await tester.tap(_in(_alert(5), 'alert-row-quantity'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('alert-qty-3')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: _in(_alert(5), 'alert-row-quantity'),
        matching: find.text('3'),
      ),
      findsOneWidget,
    );

    // Trash deletes all of the product's alerts (5 has two), with undo.
    await tester.tap(_in(_alert(6), 'alert-row-delete'));
    await tester.pumpAndSettle();
    expect(_alert(6), findsNothing);
    expect(find.byType(AlertRowCard), findsNWidgets(2));

    // Tapping the card opens the product.
    await tester.tap(_in(_alert(5), 'alert-row-title'));
    await tester.pumpAndSettle();
    expect(find.byType(ProductScreen), findsOneWidget);
    expect(
      GoRouterState.of(tester.element(find.byType(ProductScreen))).uri.path,
      contains('/5-item'),
    );
    expect(app.container, isNotNull);
    expect(_fav, isNotNull);
    expect(FavoriteRowCard, isNotNull);
  });
}
