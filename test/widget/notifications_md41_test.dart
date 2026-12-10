// MD-41: the Notifications screen with four inner tabs (Trendyol style).
import 'package:doory_mobile/core/l10n/notification_strings.dart';
import 'package:doory_mobile/core/l10n/shop_strings.dart';
import 'package:doory_mobile/core/theme/doory_colors.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/core/widgets/safe_network_image.dart';
import 'package:doory_mobile/core/widgets/sample_badge.dart';
import 'package:doory_mobile/core/widgets/ui_kit.dart';
import 'package:doory_mobile/data/models/commerce_models.dart';
import 'package:doory_mobile/data/repositories/commerce/commerce_contracts.dart';
import 'package:doory_mobile/data/repositories/commerce/commerce_providers.dart';
import 'package:doory_mobile/features/notifications/notification_card.dart';
import 'package:doory_mobile/features/notifications/notification_kind.dart';
import 'package:doory_mobile/features/notifications/notification_time.dart';
import 'package:doory_mobile/features/notifications/notifications_screen.dart';
import 'package:doory_mobile/features/notifications/sample_coupons.dart';
import 'package:doory_mobile/features/notifications/sample_order_notifications.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class _FakeNotifications implements NotificationRepository {
  _FakeNotifications(this.items, {this.sample = false});

  List<AppNotification> items;
  final bool sample;
  final marked = <int>[];
  var lists = 0;
  var allMarked = 0;

  @override
  bool get isSample => sample;

  @override
  Future<List<AppNotification>> list() async {
    lists++;
    return items;
  }

  @override
  Future<List<AppNotification>> markRead(int id) async {
    marked.add(id);
    items = [
      for (final item in items)
        item.id == id ? item.markRead(DateTime.now()) : item,
    ];
    return items;
  }

  @override
  Future<List<AppNotification>> markAllRead() async {
    allMarked++;
    items = [for (final item in items) item.markRead(DateTime.now())];
    return items;
  }

  @override
  Future<NotificationPreferences> preferences() async =>
      const NotificationPreferences();

  @override
  Future<NotificationPreferences> updatePreferences(
    NotificationPreferences next,
  ) async => next;
}

AppNotification _n(
  int id,
  String key, {
  String? title,
  String? body,
  bool read = false,
  DateTime? at,
  String? order,
  int? product,
  String? image,
}) => AppNotification(
  id: id,
  eventKey: key,
  title: title ?? 'عنوان $id',
  body: body ?? 'نص الإشعار $id',
  readAt: read ? DateTime(2026, 12, 1) : null,
  createdAt: at ?? DateTime.now().subtract(const Duration(minutes: 5)),
  orderPublicId: order,
  productId: product,
  imageUrl: image,
);

final _mixed = [
  _n(1, 'order.out_for_delivery', title: 'طلبك في الطريق', order: 'abc'),
  _n(2, 'payment.pending', title: 'أكمل الدفع'),
  _n(3, 'product.price_drop', title: 'انخفاض السعر', product: 9),
  _n(4, 'product.back_in_stock', title: 'عاد للمخزون', read: true),
  _n(5, 'store.new_product', title: 'منتج جديد من متجر تتابعه'),
  _n(6, 'marketing.coupon_received', title: 'كوبون جديد لك'),
];

