// MD-22: cart selection, delete dialog, parking, and the checkout steps
// (sample build: no API, so nothing leaves the device).
import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/l10n/checkout_strings.dart';
import 'package:doory_mobile/core/l10n/shop_strings.dart';
import 'package:doory_mobile/core/network/auth_token.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/data/account/address_marks.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/models/catalog_models.dart';
import 'package:doory_mobile/data/repositories/commerce/commerce_contracts.dart';
import 'package:doory_mobile/data/repositories/commerce/mock_repositories.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/account/account_providers.dart';
import 'package:doory_mobile/features/cart/cart_controller.dart';
import 'package:doory_mobile/features/cart/cart_screen.dart';
import 'package:doory_mobile/features/cart/cart_selection.dart';
import 'package:doory_mobile/features/cart/cart_store_group_card.dart';
import 'package:doory_mobile/features/checkout/checkout_screen.dart';
import 'package:doory_mobile/features/checkout/checkout_success_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

CartLineDraft _draft(int id, String store, int price, {int quantity = 1}) =>
    CartLineDraft(
      product: ProductCardModel(
        id: id,
        slug: '$id-item',
        name: 'منتج $id',
        storeName: store,
        storeSlug: 'store-$store',
        priceSyp: price,
      ),
      quantity: quantity,
    );

class _App {
  _App(this.container, this.router);

  final ProviderContainer container;
  final GoRouter router;
}

