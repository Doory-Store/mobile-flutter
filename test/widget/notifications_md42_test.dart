// MD-42: full-width notification tabs, sample order notifications and
// order notifications opening the order details page.
import 'package:doory_mobile/app/router.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/core/widgets/sample_badge.dart';
import 'package:doory_mobile/data/mock/sample_order_notices.dart';
import 'package:doory_mobile/data/models/commerce_models.dart';
import 'package:doory_mobile/data/repositories/commerce/commerce_contracts.dart';
import 'package:doory_mobile/data/repositories/commerce/commerce_providers.dart';
import 'package:doory_mobile/features/notifications/notification_card.dart';
import 'package:doory_mobile/features/notifications/notification_kind.dart';
import 'package:doory_mobile/features/notifications/notifications_screen.dart';
import 'package:doory_mobile/features/notifications/sample_coupons.dart';
import 'package:doory_mobile/features/orders/order_detail_screen.dart';
import 'package:doory_mobile/features/orders/order_widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class _FakeNotifications implements NotificationRepository {
  _FakeNotifications(this.items);

  List<AppNotification> items;
  final marked = <int>[];

  @override
  bool get isSample => false;

  @override
  Future<List<AppNotification>> list() async => items;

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
  Future<List<AppNotification>> markAllRead() async => items;

  @override
  Future<NotificationPreferences> preferences() async =>
      const NotificationPreferences();

  @override
  Future<NotificationPreferences> updatePreferences(
    NotificationPreferences next,
  ) async => next;
}

class _FakeOrders implements OrderRepository {
  final details = <String>[];

  @override
  bool get isSample => false;

  @override
  Future<List<OrderListItem>> list() async => const [];

  @override
  Future<OrderDetail?> detail(String publicId) async {
    details.add(publicId);
    return OrderDetail.fromJson({
      'public_id': publicId,
      'store_name': 'متجر حقيقي',
      'status': 'preparing',
      'status_label_ar': 'قيد التجهيز',
      'items_total_syp': 10000,
      'lines': [],
      'status_history': [],
    });
  }
}

const _liveId = '9d8c7b6a-5f4e-4d3c-8b2a-1f0e9d8c7b6a';

AppNotification _live(
  int id,
  String key,
  String title, {
  String body = 'نص',
  String? order,
  Duration ago = const Duration(minutes: 20),
}) => AppNotification(
  id: id,
  eventKey: key,
  title: title,
  body: body,
  createdAt: DateTime.now().subtract(ago),
  orderPublicId: order,
);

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

class _Harness {
  _Harness(this.notifications, this.orders);

  final _FakeNotifications notifications;
  final _FakeOrders orders;
}

