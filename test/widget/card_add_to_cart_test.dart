// MD-23: the opt-in Trendyol «إضافة إلى السلة» on listing cards.
import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/l10n/card_strings.dart';
import 'package:doory_mobile/core/l10n/pdp_strings.dart';
import 'package:doory_mobile/core/network/auth_token.dart';
import 'package:doory_mobile/core/theme/doory_colors.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/core/widgets/product_card.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/models/catalog_models.dart';
import 'package:doory_mobile/data/repositories/commerce/commerce_providers.dart';
import 'package:doory_mobile/data/repositories/commerce/mock_repositories.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/cart/cart_controller.dart';
import 'package:doory_mobile/features/cart/cart_screen.dart';
import 'package:doory_mobile/features/listing/catalog_widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_transport.dart';

const _live = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

ProductCardModel _card(int id, {bool available = true, bool sample = false}) =>
    ProductCardModel(
      id: id,
      slug: '$id-item',
      name: 'منتج $id',
      storeName: 'متجر',
      storeSlug: 'store',
      priceSyp: 10000,
      available: available,
      sample: sample,
    );

/// `GET /products/{id}`: 1 has one option, 2 has two (size), 4 has none
/// in stock.
Map<String, dynamic> _detail(int id) => {
  'id': id,
  'slug': '$id-item',
  'name': 'منتج $id',
  'store': {'id': 3, 'name': 'متجر', 'slug': 'store'},
  'photos': <String>[],
  'price_syp': 10000,
  'options': switch (id) {
    2 => [
      {'id': 21, 'label': 'S', 'available': true},
      {'id': 22, 'label': 'M', 'available': true},
    ],
    4 => [
      {'id': 41, 'label': 'قطعة', 'available': false},
    ],
    _ => [
      {'id': id * 10, 'label': 'قطعة', 'available': true},
    ],
  },
};

class _Harness {
  _Harness(this.container, this.reads);

  final ProviderContainer container;
  final FakeTransport reads;
}

