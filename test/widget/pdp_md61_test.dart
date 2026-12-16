import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/format/price_format.dart';
import 'package:doory_mobile/core/l10n/checkout_strings.dart';
import 'package:doory_mobile/core/l10n/doory_strings.dart';
import 'package:doory_mobile/core/l10n/pdp_strings.dart';
import 'package:doory_mobile/core/l10n/shop_strings.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/network/auth_token.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/data/demo/demo_data.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/repositories/commerce/commerce_contracts.dart';
import 'package:doory_mobile/data/repositories/commerce/commerce_providers.dart';
import 'package:doory_mobile/data/repositories/commerce/mock_repositories.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/cart/cart_controller.dart';
import 'package:doory_mobile/features/cart/cart_screen.dart';
import 'package:doory_mobile/features/cart/cart_selection.dart';
import 'package:doory_mobile/features/product/add_to_cart.dart';
import 'package:doory_mobile/features/product/pdp_sheets.dart';
import 'package:doory_mobile/features/product/pdp_widgets.dart';
import 'package:doory_mobile/features/product/product_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_transport.dart';

// MD-61, product page: 1 no category link, 2 «البائع» + store name, 3 no
// payment methods, 4 alert checkboxes, 5 description → reviews → features,
// 6 no description arrow, 7 «تمت الإضافة» sheet (design spec
// `_agent-tmp/specs/md61-add-to-cart-sheet.md`, §9 cases).

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

const _longDescription =
    'زيت زيتون بكر ممتاز من الساحل السوري، معصور على البارد ومناسب للسلطات '
    'والطبخ المنزلي الخفيف. يحفظ في مكان بارد بعيداً عن الشمس، ويُغلق جيداً '
    'بعد كل استعمال. العبوة زجاجية داكنة تحمي الزيت من الضوء وتحافظ على '
    'نكهته. مناسب أيضاً للمعجنات والمقبلات الشامية والزعتر.';

Map<String, dynamic> _product({
  List<Map<String, dynamic>> options = const [],
  String name = 'زيت زيتون 750 مل',
  String description = 'زيت زيتون للسلطات.',
}) => {
  'id': 7,
  'slug': '7-zayt',
  'name': name,
  'description': description,
  'store': {
    'id': 3,
    'name': 'بقالية أبو سليم',
    'slug': 'abu-saleem',
    'followers_count': 201,
  },
  'category': {'id': 12, 'name': 'زيوت وسمون', 'slug': 'grocery-oil'},
  'photos': <String>[],
  'options': options,
  'price_syp': 42000,
  'can_purchase': true,
  'available': true,
  'average_rating': 4.2,
  'reviews_count': 1,
  'buyer_attributes': [
    {'label': 'الحجم', 'value': '750 مل'},
  ],
};

const _threeOptions = [
  {'id': 1, 'label': 'S', 'available': true, 'price_syp': 10000},
  {'id': 2, 'label': 'M', 'available': true, 'price_syp': 20000},
  {'id': 3, 'label': 'L', 'available': true, 'price_syp': 30000},
];

FakeTransport _transport(Map<String, dynamic> product) =>
    FakeTransport((path, query) async {
      switch (path) {
        case '/products/7':
          return product;
        case '/products/7/reviews':
          return {
            'data': [
              {'id': 1, 'rating': 4, 'comment': 'جيد جداً'},
            ],
            'meta': {'page': 1, 'per_page': 50, 'total': 1, 'last_page': 1},
          };
        case '/payment-guide':
          return {
            'methods': [
              {'method': 'sham_cash', 'label_ar': 'شام كاش', 'steps_ar': []},
            ],
          };
      }
      throw const ApiException(ApiFailureKind.notFound, 'no');
    });

/// A cart whose adds always fail (server down).
class _FailingCart extends MockCartRepository {
  _FailingCart(super.prefs) : super(simulateLatency: false);

  @override
  Future<CartSnapshot> addLine(CartLineDraft draft) async =>
      throw Exception('offline');
}

class _App {
  _App(this.container, this.transport);
  final ProviderContainer container;
  final FakeTransport transport;
}