Future<_Harness> _pump(
  WidgetTester tester, {
  List<AppNotification> items = const [],
  Size size = const Size(390, 844),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final notifications = _FakeNotifications(items);
  final orders = _FakeOrders();
  final router = GoRouter(
    initialLocation: '/notifications',
    routes: [
      GoRoute(
        path: '/notifications',
        builder: (_, _) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/orders',
        builder: (_, _) => const Scaffold(body: Text('orders-list')),
        routes: [
          GoRoute(
            path: ':id',
            builder: (_, state) =>
                OrderDetailScreen(publicId: state.pathParameters['id']!),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        notificationRepositoryProvider.overrideWithValue(notifications),
        orderRepositoryProvider.overrideWithValue(orders),
        sampleCouponsProvider.overrideWithValue(const []),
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
  return _Harness(notifications, orders);
}

Future<void> _openTab(WidgetTester tester, NotificationTab tab) async {
  await tester.tap(find.byKey(ValueKey('notification-tab-${tab.name}')));
  await tester.pumpAndSettle();
}

SampleOrderNotice _sample(String eventKey) =>
    sampleOrderNotices.firstWhere((n) => n.eventKey == eventKey);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _ensureCairo();
  });

  group('tabs across the full width', () {
    for (final width in [360.0, 390.0]) {
      testWidgets('four equal tabs, no overflow at ${width.toInt()} dp', (
        tester,
      ) async {
        await _pump(tester, size: Size(width, 800));
        expect(tester.takeException(), isNull);
        final bar = tester.widget<TabBar>(
          find.byKey(const ValueKey('notification-tabs')),
        );
        expect(bar.isScrollable, isFalse);
        expect(bar.indicatorColor, isNotNull);
        // Each tab gets an equal quarter of the width (RTL: «الكل» is the
        // right-most quarter). MD-53: «تنبيهات المنتجات» is no longer kept
        // inside its quarter (it keeps its full size and a 12dp margin from
        // the left edge, and may reach into the free space beside
        // «كوبوناتي»); every label stays on screen and labels do not overlap.
        final cell = width / 4;
        for (var i = 0; i < NotificationTab.values.length; i++) {
          final tab = NotificationTab.values[i];
          final right = width - i * cell;
          final left = right - cell;
          final center = tester.getCenter(
            find.byKey(ValueKey('notification-tab-${tab.name}')),
          );
          expect(center.dx, closeTo(left + cell / 2, 1), reason: tab.label);
          final label = tester.getRect(find.text(tab.label));
          expect(label.left, greaterThanOrEqualTo(0), reason: tab.label);
          expect(label.right, lessThanOrEqualTo(width), reason: tab.label);
          if (tab == NotificationTab.productAlerts) {
            expect(label.left, greaterThanOrEqualTo(12), reason: tab.label);
          }
          if (i > 0) {
            // RTL: tab i is to the left of tab i - 1.
            final previous = tester.getRect(
              find.text(NotificationTab.values[i - 1].label),
            );
            expect(
              label.right,
              lessThanOrEqualTo(previous.left),
              reason: tab.label,
            );
          }
        }
      });
    }
  });

  group('sample order notifications', () {
    test('four samples: confirmed, shipped, out for delivery, delivered', () {
      expect(sampleOrderNotices.map((n) => n.eventKey).toSet(), {
        'order.confirmed',
        'order.shipped',
        'order.out_for_delivery',
        'order.delivered',
      });
      for (final n in sampleOrderNotices) {
        expect(notificationKindOf(n.eventKey), NotificationKind.order);
        expect(n.orderNumber, matches(RegExp(r'^[0-9A-F]{8}$')));
        expect(n.body, contains('#${n.orderNumber}'));
        expect(isSampleOrderId(n.publicId), isTrue);
        expect(n.notificationId, isNegative);
      }
      expect(isSampleOrderId(_liveId), isFalse);
    });

    testWidgets('in «طلباتي» and «الكل» with the badge, next to live rows', (
      tester,
    ) async {
      await _pump(
        tester,
        items: [
          _live(1, 'order.paid', 'دفع حقيقي', ago: const Duration(minutes: 20)),
          _live(2, 'product.price_drop', 'انخفاض السعر'),
        ],
      );
      // «الكل»: 4 samples + 2 live, newest first.
      expect(find.byType(NotificationCard), findsNWidgets(6));
      expect(find.byType(SampleBadge), findsNWidgets(4));
      final titles = [
        'تم تأكيد طلبك', // 8 min
        'دفع حقيقي', // 20 min
        'طلبك خرج للتوصيل', // 35 min
        'تم شحن طلبك', // 3 h
        'تم تسليم طلبك', // 1 day
      ];
      final ys = [for (final t in titles) tester.getTopLeft(find.text(t)).dy];
      for (var i = 1; i < ys.length; i++) {
        expect(ys[i], greaterThan(ys[i - 1]), reason: titles[i]);
      }

      await _openTab(tester, NotificationTab.orders);
      expect(find.byType(NotificationCard), findsNWidgets(5));
      expect(find.byType(SampleBadge), findsNWidgets(4));
      expect(find.text('دفع حقيقي'), findsOneWidget);
      expect(find.text('انخفاض السعر'), findsNothing);
      final live = find.ancestor(
        of: find.text('دفع حقيقي'),
        matching: find.byType(NotificationCard),
      );
      expect(
        find.descendant(of: live, matching: find.byType(SampleBadge)),
        findsNothing,
      );

      await _openTab(tester, NotificationTab.productAlerts);
      expect(find.byType(SampleBadge), findsNothing);
    });
  });

  group('order notification → order details', () {
    final cases = {
      'order.confirmed': 'تم التأكيد',
      'order.shipped': 'تم الشحن',
      'order.out_for_delivery': 'خرج للتوصيل',
      'order.delivered': 'تم التسليم',
    };
    for (final entry in cases.entries) {
      testWidgets('sample ${entry.key} opens its sample order «تجريبي»', (
        tester,
      ) async {
        final h = await _pump(tester);
        final n = _sample(entry.key);
        await tester.tap(find.text(n.title));
        await tester.pumpAndSettle();
        expect(find.byType(OrderDetailScreen), findsOneWidget);
        expect(find.text('orders-list'), findsNothing);
        final pill = tester.widget<OrderStatusPill>(
          find.byType(OrderStatusPill),
        );
        expect(pill.status, n.status);
        expect(pill.label, entry.value);
        expect(
          find.byKey(const ValueKey('order-sample-badge')),
          findsOneWidget,
        );
        expect(find.text(n.orderNumber), findsOneWidget);
        expect(find.text(n.storeName), findsOneWidget);
        expect(h.orders.details, isEmpty, reason: 'no live lookup');
        expect(h.notifications.marked, isEmpty, reason: 'never sent');
      });
    }

    testWidgets('a sample is marked read on the device', (tester) async {
      await _pump(tester);
      final n = _sample('order.confirmed');
      final card = find.byKey(ValueKey('notification-${n.notificationId}'));
      expect(
        find.descendant(
          of: card,
          matching: find.byKey(NotificationCard.unreadDotKey),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text(n.title));
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.byType(OrderDetailScreen))).pop();
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: card,
          matching: find.byKey(NotificationCard.unreadDotKey),
        ),
        findsNothing,
      );
    });

    testWidgets('a live order_public_id loads the live order details', (
      tester,
    ) async {
      final h = await _pump(
        tester,
        items: [_live(7, 'order.paid', 'طلب حقيقي', order: _liveId)],
      );
      await tester.tap(find.text('طلب حقيقي'));
      await tester.pumpAndSettle();
      expect(h.notifications.marked, [7]);
      expect(h.orders.details, [_liveId]);
      expect(find.byType(OrderDetailScreen), findsOneWidget);
      expect(find.text('متجر حقيقي'), findsOneWidget);
      expect(find.byKey(const ValueKey('order-sample-badge')), findsNothing);
    });

    testWidgets('an order id written in the text opens its details', (
      tester,
    ) async {
      final h = await _pump(
        tester,
        items: [
          _live(8, 'order.paid', 'رقم في النص', body: 'طلبك $_liveId جاهز'),
        ],
      );
      await tester.tap(find.text('رقم في النص'));
      await tester.pumpAndSettle();
      expect(h.orders.details, [_liveId]);
      expect(find.byType(OrderDetailScreen), findsOneWidget);
    });

    testWidgets('a live order row with no id keeps the order-list fallback', (
      tester,
    ) async {
      await _pump(tester, items: [_live(9, 'order.paid', 'بدون رقم')]);
      await tester.tap(find.text('بدون رقم'));
      await tester.pumpAndSettle();
      expect(find.text('orders-list'), findsOneWidget);
    });

    test('sample order pages open for guests, live ones still need login', () {
      for (final n in sampleOrderNotices) {
        expect(requiresAccount('/orders/${n.publicId}'), isFalse);
      }
      expect(requiresAccount('/orders/$_liveId'), isTrue);
      expect(requiresAccount('/orders'), isTrue);
    });

    test('sample order timeline stops at the notification status', () {
      for (final n in sampleOrderNotices) {
        final detail = sampleOrderDetail(n.publicId)!;
        expect(detail.summary.status, n.status);
        expect(detail.summary.statusLabel, n.statusLabel);
        expect(detail.summary.shortId, n.orderNumber);
        expect(detail.history.last.toStatus, n.status);
        expect(detail.lines, isNotEmpty);
      }
      expect(sampleOrderDetail(_liveId), isNull);
    });
  });
}