Future<_App> _pump(WidgetTester tester, List<CartLineDraft> lines) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final repo = MockCartRepository(prefs, simulateLatency: false);
  for (final line in lines) {
    await repo.addLine(line);
  }
  final router = GoRouter(
    initialLocation: '/cart',
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: Text('home')),
      ),
      GoRoute(path: '/cart', builder: (_, _) => const CartScreen()),
      GoRoute(
        path: '/login',
        builder: (_, _) => const Scaffold(body: Text('login')),
      ),
      GoRoute(
        path: '/checkout',
        builder: (_, _) => const CheckoutScreen(),
        routes: [
          GoRoute(
            path: 'success',
            builder: (_, _) => const CheckoutSuccessScreen(),
          ),
        ],
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        // The sample build: no API, Mock repositories only.
        appConfigProvider.overrideWithValue(
          const AppConfig(
            baseUrl: '',
            timeout: Duration(seconds: 4),
            flavor: AppFlavor.dev,
          ),
        ),
        sharedPreferencesProvider.overrideWithValue(prefs),
        tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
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
    tester.element(find.byType(CartScreen)),
  );
  return _App(container, router);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => mockLatency = Duration.zero);

  testWidgets('lines arrive ticked; unticking drops them and their store fee', (
    tester,
  ) async {
    await _pump(tester, [
      _draft(1, 'أ', 10000),
      _draft(2, 'ب', 3000, quantity: 2),
    ]);
    expect(find.text(CartStrings.selectedOf(2, 2)), findsOneWidget);
    expect(find.text(CartStrings.checkout), findsOneWidget);
    // 10,000 + 6,000 + 2 stores × 5,000.
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('cart-bar-amount'))).data,
      contains('26,000'),
    );

    await _tap(tester, find.byKey(const ValueKey('cart-line-check-1')));
    expect(find.text(CartStrings.selectedOf(1, 2)), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('cart-bar-amount'))).data,
      contains('11,000'),
    );
    expect(find.text(CartStrings.deleteSelected), findsOneWidget);

    await _tap(tester, find.byKey(const ValueKey('cart-select-all')));
    expect(find.text(CartStrings.selectedOf(2, 2)), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('cart-select-all')));
    expect(find.text(CartStrings.selectedOf(0, 2)), findsOneWidget);
    expect(find.text(CartStrings.deleteSelected), findsNothing);
    await _tap(tester, find.byKey(const ValueKey('cart-checkout')));
    expect(find.text(CartStrings.pickOne), findsOneWidget);
  });

  testWidgets('MD-24 order: «رموز الخصم» on top, Trendyol line row', (
    tester,
  ) async {
    final app = await _pump(tester, [
      _draft(1, 'أ', 10000),
      _draft(2, 'ب', 3000),
    ]);
    // Coupon card first, before the store groups; only one coupon entry.
    final coupon = tester.getRect(
      find.byKey(const ValueKey('cart-coupon-card')),
    );
    final group = tester.getRect(find.byType(CartStoreGroupCard).first);
    expect(coupon.bottom, lessThanOrEqualTo(group.top));
    expect(find.text(CartStrings.couponCodes), findsOneWidget);
    expect(find.text(CartStrings.useCoupon), findsOneWidget);
    expect(find.byKey(const ValueKey('cart-coupon-row')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('cart-coupon-card')),
        matching: find.byKey(const ValueKey('cart-coupon-row')),
      ),
      findsOneWidget,
    );
    // Store header: checkbox, name, chevron; no store icon or seller label.
    expect(find.byIcon(Icons.storefront_outlined), findsNothing);
    expect(find.text('${CartStrings.seller} '), findsNothing);

    // Line row (RTL): checkbox right and centred, trash top-left, prices
    // right of the stepper.
    final row = tester.getRect(find.byKey(const ValueKey('cart-line-1')));
    final check = tester.getRect(
      find.byKey(const ValueKey('cart-line-check-1')),
    );
    final trash = tester.getRect(
      find.byKey(const ValueKey('cart-line-delete-1')),
    );
    final stepper = tester.getRect(
      find.byKey(const ValueKey('cart-stepper-1')),
    );
    final price = tester.getRect(
      find.byKey(const ValueKey('cart-line-total-1')),
    );
    expect(check.right, greaterThan(price.right));
    expect((check.center.dy - row.center.dy).abs(), lessThan(2));
    expect(trash.left, lessThan(price.left));
    expect(trash.top, lessThan(row.top + 20));
    // Prices and stepper sit on the image's bottom line.
    expect(stepper.bottom, greaterThan(row.bottom - 24));
    expect(stepper.right, lessThan(price.left));
    expect(stepper.top, greaterThan(trash.bottom));
    // The heart stays.
    expect(find.byKey(const ValueKey('cart-line-fav-1')), findsOneWidget);

    // Stepper «+ 1 −»: never a trash; at 1 the minus does nothing.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('cart-stepper-1')),
        matching: find.byIcon(Icons.delete_outline),
      ),
      findsNothing,
    );
    await _tap(tester, find.byKey(const ValueKey('cart-step-minus-1')));
    expect(find.text(CartStrings.deleteTitle), findsNothing);
    expect(app.container.read(cartProvider).snapshot.lines.length, 2);
    await _tap(tester, find.byKey(const ValueKey('cart-step-plus-1')));
    expect(
      app.container
          .read(cartProvider)
          .snapshot
          .lines
          .firstWhere((l) => l.productId == 1)
          .quantity,
      2,
    );
    await _tap(tester, find.byKey(const ValueKey('cart-step-minus-1')));
    expect(
      app.container
          .read(cartProvider)
          .snapshot
          .lines
          .firstWhere((l) => l.productId == 1)
          .quantity,
      1,
    );

    // Bottom bar: the total at the right, «إتمام الطلب» at the left.
    final total = tester.getRect(find.byKey(const ValueKey('cart-bar-total')));
    final action = tester.getRect(find.byKey(const ValueKey('cart-checkout')));
    expect(total.left, greaterThan(action.right - 1));
  });

  testWidgets('delete asks first, then offers «تراجع»', (tester) async {
    final app = await _pump(tester, [_draft(1, 'أ', 10000)]);
    await _tap(tester, find.byKey(const ValueKey('cart-line-delete-1')));
    expect(find.text(CartStrings.deleteTitle), findsOneWidget);
    expect(find.text(CartStrings.deleteAndFavorite), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('cart-delete-only')));
    expect(find.text(ShopStrings.removedFromCart), findsOneWidget);
    expect(app.container.read(cartProvider).snapshot.lines, isEmpty);
    await _tap(tester, find.text(ShopStrings.undo));
    expect(app.container.read(cartProvider).snapshot.lines.length, 1);
  });

  testWidgets('unticked lines are parked for checkout and come back unticked', (
    tester,
  ) async {
    final app = await _pump(tester, [
      _draft(1, 'أ', 10000),
      _draft(2, 'ب', 3000),
    ]);
    await _tap(tester, find.byKey(const ValueKey('cart-line-check-2')));
    await _tap(tester, find.byKey(const ValueKey('cart-checkout')));
    expect(find.byType(CheckoutScreen), findsOneWidget);
    expect(find.text(CheckoutStrings.stepAddress), findsOneWidget);
    expect(find.text(CheckoutStrings.stepDone), findsOneWidget);
    final lines = app.container.read(cartProvider).snapshot.lines;
    expect([for (final l in lines) l.productId], [1]);
    expect(app.container.read(cartParkingProvider).hasParked, isTrue);

    await _tap(tester, find.byKey(const ValueKey('checkout-close')));
    expect(find.byType(CheckoutScreen), findsNothing);
    expect(find.byType(CartScreen), findsOneWidget);
    final back = app.container.read(cartProvider).snapshot.lines;
    expect({for (final l in back) l.productId}, {1, 2});
    final restored = back.firstWhere((l) => l.productId == 2);
    expect(
      app.container.read(cartSelectionProvider).contains(restored.id),
      isFalse,
    );
    expect(app.container.read(cartParkingProvider).hasParked, isFalse);
  });

  testWidgets(
    'guest checkout: form, SMS code, COD by default, agreement, «تم!»',
    (tester) async {
      final app = await _pump(tester, [_draft(1, 'أ', 10000)]);
      await _tap(tester, find.byKey(const ValueKey('cart-checkout')));
      expect(find.byKey(const ValueKey('checkout-login-row')), findsOneWidget);
      expect(find.byKey(const ValueKey('checkout-map-row')), findsOneWidget);

      // Empty form explains itself.
      await _tap(tester, find.byKey(const ValueKey('checkout-continue')));
      expect(find.text(CheckoutStrings.nameInvalid), findsOneWidget);
      expect(find.text(CheckoutStrings.mobileInvalid), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('checkout-name')),
        'سامر',
      );
      await tester.enterText(
        find.byKey(const ValueKey('checkout-phone')),
        '944111222',
      );
      await tester.enterText(
        find.byKey(const ValueKey('checkout-landmark')),
        'شارع الحضارة، بناء 3',
      );
      // MD-25: plain «اسم العنوان» (sent) and «علامة مميزة» (device only).
      expect(find.byType(ChoiceChip), findsNothing);
      expect(find.text(CheckoutStrings.sampleNotOnServer), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('checkout-label')),
        'مكتبي',
      );
      await tester.enterText(
        find.byKey(const ValueKey('checkout-mark')),
        'بجانب مسجد خالد',
      );
      await _tap(tester, find.byKey(const ValueKey('checkout-hood')));
      await _tap(tester, find.byKey(const ValueKey('checkout-hood-1')));
      await _tap(tester, find.byKey(const ValueKey('checkout-continue')));

      // The OTP sheet (debug builds fill the simulation code).
      expect(find.text(CheckoutStrings.otpTitle), findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('checkout-otp-verify')));

      // Step 2: cash on delivery is ticked; the card is red «غير مدعوم».
      expect(
        find.byKey(const ValueKey('checkout-step-payment')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('checkout-pay-cod')),
          matching: find.byIcon(Icons.radio_button_checked),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('checkout-pay-card')),
          matching: find.text(CartStrings.unsupported),
        ),
        findsOneWidget,
      );

      await _tap(tester, find.byKey(const ValueKey('checkout-confirm')));
      expect(find.text(CheckoutStrings.mustAgree), findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('checkout-agree')));
      await _tap(tester, find.byKey(const ValueKey('checkout-confirm')));

      expect(find.byType(CheckoutSuccessScreen), findsOneWidget);
      expect(find.text(CheckoutStrings.received), findsOneWidget);
      expect(
        find.byKey(const ValueKey('checkout-order-number')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('checkout-sample-note')),
        findsOneWidget,
      );
      expect(app.container.read(cartProvider).snapshot.lines, isEmpty);
      final saved = app.container.read(addressesProvider).requireValue;
      final work = saved.firstWhere((a) => a.label == 'مكتبي');
      expect(
        app.container.read(addressMarksProvider)[work.id],
        'بجانب مسجد خالد',
      );
    },
  );
}
