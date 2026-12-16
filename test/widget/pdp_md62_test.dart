import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/format/price_format.dart';
import 'package:doory_mobile/core/l10n/checkout_strings.dart';
import 'package:doory_mobile/core/l10n/doory_strings.dart';
import 'package:doory_mobile/core/l10n/pdp_strings.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/network/auth_token.dart';
import 'package:doory_mobile/core/theme/doory_colors.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/models/commerce_models.dart';
import 'package:doory_mobile/data/repositories/commerce/commerce_contracts.dart';
import 'package:doory_mobile/data/repositories/commerce/commerce_providers.dart';
import 'package:doory_mobile/data/repositories/commerce/mock_repositories.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/cart/cart_controller.dart';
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

// MD-62, product page round 2: 1 quantity stepper in the «تمت الإضافة»
// sheet, 2 «البائع:» in black, 3 reviews → description → features, 4 heart
// and share stay stacked; the heart moves into the bar first, then share.

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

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
  'photos': <String>['https://example.test/storage/products/a/card.webp'],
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

/// The guest cart that records quantity changes, optionally rejecting them
/// like the server's 422 inventory rule.
class _RecordingCart extends MockCartRepository {
  _RecordingCart(super.prefs, {this.reject = false})
    : super(simulateLatency: false);

  final bool reject;
  final updates = <(int, int)>[];

  @override
  Future<CartSnapshot> updateQuantity(int lineId, int quantity) async {
    updates.add((lineId, quantity));
    if (reject) {
      throw const ApiException(ApiFailureKind.validation, 'inventory');
    }
    return super.updateQuantity(lineId, quantity);
  }
}

class _App {
  _App(this.container, this.cart);
  final ProviderContainer container;
  final _RecordingCart cart;
}