Future<_FakeNotifications> _pump(
  WidgetTester tester, {
  List<AppNotification>? items,
  bool sample = false,
  List<BuyerCoupon>? coupons,
  List<AppNotification> orderSamples = const [],
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = _FakeNotifications(items ?? _mixed, sample: sample);
  final router = GoRouter(
    initialLocation: '/notifications',
    routes: [
      GoRoute(path: '/', builder: (_, _) => const Text('home')),
      GoRoute(
        path: '/notifications',
        builder: (_, _) => const NotificationsScreen(),
      ),
      GoRoute(path: '/settings', builder: (_, _) => const Text('settings')),
      GoRoute(
        path: '/orders',
        builder: (_, _) => const Scaffold(body: Text('orders-list')),
        routes: [
          GoRoute(
            path: ':id',
            builder: (_, state) =>
                Scaffold(body: Text('order-${state.pathParameters['id']}')),
          ),
        ],
      ),
      GoRoute(
        path: '/p/:ref',
        builder: (_, state) =>
            Scaffold(body: Text('product-${state.pathParameters['ref']}')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        notificationRepositoryProvider.overrideWithValue(repo),
        if (coupons != null) sampleCouponsProvider.overrideWithValue(coupons),
        // MD-41 cases run without the MD-42 sample order notifications.
        sampleOrderNotificationsProvider.overrideWithValue(orderSamples),
      ],
      child: MaterialApp.router(
        theme: dooryTheme(),
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        routerConfig: router,
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

Future<void> _openTab(WidgetTester tester, NotificationTab tab) async {
  final finder = find.byKey(ValueKey('notification-tab-${tab.name}'));
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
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

  group('tabs', () {
    testWidgets('four tabs in order with their labels, first on the right', (
      tester,
    ) async {
      await _pump(tester);
      final labels = [
        for (final tab in find.byType(Tab).evaluate())
          (find
                      .descendant(
                        of: find.byWidget(tab.widget),
                        matching: find.byType(Text),
                      )
                      .evaluate()
                      .single
                      .widget
                  as Text)
              .data,
      ];
      expect(labels, ['الكل', 'طلباتي', 'كوبوناتي', 'تنبيهات المنتجات']);
      expect(NotificationTab.values.map((t) => t.label), [
        NotificationStrings.tabAll,
        NotificationStrings.tabOrders,
        NotificationStrings.tabCoupons,
        NotificationStrings.tabProductAlerts,
      ]);
      expect(
        tester.getCenter(find.text('الكل')).dx,
        greaterThan(tester.getCenter(find.text('طلباتي')).dx),
        reason: 'RTL: «الكل» is the first tab, on the right',
      );
      final bar = tester.widget<TabBar>(
        find.byKey(const ValueKey('notification-tabs')),
      );
      expect(bar.isScrollable, isFalse, reason: 'MD-42: full width');
      expect(bar.indicatorColor, DooryColors.primaryStrong);
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor,
        DooryColors.surface,
      );
    });
  });

  group('tabs at 360 dp', () {
    testWidgets('all four labels fit on a small phone without scrolling', (
      tester,
    ) async {
      await _pump(tester);
      tester.view.physicalSize = const Size(360, 800);
      await tester.pumpAndSettle();
      for (final tab in NotificationTab.values) {
        final box = tester.getRect(find.text(tab.label));
        expect(box.left, greaterThanOrEqualTo(0), reason: tab.label);
        expect(box.right, lessThanOrEqualTo(360), reason: tab.label);
      }
    });
  });

  group('classification', () {
    test('event_key to kind', () {
      NotificationKind k(String key) => notificationKindOf(key);
      expect(k('order.paid'), NotificationKind.order);
      expect(k('order.out_for_delivery'), NotificationKind.order);
      expect(k('payment.pending'), NotificationKind.order);
      expect(k('checkout.created'), NotificationKind.order);
      expect(k('order'), NotificationKind.order);
      expect(k('product.price_drop'), NotificationKind.productAlert);
      expect(k('product.back_in_stock'), NotificationKind.productAlert);
      expect(k('marketing.coupon_received'), NotificationKind.coupon);
      expect(k('coupon.expiring'), NotificationKind.coupon);
      expect(k('store.new_product'), NotificationKind.other);
      expect(k('account.password_changed'), NotificationKind.other);
      expect(k(''), NotificationKind.other);
    });

    test('each tab keeps its own rows, All keeps everything', () {
      List<int> ids(NotificationTab tab) =>
          tab.filter(_mixed).map((n) => n.id).toList();
      expect(ids(NotificationTab.all), [1, 2, 3, 4, 5, 6]);
      expect(ids(NotificationTab.orders), [1, 2]);
      expect(ids(NotificationTab.coupons), [6]);
      expect(ids(NotificationTab.productAlerts), [3, 4]);
    });

    testWidgets('the screen filters by tab', (tester) async {
      await _pump(tester);
      expect(find.byType(NotificationCard), findsNWidgets(6));
      await _openTab(tester, NotificationTab.orders);
      expect(find.text('طلبك في الطريق'), findsOneWidget);
      expect(find.text('أكمل الدفع'), findsOneWidget);
      expect(find.text('انخفاض السعر'), findsNothing);
      expect(find.byType(NotificationCard), findsNWidgets(2));
      await _openTab(tester, NotificationTab.productAlerts);
      expect(find.text('انخفاض السعر'), findsOneWidget);
      expect(find.text('عاد للمخزون'), findsOneWidget);
      expect(find.byType(NotificationCard), findsNWidgets(2));
    });
  });

  group('relative time', () {
    final now = DateTime(2026, 12, 10, 12);
    String t(Duration ago) =>
        formatNotificationTime(now.subtract(ago), now: now);
    test('Arabic units with the right number agreement', () {
      expect(t(const Duration(seconds: 20)), 'الآن');
      expect(t(const Duration(minutes: 1)), 'منذ دقيقة');
      expect(t(const Duration(minutes: 2)), 'منذ دقيقتين');
      expect(t(const Duration(minutes: 5)), 'منذ 5 دقائق');
      expect(t(const Duration(minutes: 11)), 'منذ 11 دقيقة');
      expect(t(const Duration(hours: 1)), 'منذ ساعة');
      expect(t(const Duration(hours: 2)), 'منذ ساعتين');
      expect(t(const Duration(hours: 4)), 'منذ 4 ساعات');
      expect(t(const Duration(days: 1)), 'منذ يوم');
      expect(t(const Duration(days: 3)), 'منذ 3 أيام');
      expect(t(const Duration(days: 9)), '1 كانون الأول 2026');
      expect(formatNotificationTime(null, now: now), '');
    });
  });

  group('card', () {
    Future<void> pumpCard(
      WidgetTester tester,
      AppNotification item, {
      DateTime? now,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: dooryTheme(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: NotificationCard(item: item, onTap: () {}, now: now),
            ),
          ),
        ),
      );
    }

    Color tint(WidgetTester tester) => tester
        .widget<Material>(
          find
              .descendant(
                of: find.byType(NotificationCard),
                matching: find.byType(Material),
              )
              .first,
        )
        .color!;

    testWidgets('unread: dot, tint, bold title, 2-line body, time', (
      tester,
    ) async {
      final at = DateTime(2026, 12, 10, 11, 55);
      await pumpCard(
        tester,
        _n(1, 'order.paid', title: 'تم الدفع', body: 'نص طويل ' * 20, at: at),
        now: DateTime(2026, 12, 10, 12),
      );
      expect(find.byKey(NotificationCard.unreadDotKey), findsOneWidget);
      expect(tint(tester), DooryColors.primarySubtle);
      final title = tester.widget<Text>(find.text('تم الدفع'));
      expect(title.style!.fontWeight, FontWeight.w700);
      final body = tester.widget<Text>(find.textContaining('نص طويل'));
      expect(body.maxLines, 2);
      expect(body.overflow, TextOverflow.ellipsis);
      expect(find.text('منذ 5 دقائق'), findsOneWidget);
      expect(find.byIcon(Icons.receipt_long_outlined), findsOneWidget);
    });

    testWidgets('read: no dot, white', (tester) async {
      await pumpCard(tester, _n(1, 'order.paid', read: true));
      expect(find.byKey(NotificationCard.unreadDotKey), findsNothing);
      expect(tint(tester), DooryColors.surface);
    });

    testWidgets('icon per type, picture when the row has one', (tester) async {
      await pumpCard(tester, _n(1, 'product.price_drop'));
      expect(find.byIcon(Icons.trending_down), findsOneWidget);
      await pumpCard(tester, _n(1, 'order.out_for_delivery'));
      expect(find.byIcon(Icons.local_shipping_outlined), findsOneWidget);
      await pumpCard(
        tester,
        _n(1, 'product.price_drop', image: 'https://example.test/a.svg'),
      );
      expect(find.byType(SafeNetworkImage), findsOneWidget);
      // `.svg` is known not to decode: the icon stands in.
      expect(find.byIcon(Icons.trending_down), findsOneWidget);
    });

    test('fromJson reads the optional fields and markRead keeps them', () {
      final item = AppNotification.fromJson({
        'id': 4,
        'event_key': 'product.price_drop',
        'title': 'أ',
        'body': 'ب',
        'product_id': 12,
        'order_public_id': 'u-1',
        'image_url': 'https://example.test/p.webp',
      });
      expect(item.productId, 12);
      expect(item.orderPublicId, 'u-1');
      final read = item.markRead(DateTime(2026, 12, 10));
      expect(read.isRead, isTrue);
      expect(read.productId, 12);
      expect(read.orderPublicId, 'u-1');
      expect(read.imageUrl, 'https://example.test/p.webp');
      final bare = AppNotification.fromJson({'id': 1, 'image_url': '  '});
      expect(bare.imageUrl, isNull);
      expect(bare.productId, isNull);
    });
  });

  group('empty states', () {
    testWidgets('every tab has its own illustration and text', (tester) async {
      await _pump(tester, items: const [], coupons: const []);
      const expected = {
        NotificationTab.all: NotificationStrings.emptyAllTitle,
        NotificationTab.orders: NotificationStrings.emptyOrdersTitle,
        NotificationTab.coupons: NotificationStrings.emptyCouponsTitle,
        NotificationTab.productAlerts:
            NotificationStrings.emptyProductAlertsTitle,
      };
      for (final entry in expected.entries) {
        await _openTab(tester, entry.key);
        expect(
          find.byKey(ValueKey('notification-empty-${entry.key.name}')),
          findsOneWidget,
        );
        expect(find.text(entry.value), findsOneWidget);
        expect(find.byType(NotificationCard), findsNothing);
      }
    });

    testWidgets('a tab with no rows of its kind is empty', (tester) async {
      await _pump(tester, items: [_n(1, 'order.paid')]);
      await _openTab(tester, NotificationTab.productAlerts);
      expect(
        find.text(NotificationStrings.emptyProductAlertsTitle),
        findsOneWidget,
      );
      await _openTab(tester, NotificationTab.orders);
      expect(find.byType(NotificationCard), findsOneWidget);
    });
  });

  group('taps', () {
    testWidgets('an order row is marked read and opens its order', (
      tester,
    ) async {
      final repo = await _pump(tester);
      await tester.tap(find.text('طلبك في الطريق'));
      await tester.pumpAndSettle();
      expect(repo.marked, [1]);
      expect(find.text('order-abc'), findsOneWidget);
    });

    testWidgets('an order row without an order id opens the order list', (
      tester,
    ) async {
      final repo = await _pump(tester);
      await tester.tap(find.text('أكمل الدفع'));
      await tester.pumpAndSettle();
      expect(repo.marked, [2]);
      expect(find.text('orders-list'), findsOneWidget);
    });

    testWidgets('a product alert opens its product when it has an id', (
      tester,
    ) async {
      final repo = await _pump(tester);
      await tester.tap(find.text('انخفاض السعر'));
      await tester.pumpAndSettle();
      expect(repo.marked, [3]);
      expect(find.text('product-9'), findsOneWidget);
    });

    testWidgets('a product alert without an id is only marked read', (
      tester,
    ) async {
      final repo = await _pump(tester);
      await tester.tap(find.text('عاد للمخزون'));
      await tester.pumpAndSettle();
      expect(repo.marked, isEmpty, reason: 'already read');
      expect(find.byType(NotificationsScreen), findsOneWidget);

      await tester.tap(find.text('كوبون جديد لك'));
      await tester.pumpAndSettle();
      expect(repo.marked, [6]);
      expect(find.byType(NotificationsScreen), findsOneWidget);
    });

    testWidgets('the unread dot goes away once the row is read', (
      tester,
    ) async {
      await _pump(tester, items: [_n(1, 'store.new_product', title: 'متجر')]);
      expect(find.byKey(NotificationCard.unreadDotKey), findsOneWidget);
      await tester.tap(find.text('متجر'));
      await tester.pumpAndSettle();
      expect(find.byKey(NotificationCard.unreadDotKey), findsNothing);
    });

    testWidgets('«تعليم الكل كمقروء» reads every row', (tester) async {
      final repo = await _pump(tester);
      await tester.tap(find.text(ShopStrings.markAllRead));
      await tester.pumpAndSettle();
      expect(repo.allMarked, 1);
      expect(find.byKey(NotificationCard.unreadDotKey), findsNothing);
      expect(find.text(ShopStrings.markAllRead), findsNothing);
    });
  });

  group('refresh', () {
    testWidgets('pulling down loads the list again', (tester) async {
      final repo = await _pump(tester);
      expect(repo.lists, 1);
      await tester.fling(
        find.byKey(const ValueKey('notification-list-all')),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();
      expect(repo.lists, 2);
    });

    testWidgets('an empty tab can be pulled too', (tester) async {
      final repo = await _pump(tester, items: const []);
      await tester.fling(
        find.byType(ListView).first,
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();
      expect(repo.lists, 2);
    });
  });

  group('sample data', () {
    testWidgets('«كوبوناتي» shows «تجريبي» coupons, other tabs none', (
      tester,
    ) async {
      await _pump(tester, items: [_n(1, 'order.paid')]);
      expect(find.byType(SampleBadge), findsNothing);
      await _openTab(tester, NotificationTab.orders);
      expect(find.byType(SampleBadge), findsNothing);
      await _openTab(tester, NotificationTab.coupons);
      expect(find.text(NotificationStrings.couponsSampleTitle), findsOneWidget);
      expect(find.byType(CouponCard), findsNWidgets(sampleCoupons.length));
      // One badge on the header and one on every sample coupon.
      expect(find.byType(SampleBadge), findsNWidgets(sampleCoupons.length + 1));
      expect(find.text('تجريبي'), findsNWidgets(sampleCoupons.length + 1));
      await _openTab(tester, NotificationTab.productAlerts);
      expect(find.byType(SampleBadge), findsNothing);
    });

    testWidgets('a real coupon notification is listed above the samples', (
      tester,
    ) async {
      await _pump(tester);
      await _openTab(tester, NotificationTab.coupons);
      expect(find.text('كوبون جديد لك'), findsOneWidget);
      expect(find.byType(NotificationCard), findsOneWidget);
      expect(
        tester.getTopLeft(find.byType(NotificationCard)).dy,
        lessThan(tester.getTopLeft(find.byType(SampleCouponsHeader)).dy),
      );
    });

    testWidgets('the sample strip shows only on a sample repository', (
      tester,
    ) async {
      await _pump(tester);
      expect(find.byType(MockBanner), findsNothing);
      await _pump(tester, sample: true);
      expect(find.byType(MockBanner), findsOneWidget);
    });
  });
}