Future<_Harness> _pumpGrid(
  WidgetTester tester,
  List<ProductCardModel> items, {
  bool showAddToCart = true,
  bool fail = false,
}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  mockLatency = Duration.zero;
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final reads = FakeTransport((path, query) async {
    if (fail) throw Exception('offline');
    final id = int.parse(path.split('/').last);
    return _detail(id);
  });
  final router = GoRouter(
    initialLocation: '/grid',
    routes: [
      GoRoute(
        path: '/grid',
        builder: (_, _) => Scaffold(
          body: CustomScrollView(
            slivers: [
              ProductGridSliver(items: items, showAddToCart: showAddToCart),
            ],
          ),
        ),
      ),
      GoRoute(
        path: '/cart',
        builder: (_, _) => const Scaffold(body: Text('cart page')),
      ),
      GoRoute(
        path: '/p/:ref',
        builder: (_, _) => const Scaffold(body: Text('product page')),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appConfigProvider.overrideWithValue(_live),
        sharedPreferencesProvider.overrideWithValue(prefs),
        tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
        apiTransportProvider.overrideWithValue(reads),
        cartRepositoryProvider.overrideWithValue(
          MockCartRepository(prefs, simulateLatency: false),
        ),
      ],
      child: MaterialApp.router(
        theme: dooryTheme(),
        routerConfig: router,
        builder: (context, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
    ),
  );
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(
    tester.element(find.byType(CustomScrollView)),
  );
  return _Harness(container, reads);
}

Finder _button(int id) => find.byKey(ValueKey('card-add-to-cart-$id'));

void main() {
  testWidgets('the button shows only where the flag is on', (tester) async {
    await _pumpGrid(tester, [_card(1), _card(2)], showAddToCart: false);
    expect(find.text(CardStrings.addToCart), findsNothing);
    expect(_button(1), findsNothing);

    await _pumpGrid(tester, [_card(1), _card(2)]);
    expect(find.text(CardStrings.addToCart), findsNWidgets(2));
    // Both cards in the row keep the same height.
    final cards = find.byType(ProductCard);
    expect(tester.getSize(cards.at(0)), tester.getSize(cards.at(1)));
    // The button block sits under the price, inside the card.
    final card = tester.getRect(cards.at(0));
    final button = tester.getRect(_button(1));
    expect(button.height, 32);
    expect(card.bottom - button.bottom, 6);
  });

  testWidgets('one option: added straight away, «في السلة», snackbar', (
    tester,
  ) async {
    final app = await _pumpGrid(tester, [_card(1)]);
    await tester.tap(_button(1));
    await tester.pump();
    await tester.pump();
    expect(app.reads.calls, ['/products/1']);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(CardStrings.inCart), findsOneWidget);
    expect(find.text(CardStrings.addedToCart), findsOneWidget);
    expect(find.text(CardStrings.goToCart), findsOneWidget);
    final lines = app.container.read(cartProvider).snapshot.lines;
    expect(lines.length, 1);
    expect(lines.single.productId, 1);
    expect(lines.single.quantity, 1);
    expect(lines.single.productOptionId, 10);
    // No product page was opened.
    expect(find.text('product page'), findsNothing);

    await tester.pump(const Duration(seconds: 2));
    expect(find.text(CardStrings.addToCart), findsOneWidget);
    await tester.tap(find.text(CardStrings.goToCart));
    await tester.pumpAndSettle();
    expect(find.text('cart page'), findsOneWidget);
  });

  testWidgets('several options: the option sheet picks one first', (
    tester,
  ) async {
    final app = await _pumpGrid(tester, [_card(2)]);
    await tester.tap(_button(2));
    await tester.pumpAndSettle();
    expect(find.text(PdpStrings.optionsTitle), findsOneWidget);
    expect(app.container.read(cartProvider).snapshot.lines, isEmpty);
    await tester.tap(find.text('M'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text(PdpStrings.addToCart),
      ),
    );
    await tester.pumpAndSettle();
    final lines = app.container.read(cartProvider).snapshot.lines;
    expect(lines.single.productOptionId, 22);
    expect(find.text(CardStrings.addedToCart), findsOneWidget);
    expect(find.text('product page'), findsNothing);
  });

  testWidgets('out of stock: disabled «غير متوفر»; a sold-out option too', (
    tester,
  ) async {
    final app = await _pumpGrid(tester, [_card(3, available: false), _card(4)]);
    expect(find.text(CardStrings.outOfStock), findsOneWidget);
    final button = tester.widget<OutlinedButton>(_button(3));
    expect(button.onPressed, isNull);
    await tester.tap(_button(3), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(app.reads.calls, isEmpty);
    expect(find.text('product page'), findsNothing);

    // Listed as available, but no option is in stock.
    await tester.tap(_button(4));
    await tester.pumpAndSettle();
    expect(find.text(CardStrings.outOfStock), findsNWidgets(2));
    expect(app.container.read(cartProvider).snapshot.lines, isEmpty);
  });

  testWidgets('a failed read shows the Trendyol error', (tester) async {
    final app = await _pumpGrid(tester, [_card(1)], fail: true);
    await tester.tap(_button(1));
    await tester.pumpAndSettle();
    expect(find.text(CardStrings.addToCartFailed), findsOneWidget);
    expect(find.text(CardStrings.addToCart), findsOneWidget);
    expect(app.container.read(cartProvider).snapshot.lines, isEmpty);
  });

  testWidgets('the card body still opens the product; the button does not', (
    tester,
  ) async {
    await _pumpGrid(tester, [_card(1)]);
    // The text block just above the button is the card's tap area.
    final button = tester.getRect(_button(1));
    await tester.tapAt(Offset(button.center.dx, button.top - 20));
    await tester.pumpAndSettle();
    expect(find.text('product page'), findsOneWidget);
  });

  testWidgets('a demo product has no real option id: red «غير مدعوم»', (
    tester,
  ) async {
    final app = await _pumpGrid(tester, [_card(7, sample: true)]);
    await tester.tap(_button(7));
    await tester.pumpAndSettle();
    expect(app.reads.calls, isEmpty);
    expect(find.byKey(const ValueKey('card-cart-unsupported')), findsOneWidget);
    expect(app.container.read(cartProvider).snapshot.lines, isEmpty);
  });

  testWidgets('cart «مقترحات لك» (red sample): no option id → «غير مدعوم»', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    mockLatency = Duration.zero;
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    // The sample list comes from GET /products; product 5 has no options.
    final reads = FakeTransport((path, query) async {
      if (path == '/products') {
        return {
          'data': [
            {
              'id': 5,
              'slug': '5-item',
              'name': 'منتج 5',
              'photo': null,
              'store_name': 'متجر',
              'store_slug': 'store',
              'available': true,
              'can_purchase': true,
              'price_syp': 9000,
            },
          ],
          'meta': {
            'current_page': 1,
            'per_page': 10,
            'total': 1,
            'last_page': 1,
          },
        };
      }
      if (path == '/products/5') {
        return {..._detail(5), 'options': <Object>[]};
      }
      return <String, Object>{};
    });
    final router = GoRouter(
      initialLocation: '/cart',
      routes: [
        GoRoute(path: '/cart', builder: (_, _) => const CartScreen()),
        GoRoute(
          path: '/cart/p/:ref',
          builder: (_, _) => const Scaffold(body: Text('product page')),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appConfigProvider.overrideWithValue(_live),
          sharedPreferencesProvider.overrideWithValue(prefs),
          tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
          apiTransportProvider.overrideWithValue(reads),
          cartRepositoryProvider.overrideWithValue(
            MockCartRepository(prefs, simulateLatency: false),
          ),
        ],
        child: MaterialApp.router(
          theme: dooryTheme(),
          routerConfig: router,
          builder: (context, child) =>
              Directionality(textDirection: TextDirection.rtl, child: child!),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Empty cart: «مقترحات لك» is still shown, with the button.
    final button = _button(5);
    for (var i = 0; i < 10 && button.evaluate().isEmpty; i++) {
      await tester.drag(
        find.byType(CustomScrollView).first,
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
    }
    expect(button, findsOneWidget);
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    final note = find.byKey(const ValueKey('card-cart-unsupported'));
    expect(note, findsOneWidget);
    expect(
      tester.widget<SnackBar>(note).backgroundColor,
      DooryColors.backendMissing,
    );
    expect(find.text(CardStrings.addToCartUnsupported), findsOneWidget);
    expect(find.text('product page'), findsNothing);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CartScreen)),
    );
    expect(container.read(cartProvider).snapshot.lines, isEmpty);
  });
}
