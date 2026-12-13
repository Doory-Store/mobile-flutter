import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/doory_strings.dart';
import '../../core/l10n/notification_strings.dart';
import '../../core/l10n/shop_strings.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/widgets/chrome.dart';
import '../../core/widgets/ui_kit.dart';
import '../../data/mock/sample_order_notices.dart';
import '../../data/models/commerce_models.dart';
import '../../data/repositories/commerce/commerce_providers.dart';
import '../account/account_providers.dart';
import 'notification_card.dart';
import 'notification_kind.dart';
import 'sample_coupons.dart';
import 'sample_order_notifications.dart';

/// Notifications (MD-41, Trendyol style): four inner tabs, white page, orange
/// accent, pull to refresh.
///
/// BACKEND per tab (details in BACKEND_HOOKS.md → «Notifications — MD-41»):
/// - «الكل»: AVAILABLE `GET /notifications` (`id`, `event_key`, `title`,
///   `body`, `read_at`, `created_at`; page/per_page; newest first).
/// - «طلباتي»: AVAILABLE, the `order.*` / `payment.*` / `checkout.*` events of
///   the same list. MISSING `order_public_id` on the row (tap opens the list
///   unless an order id is found in the text). Plus four sample order
///   notifications with the «تجريبي» badge (MD-42) that open sample orders.
/// - «كوبوناتي»: MISSING (no coupon list, no coupon event): sample coupons with
///   the «تجريبي» badge, plus any real `*coupon*` notification.
/// - «تنبيهات المنتجات»: AVAILABLE, `product.price_drop` and
///   `product.back_in_stock`. MISSING `product_id` on the row.
/// - Read state: AVAILABLE `read_at` and `POST /notifications/{id}/read`.
///   MISSING mark-all-read and unread-count endpoints.
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(notificationsProvider);
    final unread = ref.watch(unreadNotificationsProvider);
    final samples = ref.watch(sampleOrderNotificationsProvider);
    final sampleReads = ref.watch(sampleNotificationReadsProvider);
    final unreadSamples = [
      for (final s in samples)
        if (!s.isRead && !sampleReads.contains(s.id)) s.id,
    ];
    return DefaultTabController(
      length: NotificationTab.values.length,
      child: Scaffold(
        backgroundColor: DooryColors.surface,
        appBar: AppBar(
          backgroundColor: DooryColors.surface,
          surfaceTintColor: Colors.transparent,
          scrolledUnderElevation: 0,
          title: const Text(ShopStrings.notifications),
          actions: [
            if (unread > 0 || unreadSamples.isNotEmpty)
              TextButton(
                onPressed: () {
                  ref
                      .read(sampleNotificationReadsProvider.notifier)
                      .markAll(unreadSamples);
                  if (unread > 0) {
                    ref.read(notificationsProvider.notifier).markAllRead();
                  }
                },
                child: const Text(ShopStrings.markAllRead),
              ),
            IconButton(
              tooltip: ShopStrings.notificationSettings,
              icon: const Icon(Icons.tune),
              onPressed: () => context.push('/settings'),
            ),
          ],
          bottom: const _NotificationTabBar(),
        ),
        body: async.when(
          loading: () => const ListSkeleton(height: 72),
          error: (error, stack) => StatusMessage(
            title: DooryStrings.unavailable,
            actionLabel: DooryStrings.retry,
            onAction: () => ref.invalidate(notificationsProvider),
          ),
          data: (items) {
            final merged = _withSamples(items, samples, sampleReads);
            return TabBarView(
              children: [
                for (final tab in NotificationTab.values)
                  _NotificationList(tab: tab, items: merged),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The server rows plus the sample order notifications (read ones on this
/// device shown read), newest first; ties keep the server row first.
List<AppNotification> _withSamples(
  List<AppNotification> items,
  List<AppNotification> samples,
  Set<int> sampleReads,
) {
  if (samples.isEmpty) return items;
  final now = DateTime.now();
  final all = [
    ...items,
    for (final s in samples) sampleReads.contains(s.id) ? s.markRead(now) : s,
  ];
  final order = {for (var i = 0; i < all.length; i++) all[i]: i};
  int stamp(AppNotification n) => n.createdAt?.millisecondsSinceEpoch ?? 0;
  all.sort((a, b) {
    final byTime = stamp(b).compareTo(stamp(a));
    return byTime != 0 ? byTime : order[a]!.compareTo(order[b]!);
  });
  return all;
}

final _uuid = RegExp(
  r'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}',
);

/// The order a notification is about: `order_public_id` when the server sends
/// it, else an order id written in its title or body.
String? notificationOrderId(AppNotification item) {
  final id = item.orderPublicId;
  if (id != null && id.isNotEmpty) return id;
  return _uuid.firstMatch('${item.title} ${item.body}')?.group(0);
}

/// Marks [item] read and opens what it is about: its order details (the order
/// list only for a live row with no order id at all), or its product.
///
/// A sample order notification (MD-42) is marked read on this device only
/// and opens its sample order on the same details route.
void openNotification(
  BuildContext context,
  WidgetRef ref,
  AppNotification item,
) {
  final order = notificationOrderId(item);
  if (order != null && isSampleOrderId(order)) {
    ref.read(sampleNotificationReadsProvider.notifier).markRead(item.id);
    context.push('/orders/$order');
    return;
  }
  if (!item.isRead) {
    ref.read(notificationsProvider.notifier).markRead(item.id);
  }
  if (order != null) {
    context.push('/orders/$order');
    return;
  }
  switch (notificationKindOf(item.eventKey)) {
    case NotificationKind.order:
      context.push('/orders');
    case NotificationKind.productAlert:
      final product = item.productId;
      if (product != null) pushProduct(context, '$product');
    case NotificationKind.coupon:
    case NotificationKind.other:
      break;
  }
}

class _NotificationList extends ConsumerWidget {
  const _NotificationList({required this.tab, required this.items});

  final NotificationTab tab;
  final List<AppNotification> items;

  Future<void> _refresh(WidgetRef ref) async {
    try {
      ref.invalidate(notificationsProvider);
      await ref.read(notificationsProvider.future);
    } catch (_) {
      // The screen shows the error state itself.
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visible = tab.filter(items);
    final coupons = tab == NotificationTab.coupons
        ? ref.watch(sampleCouponsProvider)
        : const <BuyerCoupon>[];
    final sample = ref.watch(notificationRepositoryProvider).isSample;
    if (visible.isEmpty && coupons.isEmpty) {
      return RefreshIndicator(
        color: DooryColors.primaryStrong,
        onRefresh: () => _refresh(ref),
        child: LayoutBuilder(
          builder: (context, constraints) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              SizedBox(
                height: constraints.maxHeight,
                child: _TabEmptyState(tab: tab),
              ),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      color: DooryColors.primaryStrong,
      onRefresh: () => _refresh(ref),
      child: ListView(
        key: ValueKey('notification-list-${tab.name}'),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (sample) const MockBanner(),
          for (var i = 0; i < visible.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: DooryColors.border),
            NotificationCard(
              key: ValueKey('notification-${visible[i].id}'),
              item: visible[i],
              sample: isSampleOrderId(visible[i].orderPublicId ?? ''),
              onTap: () => openNotification(context, ref, visible[i]),
            ),
          ],
          if (coupons.isNotEmpty) ...[
            const SampleCouponsHeader(),
            for (final coupon in coupons) CouponCard(coupon: coupon),
            const SizedBox(height: 16),
          ],
        ],
      ),
    );
  }
}

class _TabEmptyState extends StatelessWidget {
  const _TabEmptyState({required this.tab});

  final NotificationTab tab;

  @override
  Widget build(BuildContext context) {
    final (icon, title, body) = switch (tab) {
      NotificationTab.all => (
        Icons.notifications_none,
        NotificationStrings.emptyAllTitle,
        NotificationStrings.emptyAllBody,
      ),
      NotificationTab.orders => (
        Icons.local_shipping_outlined,
        NotificationStrings.emptyOrdersTitle,
        NotificationStrings.emptyOrdersBody,
      ),
      NotificationTab.coupons => (
        Icons.local_offer_outlined,
        NotificationStrings.emptyCouponsTitle,
        NotificationStrings.emptyCouponsBody,
      ),
      NotificationTab.productAlerts => (
        Icons.trending_down,
        NotificationStrings.emptyProductAlertsTitle,
        NotificationStrings.emptyProductAlertsBody,
      ),
    };
    return Center(
      key: ValueKey('notification-empty-${tab.name}'),
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _EmptyIllustration(icon: icon),
            const SizedBox(height: 20),
            Text(
              title,
              textAlign: TextAlign.center,
              style: DooryTypography.shelf(context).copyWith(
                fontWeight: FontWeight.w700,
                color: DooryColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              body,
              textAlign: TextAlign.center,
              style: DooryTypography.body(context)
                  .copyWith(color: DooryColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

/// A soft orange disc with a white inner disc, the tab's icon and two small
/// confetti dots.
class _EmptyIllustration extends StatelessWidget {
  const _EmptyIllustration({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 140,
      height: 140,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 132,
            height: 132,
            decoration: const BoxDecoration(
              color: DooryColors.primarySubtle,
              shape: BoxShape.circle,
            ),
          ),
          Container(
            width: 92,
            height: 92,
            decoration: BoxDecoration(
              color: DooryColors.surface,
              shape: BoxShape.circle,
              border: Border.all(color: DooryColors.homeDealsPillBorder),
            ),
            child: Icon(icon, size: 44, color: DooryColors.primaryStrong),
          ),
          const PositionedDirectional(
            top: 10,
            start: 14,
            child: _Dot(size: 12, color: DooryColors.primaryStrong),
          ),
          const PositionedDirectional(
            bottom: 14,
            end: 10,
            child: _Dot(size: 16, color: DooryColors.tileTeal),
          ),
          const PositionedDirectional(
            top: 30,
            end: 4,
            child: _Dot(size: 8, color: DooryColors.homeDealsPillBorder),
          ),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

/// MD-53: the notifications tab bar.
///
/// «تنبيهات المنتجات» is the left-most tab (RTL). In an equal quarter it is
/// scaled down or sits against the left screen edge on narrow phones and with
/// larger text. Here no label is scaled: every label is laid out at its full
/// width (it may paint outside its own quarter, into the free space beside
/// its neighbour), and all four labels move right together by the smallest
/// amount that keeps «تنبيهات المنتجات» at least [_kEdgeMargin] from the left
/// edge. The quarters (tap areas) stay equal.
///
/// The stock label indicator is centred in its quarter, so it would not
/// follow a moved label. It is drawn transparent and the underline is painted
/// under the selected label instead, sliding between labels with the tab
/// animation.
class _NotificationTabBar extends StatefulWidget
    implements PreferredSizeWidget {
  const _NotificationTabBar();

  @override
  Size get preferredSize =>
      const Size.fromHeight(_kTabHeight + _kIndicatorWeight);

  @override
  State<_NotificationTabBar> createState() => _NotificationTabBarState();
}

// Same as the defaults of [Tab] and [TabBar.indicatorWeight] before MD-53
// (indicatorWeight is set to 3 below).
const double _kTabHeight = 46;
const double _kIndicatorWeight = 3;

/// Smallest gap kept between «تنبيهات المنتجات» and the left screen edge.
const double _kEdgeMargin = 12;

/// Gap kept between the right-most label and the right screen edge when the
/// shift would otherwise push it off.
const double _kRightMargin = 4;

TextStyle _notificationLabelStyle(BuildContext context) =>
    DooryTypography.labelStrong(context)
        .copyWith(fontSize: 13, fontWeight: FontWeight.w700);

TextStyle _notificationUnselectedLabelStyle(BuildContext context) =>
    DooryTypography.label(context).copyWith(fontSize: 13);

double _textWidth(BuildContext context, String text, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

/// How far (logical px) the four labels move to the right, for a bar of
/// [barWidth] at animation position [anim].
double _notificationLabelShift(
  BuildContext context,
  TabController controller,
  double barWidth,
) {
  final selected = _notificationLabelStyle(context);
  final unselected = _notificationUnselectedLabelStyle(context);
  final anim = controller.animation?.value ?? controller.index.toDouble();
  // Selection amount of each tab: 1 when fully selected, 0 when one or more
  // tabs away.
  double selection(int i) => (1 - (anim - i).abs()).clamp(0.0, 1.0);
  double width(int i) {
    final label = NotificationTab.values[i].label;
    final on = _textWidth(context, label, selected);
    final off = _textWidth(context, label, unselected);
    return off + (on - off) * selection(i);
  }

  final last = NotificationTab.values.length - 1;
  final quarter = barWidth / NotificationTab.values.length;
  // Centred in the left-most quarter.
  final alertsLeft = quarter / 2 - width(last) / 2;
  var shift = math.max(0.0, _kEdgeMargin - alertsLeft);
  // Keep «الكل» (right-most) on screen.
  final allRight = barWidth - quarter / 2 + width(0) / 2;
  shift = math.min(shift, math.max(0.0, barWidth - _kRightMargin - allRight));
  return shift;
}

class _NotificationTabBarState extends State<_NotificationTabBar> {
  final _overlayKey = GlobalKey();
  final _labelKeys = {
    for (final tab in NotificationTab.values) tab: GlobalKey(),
  };
  TabController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller = DefaultTabController.of(context);
  }

  Rect? _labelRect(NotificationTab tab, RenderBox overlay) {
    final box = _labelKeys[tab]!.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
    return topLeft & box.size;
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller!;
    return Stack(
      key: _overlayKey,
      fit: StackFit.passthrough,
      children: [
        TabBar(
          key: const ValueKey('notification-tabs'),
          // MD-42: the four tabs share the full width evenly.
          isScrollable: false,
          tabAlignment: TabAlignment.fill,
          labelColor: DooryColors.primaryStrong,
          unselectedLabelColor: DooryColors.textSecondary,
          indicatorColor: DooryColors.primaryStrong,
          // MD-53: painted below, under the (possibly moved) label.
          indicator: const BoxDecoration(),
          indicatorWeight: _kIndicatorWeight,
          indicatorSize: TabBarIndicatorSize.label,
          dividerColor: DooryColors.border,
          // MD-53: no label padding, so each quarter keeps its full width
          // for its label.
          labelPadding: EdgeInsets.zero,
          labelStyle: _notificationLabelStyle(context),
          unselectedLabelStyle: _notificationUnselectedLabelStyle(context),
          tabs: [
            for (final tab in NotificationTab.values)
              Tab(
                key: ValueKey('notification-tab-${tab.name}'),
                child: _NotificationTabLabel(tab, labelKey: _labelKeys[tab]!),
              ),
          ],
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: _NotificationUnderlinePainter(
                controller: controller,
                overlayKey: _overlayKey,
                labelRect: _labelRect,
                color: DooryColors.primaryStrong,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _NotificationUnderlinePainter extends CustomPainter {
  _NotificationUnderlinePainter({
    required this.controller,
    required this.overlayKey,
    required this.labelRect,
    required this.color,
  }) : super(repaint: controller.animation);

  final TabController controller;
  final GlobalKey overlayKey;
  final Rect? Function(NotificationTab tab, RenderBox overlay) labelRect;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final overlay = overlayKey.currentContext?.findRenderObject();
    if (overlay is! RenderBox) return;
    final tabs = NotificationTab.values;
    final anim = (controller.animation?.value ?? controller.index.toDouble())
        .clamp(0.0, (tabs.length - 1).toDouble());
    final from = anim.floor();
    final to = anim.ceil();
    final a = labelRect(tabs[from], overlay);
    final b = labelRect(tabs[to], overlay);
    if (a == null || b == null) return;
    final rect = Rect.lerp(a, b, anim - from)!;
    canvas.drawRect(
      Rect.fromLTWH(
        rect.left,
        size.height - _kIndicatorWeight,
        rect.width,
        _kIndicatorWeight,
      ),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_NotificationUnderlinePainter oldDelegate) =>
      oldDelegate.controller != controller || oldDelegate.color != color;
}

/// A notification tab label at its full width, moved right with the others
/// when «تنبيهات المنتجات» would come closer than [_kEdgeMargin] to the left
/// screen edge (MD-53).
class _NotificationTabLabel extends StatelessWidget {
  const _NotificationTabLabel(this.tab, {required this.labelKey});

  final NotificationTab tab;
  final GlobalKey labelKey;

  @override
  Widget build(BuildContext context) {
    final controller = DefaultTabController.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final barWidth = constraints.maxWidth * NotificationTab.values.length;
        return AnimatedBuilder(
          animation: controller.animation ?? controller,
          builder: (context, child) => Transform.translate(
            offset: Offset(
              _notificationLabelShift(context, controller, barWidth),
              0,
            ),
            child: child,
          ),
          child: OverflowBox(
            minWidth: 0,
            maxWidth: double.infinity,
            child: Text(tab.label, key: labelKey, maxLines: 1, softWrap: false),
          ),
        );
      },
    );
  }
}