Future<_App> _pump(
  WidgetTester tester, {
  Map<String, dynamic>? product,
  Size size = const Size(390, 6000),
  double textScale = 1,
  bool rejectUpdates = false,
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
  final cart = _RecordingCart(prefs, reject: rejectUpdates);
  final router = GoRouter(
    initialLocation: '/p/7-zayt',
    routes: [
      GoRoute(
        path: '/p/:ref',
        builder: (_, state) => ProductScreen(ref: state.pathParameters['ref']!),
      ),
      GoRoute(
        path: '/cart',
        builder: (_, _) => const Scaffold(body: Text('cart page')),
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
        cartRepositoryProvider.overrideWithValue(cart),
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
  return _App(container, cart);
}

Future<void> _tapAdd(WidgetTester tester) async {
  await tester.tap(find.text(PdpStrings.addToCart).first);
  await tester.pumpAndSettle();
}

Finder get _sheet => find.byKey(addedToCartSheetKey);

double _top(WidgetTester tester, String text) =>
    tester.getTopLeft(find.text(text).first).dy;

Finder _plus(int id) => find.byKey(ValueKey('cart-step-plus-$id'));
Finder _minus(int id) => find.byKey(ValueKey('cart-step-minus-$id'));
Finder _qty(int id) => find.byKey(ValueKey('cart-step-qty-$id'));

bool _enabled(WidgetTester tester, Finder step) =>
    tester
        .widget<InkResponse>(
          find.descendant(of: step, matching: find.byType(InkResponse)),
        )
        .onTap !=
    null;

String? _price(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(addedToCartPriceKey)).data;

Finder _inStrip(String text) => find.descendant(
  of: find.byKey(addedToCartTotalKey),
  matching: find.text(text),
);

CartLine _line(_App app) =>
    app.container.read(cartProvider).snapshot.lines.single;

Finder _pdpScrollable() => find
    .descendant(
      of: find.byType(ProductScreen),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable &&
            widget.axisDirection != AxisDirection.left &&
            widget.axisDirection != AxisDirection.right,
      ),
    )
    .first;

Finder get _galleryHeart => find.byKey(const ValueKey('pdp-gallery-favorite'));
Finder get _galleryShare => find.byKey(const ValueKey('pdp-gallery-share'));
Finder get _barHeart => find.byKey(const ValueKey('pdp-bar-favorite'));
Finder get _barShare => find.byKey(const ValueKey('pdp-bar-share'));

double _opacityOf(WidgetTester tester, Finder button) => tester
    .widget<AnimatedOpacity>(
      find.ancestor(of: button, matching: find.byType(AnimatedOpacity)).first,
    )
    .opacity;

void main() {
  setUpAll(() async {
    final loader = FontLoader('Cairo');
    for (final a in ['Regular', 'SemiBold', 'Bold']) {
      loader.addFont(rootBundle.load('assets/fonts/Cairo-$a.ttf'));
    }
    await loader.load();
  });

  group('MD-62 item 1: quantity stepper in the «تمت الإضافة» sheet', () {
    testWidgets('the cart pill on the line just added: + and − change the '
        'cart, the price and the «مجموع المنتجات» strip', (tester) async {
      final app = await _pump(tester, size: const Size(390, 844));
      await _tapAdd(tester);
      expect(_sheet, findsOneWidget);
      final id = _line(app).id;
      expect(find.byKey(addedToCartStepperRowKey), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(addedToCartStepperRowKey),
          matching: find.byKey(ValueKey('cart-stepper-$id')),
        ),
        findsOneWidget,
      );
      // The old «الكمية: N» chip is replaced by the stepper.
      expect(find.text('${DooryStrings.quantity}: 1'), findsNothing);
      expect(
        find.descendant(of: _qty(id), matching: find.text('1')),
        findsOneWidget,
      );
      expect(_enabled(tester, _minus(id)), isFalse); // floor 1
      expect(_enabled(tester, _plus(id)), isTrue);
      expect(_price(tester), formatSyp(42000));
      expect(find.text(CartStrings.itemsTotal(1)), findsOneWidget);

      await tester.tap(_plus(id));
      await tester.pumpAndSettle();
      expect(app.cart.updates, [(id, 2)]);
      expect(_line(app).quantity, 2);
      expect(app.container.read(cartProvider).snapshot.lines, hasLength(1));
      expect(
        find.descendant(of: _qty(id), matching: find.text('2')),
        findsOneWidget,
      );
      expect(_price(tester), formatSyp(84000));
      expect(find.text(CartStrings.itemsTotal(2)), findsOneWidget);
      expect(_inStrip(formatSyp(84000)), findsOneWidget);
      expect(_enabled(tester, _minus(id)), isTrue);
      expect(_sheet, findsOneWidget); // the sheet stays open

      await tester.tap(_minus(id));
      await tester.pumpAndSettle();
      expect(app.cart.updates.last, (id, 1));
      expect(_line(app).quantity, 1);
      expect(_price(tester), formatSyp(42000));
      expect(find.text(CartStrings.itemsTotal(1)), findsOneWidget);
      expect(_inStrip(formatSyp(42000)), findsOneWidget);
    });

    testWidgets('with options: the stepper follows the picked option line', (
      tester,
    ) async {
      final app = await _pump(
        tester,
        product: _product(options: _threeOptions),
        size: const Size(390, 844),
      );
      await _tapAdd(tester);
      await tester.tap(find.text('M').last);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text(PdpStrings.addToCart),
        ),
      );
      await tester.pumpAndSettle();
      final line = _line(app);
      expect(line.productOptionId, 2);
      expect(_price(tester), formatSyp(20000));
      await tester.tap(_plus(line.id));
      await tester.pumpAndSettle();
      expect(app.cart.updates, [(line.id, 2)]);
      expect(_price(tester), formatSyp(40000));
      expect(find.text(CartStrings.itemsTotal(2)), findsOneWidget);
    });

    testWidgets('+ stops at 99, the cart page and PATCH limit', (tester) async {
      final app = await _pump(tester, size: const Size(390, 844));
      await _tapAdd(tester);
      final id = _line(app).id;
      await app.container.read(cartProvider.notifier).setQuantity(id, 99);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: _qty(id), matching: find.text('99')),
        findsOneWidget,
      );
      expect(_enabled(tester, _plus(id)), isFalse);
      expect(_enabled(tester, _minus(id)), isTrue);
    });

    testWidgets('a rejected change (422 inventory) keeps the quantity, the '
        'price and the strip', (tester) async {
      final app = await _pump(
        tester,
        size: const Size(390, 844),
        rejectUpdates: true,
      );
      await _tapAdd(tester);
      final id = _line(app).id;
      await tester.tap(_plus(id));
      await tester.pumpAndSettle();
      expect(app.cart.updates, [(id, 2)]);
      expect(_line(app).quantity, 1);
      expect(app.container.read(cartProvider).busyLineIds, isEmpty);
      expect(_sheet, findsOneWidget);
      expect(
        find.descendant(of: _qty(id), matching: find.text('1')),
        findsOneWidget,
      );
      expect(_price(tester), formatSyp(42000));
      expect(find.text(CartStrings.itemsTotal(1)), findsOneWidget);
    });
  });

  group('MD-62 items 2 and 3', () {
    testWidgets('2: «البائع:» with a colon, in black, next to the store', (
      tester,
    ) async {
      await _pump(tester);
      final label = tester.widget<Text>(
        find.byKey(const ValueKey('pdp-seller-label')),
      );
      expect(label.data, 'البائع:');
      expect(label.style?.color, DooryColors.textPrimary);
      expect(find.byKey(const ValueKey('pdp-seller-name')), findsOneWidget);
    });

    testWidgets('3: reviews, then description, then features', (tester) async {
      await _pump(tester);
      final reviews = _top(tester, PdpStrings.reviewsTitle);
      final description = _top(tester, PdpStrings.descriptionTitle);
      final features = _top(tester, PdpStrings.featuresTitle);
      expect(reviews, lessThan(description));
      expect(description, lessThan(features));
    });
  });

  group('MD-62 item 4: heart and share stay stacked', () {
    testWidgets('never side by side; the heart reaches the bar first, then '
        'the share', (tester) async {
      await _pump(tester, size: const Size(390, 844));
      final position = tester.state<ScrollableState>(_pdpScrollable()).position;
      final barBottom = tester.getRect(find.byType(AppBar)).bottom;
      final gallery = tester.getSize(find.byType(PdpGallery)).height;
      double? heartMovedAt;
      double? shareMovedAt;
      for (var offset = 0.0; offset <= gallery + 20; offset += 8) {
        position.jumpTo(offset);
        await tester.pump();
        await tester.pumpAndSettle();
        final heartInBar = _barHeart.evaluate().isNotEmpty;
        final shareInBar = _barShare.evaluate().isNotEmpty;
        if (heartInBar) heartMovedAt ??= offset;
        if (shareInBar) shareMovedAt ??= offset;
        // The share never goes before the heart.
        if (shareInBar) expect(heartInBar, isTrue, reason: 'at $offset');
        if (_galleryHeart.evaluate().isEmpty) continue;
        final heart = tester.getRect(_galleryHeart);
        final share = tester.getRect(_galleryShare);
        // One column, share under the heart, at every offset.
        expect(share.top, greaterThan(heart.bottom), reason: 'at $offset');
        expect(share.center.dx, closeTo(heart.center.dx, 0.5));
        // A floating button still showing is fully under the bar.
        if (!heartInBar) {
          expect(heart.top, greaterThanOrEqualTo(barBottom - 0.5));
          expect(_opacityOf(tester, _galleryHeart), 1);
        }
        if (!shareInBar) {
          expect(share.top, greaterThanOrEqualTo(barBottom - 0.5));
          expect(_opacityOf(tester, _galleryShare), 1);
        }
      }
      expect(heartMovedAt, isNotNull);
      expect(shareMovedAt, isNotNull);
      expect(heartMovedAt!, lessThan(shareMovedAt!));
      // Both only once their own top edge reached the bar level.
      expect(heartMovedAt, greaterThanOrEqualTo(gallery - 104));
      expect(shareMovedAt, greaterThanOrEqualTo(gallery - 48));
    });
  });
}
