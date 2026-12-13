/// Notifications screen copy (MD-41).
abstract final class NotificationStrings {
  static const tabAll = 'الكل';
  static const tabOrders = 'طلباتي';
  static const tabCoupons = 'كوبوناتي';
  static const tabProductAlerts = 'تنبيهات المنتجات';

  static const emptyAllTitle = 'لا توجد إشعارات';
  static const emptyAllBody =
      'ستصلك هنا تحديثات طلباتك وكوبوناتك وتنبيهات المنتجات.';
  static const emptyOrdersTitle = 'لا توجد إشعارات للطلبات';
  static const emptyOrdersBody =
      'سنخبرك هنا بكل جديد عن طلباتك: تأكيد الطلب والتوصيل والتسليم.';
  static const emptyCouponsTitle = 'لا توجد كوبونات حاليًا';
  static const emptyCouponsBody = 'عندما تحصل على كوبون جديد سيظهر هنا.';
  static const emptyProductAlertsTitle = 'لا توجد تنبيهات للمنتجات';
  static const emptyProductAlertsBody =
      'فعّل تنبيه السعر أو التوفر على أي منتج، وسنخبرك هنا عند انخفاض سعره أو عودته للمخزون.';

  static const couponsSampleTitle = 'كوبونات متاحة لك';
  static const couponsSampleNote =
      'هذه كوبونات تجريبية حتى يوفّر الخادم قائمة كوبوناتك.';

  static const now = 'الآن';

  static String minutesAgo(int n) =>
      'منذ ${_unit(n, 'دقيقة', 'دقيقتين', 'دقائق')}';
  static String hoursAgo(int n) => 'منذ ${_unit(n, 'ساعة', 'ساعتين', 'ساعات')}';
  static String daysAgo(int n) => 'منذ ${_unit(n, 'يوم', 'يومين', 'أيام')}';

  /// Arabic number agreement for 1, 2, 3–10 (plural) and 11+ (singular).
  static String _unit(int n, String one, String two, String few) {
    if (n == 1) return one;
    if (n == 2) return two;
    if (n <= 10) return '$n $few';
    return '$n $one';
  }

  static const unreadSemantics = 'إشعار غير مقروء';
}
