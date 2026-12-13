import '../../core/l10n/notification_strings.dart';
import '../../data/models/commerce_models.dart';

/// What a notification is about, from its `event_key`.
///
/// BACKEND: MISSING a type or category field on `BuyerNotification`: the
/// resource has only `event_key`, so the app classifies by its prefix
/// (`order.*`, `payment.*`, `checkout.*` → orders; `product.price_drop`,
/// `product.back_in_stock` → product alerts; `*coupon*` → coupons). The
/// server sends no coupon notification yet.
enum NotificationKind { order, coupon, productAlert, other }

NotificationKind notificationKindOf(String eventKey) {
  final key = eventKey.toLowerCase();
  if (key.contains('coupon') || key.contains('voucher')) {
    return NotificationKind.coupon;
  }
  if (key.startsWith('product.') || key.startsWith('product_')) {
    return NotificationKind.productAlert;
  }
  if (RegExp(r'^(order|payment|checkout|delivery|refund|return)([._]|$)')
      .hasMatch(key)) {
    return NotificationKind.order;
  }
  return NotificationKind.other;
}

/// The four inner tabs, in display order.
enum NotificationTab {
  all(NotificationStrings.tabAll),
  orders(NotificationStrings.tabOrders),
  coupons(NotificationStrings.tabCoupons),
  productAlerts(NotificationStrings.tabProductAlerts);

  const NotificationTab(this.label);

  final String label;

  bool accepts(NotificationKind kind) => switch (this) {
    NotificationTab.all => true,
    NotificationTab.orders => kind == NotificationKind.order,
    NotificationTab.coupons => kind == NotificationKind.coupon,
    NotificationTab.productAlerts => kind == NotificationKind.productAlert,
  };

  /// [items] that belong on this tab, in their original (newest first) order.
  List<AppNotification> filter(List<AppNotification> items) => [
    for (final item in items)
      if (accepts(notificationKindOf(item.eventKey))) item,
  ];
}