Future<_App> _pump(
  WidgetTester tester, {
  Map<String, dynamic>? product,
  Size size = const Size(390, 6000),
  double textScale = 1,
  bool failingCart = false,
  bool realCart = false,
  Widget? home,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  mockLatency = Duration.zero;
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final transport = _transport(product ?? _product());
  final router = GoRouter(
    initialLocation: '/p/7-zayt',
    routes: [
      GoRoute(
        path: '/p/:ref',
        builder: (_, state) =>
            home ?? ProductScreen(ref: state.pathParameters['ref']!),
      ),
      GoRoute(
        path: '/cart',
        builder: (_, _) => realCart
            ? const CartScreen()
            : const Scaffold(body: Text('cart page')),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appConfigProvider.overrideWithValue(_config),
        sharedPreferencesProvider.overrideWithValue(prefs),
        tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
        apiTransportProvider.overrideWithValue(transport),
        cartRepositoryProvider.overrideWithValue(
          failingCart
              ? _FailingCart(prefs)
              : MockCartRepository(prefs, simulateLatency: false),
        ),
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
  final container = ProviderScope.containerOf(
    tester.element(find.byType(Navigator).first),
  );
  return _App(container, transport);
}

Future<void> _tapAdd(WidgetTester tester) async {
  await tester.tap(find.text(PdpStrings.addToCart).first);
  await tester.pumpAndSettle();
}

Finder get _sheet => find.byKey(addedToCartSheetKey);

double _top(WidgetTester tester, String text) =>
    tester.getTopLeft(find.text(text).first).dy;

void main() {
  setUpAll(() async {
    final loader = FontLoader('Cairo');
    for (final a in ['Regular', 'SemiBold', 'Bold']) {
      loader.addFont(rootBundle.load('assets/fonts/Cairo-$a.ttf'));
    }
    await loader.load();
  });

  group('MD-61 page sections', () {
    testWidgets('1: no category label in the top section', (tester) async {
      await _pump(tester);
      expect(find.text('زيوت وسمون'), findsNothing);
    });

    testWidgets('2: «البائع» on the right of the store image, then the name', (
      tester,
    ) async {
      await _pump(tester);
      final label = find.byKey(const ValueKey('pdp-seller-label'));
      final avatar = find.byKey(const ValueKey('pdp-seller-avatar'));
      final name = find.byKey(const ValueKey('pdp-seller-name'));
      expect(tester.widget<Text>(label).data, PdpStrings.sellerTitle);
      expect(tester.widget<Text>(name).data, 'بقالية أبو سليم');
      // RTL: label (right) → image → store name (left), on one row.
      expect(
        tester.getCenter(label).dx,
        greaterThan(tester.getCenter(avatar).dx),
      );
      expect(
        tester.getCenter(avatar).dx,
        greaterThan(tester.getCenter(name).dx),
      );
      expect(
        (tester.getCenter(label).dy - tester.getCenter(avatar).dy).abs(),
        lessThan(12),
      );
    });

    testWidgets('3: no payment-methods section', (tester) async {
      final app = await _pump(tester);
      expect(find.text('شام كاش'), findsNothing);
      expect(app.transport.calls, isNot(contains('/payment-guide')));
    });

    testWidgets('4: alerts use checkboxes with the same toggle', (
      tester,
    ) async {
      await _pump(tester);
      expect(find.byType(Switch), findsNothing);
      final boxes = find.byType(Checkbox);
      expect(boxes, findsNWidgets(2));
      expect(tester.widget<Checkbox>(boxes.first).value, isFalse);
      await tester.tap(boxes.first);
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(boxes.first).value, isTrue);
      expect(find.text(ShopStrings.priceWatchOn), findsOneWidget);
      // The whole row still toggles too.
      await tester.tap(find.text(PdpStrings.backInStockAlert));
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(boxes.at(1)).value, isTrue);
    });

    // MD-62 changed the order to reviews → description → features.
    testWidgets('5: reviews, then description, both above the features', (
      tester,
    ) async {
      await _pump(tester);
      final description = _top(tester, PdpStrings.descriptionTitle);
      final reviews = _top(tester, PdpStrings.reviewsTitle);
      final features = _top(tester, PdpStrings.featuresTitle);
      expect(reviews, lessThan(description));
      expect(description, lessThan(features));
    });

    testWidgets('6: no arrow on the description; «عرض المزيد» stays', (
      tester,
    ) async {
      await _pump(
        tester,
        product: _product(description: _longDescription),
        size: const Size(390, 3000),
      );
      final section = find.byKey(const ValueKey('pdp-description'));
      expect(
        find.descendant(
          of: section,
          matching: find.byKey(const ValueKey('pdp-expand-arrow')),
        ),
        findsNothing,
      );
      final more = find.descendant(
        of: section,
        matching: find.text(PdpStrings.showMore),
      );
      expect(more, findsOneWidget);
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(find.text(PdpStrings.showLess), findsOneWidget);
      // The features row keeps its arrow.
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('pdp-features')),
          matching: find.byKey(const ValueKey('pdp-expand-arrow')),
        ),
        findsOneWidget,
      );
      expect(find.byType(PdpReadMore), findsOneWidget);
    });
  });

  group('MD-61 item 7: «تمت الإضافة» sheet (spec §9)', () {
    testWidgets('§9.1 no options: sheet without a chip, buttons in order', (
      tester,
    ) async {
      final app = await _pump(tester, size: const Size(390, 844));
      await _tapAdd(tester);
      expect(_sheet, findsOneWidget);
      expect(find.text(ShopStrings.addedToCart(1)), findsOneWidget);
      expect(find.byKey(addedToCartOptionKey), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      final sheet = find.byType(BottomSheet);
      expect(
        find.descendant(of: sheet, matching: find.text('بقالية أبو سليم')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheet, matching: find.text('زيت زيتون 750 مل')),
        findsOneWidget,
      );
      expect(
        tester.widget<Text>(find.byKey(addedToCartPriceKey)).data,
        formatSyp(42000),
      );
      // «الانتقال إلى السلة» (filled) above «متابعة التسوق» (outline).
      final go = find.byKey(addedToCartGoKey);
      final keep = find.byKey(addedToCartContinueKey);
      expect(
        find.descendant(of: go, matching: find.text(PdpStrings.goToCart)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: keep,
          matching: find.text(DooryStrings.continueShopping),
        ),
        findsOneWidget,
      );
      expect(tester.getTopLeft(go).dy, lessThan(tester.getTopLeft(keep).dy));
      expect(tester.getSize(go).height, 48);
      expect(tester.getSize(keep).height, 48);
      // «مجموع المنتجات (n)» from the cart summary.
      final summary = app.container.read(cartProvider).summary;
      expect(summary.itemCount, 1);
      final total = find.byKey(addedToCartTotalKey);
      expect(
        find.descendant(
          of: total,
          matching: find.text(CartStrings.itemsTotal(1)),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: total,
          matching: find.text(formatSyp(summary.itemsTotalSyp!)),
        ),
        findsOneWidget,
      );

      // «متابعة التسوق»: close, stay on the page, no toast.
      await tester.tap(keep);
      await tester.pumpAndSettle();
      expect(_sheet, findsNothing);
      expect(find.byType(ProductScreen), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('§9.1 three options: pick in the variant sheet, one sheet '
        'with the chip', (tester) async {
      await _pump(
        tester,
        product: _product(options: _threeOptions),
        size: const Size(390, 844),
      );
      await _tapAdd(tester);
      expect(find.text(PdpStrings.optionsTitle), findsOneWidget);
      await tester.tap(find.text('M').last);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text(PdpStrings.addToCart),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(_sheet, findsOneWidget);
      expect(find.text(PdpStrings.optionsTitle), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(addedToCartOptionKey),
          matching: find.text('M'),
        ),
        findsOneWidget,
      );
      expect(
        tester.widget<Text>(find.byKey(addedToCartPriceKey)).data,
        formatSyp(20000),
      );
    });

    testWidgets('§9.2 a failed add: the toast, no sheet', (tester) async {
      final app = await _pump(
        tester,
        size: const Size(390, 844),
        failingCart: true,
      );
      await _tapAdd(tester);
      expect(_sheet, findsNothing);
      expect(find.text(ShopStrings.cartAddFailed), findsOneWidget);
      expect(app.container.read(cartProvider).snapshot.lines, isEmpty);
    });

    testWidgets('§9.3 guest: the strip total matches the cart, and adding '
        'again updates it', (tester) async {
      final app = await _pump(tester, size: const Size(390, 844));
      await _tapAdd(tester);
      await tester.tap(find.byKey(addedToCartCloseKey));
      await tester.pumpAndSettle();
      expect(_sheet, findsNothing);
      await _tapAdd(tester);
      final summary = app.container.read(cartProvider).summary;
      expect(summary.itemCount, 2);
      expect(find.text(CartStrings.itemsTotal(2)), findsOneWidget);
      // MD-62: the line price (2 × 42,000) shows the same figure, so look
      // inside the strip.
      expect(
        find.descendant(
          of: find.byKey(addedToCartTotalKey),
          matching: find.text(formatSyp(summary.itemsTotalSyp!)),
        ),
        findsOneWidget,
      );
      expect(summary.itemsTotalSyp, 84000);
    });

    testWidgets('§9.4 back closes only the sheet; the page stays', (
      tester,
    ) async {
      await _pump(tester, size: const Size(390, 844));
      await _tapAdd(tester);
      expect(_sheet, findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_sheet, findsNothing);
      expect(find.byType(ProductScreen), findsOneWidget);
      expect(find.text('cart page'), findsNothing);
    });

    for (final width in const [360.0, 411.0]) {
      testWidgets('§9.5 ${width.toInt()} dp ×1.15: 3-line name and a '
          '40-char option fit', (tester) async {
        await _pump(
          tester,
          product: _product(
            name:
                'زيت زيتون بكر ممتاز معصور على البارد من الساحل السوري '
                'عبوة زجاجية داكنة كبيرة الحجم مناسبة للعائلة والمطبخ',
            options: [
              {
                'id': 9,
                'label': 'عبوة زجاجية داكنة 750 مل مع غطاء معدني',
                'available': true,
                'price_syp': 42000,
              },
            ],
          ),
          size: Size(width, 800),
          textScale: 1.15,
        );
        await _tapAdd(tester);
        expect(tester.takeException(), isNull);
        expect(_sheet, findsOneWidget);
        expect(find.byKey(addedToCartOptionKey), findsOneWidget);
        expect(
          tester.getSize(find.byKey(addedToCartOptionKey)).width,
          lessThanOrEqualTo(160),
        );
      });
    }

    testWidgets('§9.6 «الانتقال إلى السلة» opens the cart with the new line '
        'ticked', (tester) async {
      final app = await _pump(
        tester,
        size: const Size(390, 844),
        realCart: true,
      );
      await _tapAdd(tester);
      await tester.tap(find.byKey(addedToCartGoKey));
      await tester.pumpAndSettle();
      expect(_sheet, findsNothing);
      expect(find.byType(CartScreen), findsOneWidget);
      final lines = app.container.read(cartProvider).snapshot.lines;
      expect(lines.single.productId, 7);
      expect(
        app.container.read(cartSelectionProvider),
        contains(lines.single.id),
      );
    });

    testWidgets('§9.7 other add buttons keep the «عرض السلة» toast', (
      tester,
    ) async {
      // Favorites, alerts and history rows call addProductToCart without
      // confirmWithSheet.
      final product = DemoData.product(4)!;
      await _pump(
        tester,
        size: const Size(390, 844),
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) => TextButton(
              onPressed: () => addProductToCart(context, ref, product),
              child: const Text('row add'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('row add'));
      await tester.pumpAndSettle();
      expect(_sheet, findsNothing);
      expect(find.text(ShopStrings.addedToCart(1)), findsOneWidget);
      expect(find.text(ShopStrings.viewCart), findsOneWidget);
    });
  });
}
