import '../format/price_format.dart';

/// Copy for the «المفضلات» tab (strip, filters, rows, alerts, stores, guest).
abstract final class FavoritesStrings {
  static const title = 'المفضلات';
  static const tabFavorites = 'المفضلات';
  static const tabAlerts = 'التنبيهات';
  static const tabStores = 'المتاجر المتابعة';
  static const tabHistory = 'سجل التصفح';
  static const tabSemantics = 'تبويب';

  // Filter bar.
  static const searchHint = 'البحث في المفضلات';
  static const searchTooltip = 'البحث في المفضلات';
  static const clearSearch = 'مسح البحث';
  static const chipPrice = 'السعر';
  static const chipCategory = 'الفئة';
  static const chipSort = 'الترتيب';
  static const sortNewest = 'الأحدث';
  static const sortPriceLow = 'الأقل سعراً';
  static const sortPriceHigh = 'الأعلى سعراً';
  static const categoryAll = 'الكل';
  static const categoryLoading = 'جارٍ تحميل فئات بعض المنتجات…';
  static const filteredEmpty = 'لا توجد منتجات مطابقة';
  static const clearFilter = 'إزالة التصفية';

  static String priceRange(int? min, int? max) {
    if (min != null && max != null) {
      return '${formatSypDigits(min)}–${formatSypDigits(max)}';
    }
    if (min != null) return 'من ${formatSypDigits(min)}';
    return 'حتى ${formatSypDigits(max ?? 0)}';
  }

  // Row card.
  static const droppedFrom = 'منخفض من:';
  static const quantity = 'الكمية';
  static const addToCart = 'إضافة إلى السلة';
  static const unavailable = 'غير متوفر';
  static const more = 'المزيد';
  static const menuSimilar = 'منتجات مشابهة';
  static const menuShare = 'مشاركة';
  static const menuDelete = 'حذف';
  static const similarEmpty = 'لا توجد منتجات مشابهة حالياً';

  // Empty state and suggestions.
  static const emptyTitle = 'المس القلب';
  static const emptyBody =
      'احتفظ بكل ما يعجبك في مكان واحد؛ وتلقَّ إشعارات عن أي خصومات على مفضلاتك.';
  static const forYou = 'مقترحات لك';

  // Alerts tab.
  static const alertsNote =
      'التنبيهات محفوظة على هذا الجهاز فقط ولن تصلك إشعارات قبل ربط الحساب (غير مدعوم)';
  static const alertPriceDrop = 'تنبيه انخفاض السعر';
  static const alertBackInStock = 'تنبيه عودة التوفر';
  static const alertsDeleted = 'تم حذف التنبيهات';
  static const alertDeleted = 'تم حذف التنبيه';
  static const deleteAlerts = 'حذف التنبيهات';
  static const removeAlert = 'إلغاء التنبيه';
  static const inStockNow = 'متوفر الآن';
  static const outOfStock = 'غير متوفر حالياً';
  static const productFailed = 'تعذّر تحميل المنتج';
  static const alertsEmptyTitle = 'لا توجد تنبيهات';
  static const alertsEmptyBody =
      'اضغط «نبّهني» في صفحة المنتج لتتابع انخفاض السعر أو عودة التوفر.';

  // Followed stores tab.
  static const storesNote =
      'المتاجر المتابعة محفوظة على هذا الجهاز فقط والمزامنة مع الحساب غير مدعومة. شعار المتجر غير متوفر من الخادم (غير مدعوم).';
  static const storesNoteAccount =
      'شعار المتجر غير متوفر من الخادم (غير مدعوم).';
  static const accountLoadFailed = 'تعذّر تحميل المفضلات من حسابك.';
  static const retry = 'إعادة المحاولة';
  static const storesModeStores = 'المتاجر';
  static const storesModeProducts = 'المنتجات';
  static const storeProductsNote =
      'منتجات المتاجر المتابعة مأخوذة من صفحة كل متجر (أول 20 منتجاً). القائمة المجمّعة من الحساب غير مدعومة.';
  static String storeProductsSkipped(int count) =>
      '$count من المتاجر محفوظة بلا رابط فلم تُعرض منتجاتها (غير مدعوم).';
  static const storeProductsEmpty = 'لا توجد منتجات من المتاجر المتابعة حالياً';
  static const unfollow = 'إلغاء المتابعة';
  static String unfollowTitle(String name) => 'إلغاء متابعة «$name»؟';
  static const unfollowBody = 'لن تصلك أخبار منتجات المتجر الجديدة.';
  static const storeFallback = 'متجر';
  static const storesEmptyTitle = 'لا تتابع أي متجر بعد';
  static const storesEmptyBody =
      'تابع متجرك المفضل لتصلك أخبار منتجاته الجديدة.';

  // History tab.
  static const deleteAll = 'حذف الكل';

  // Guest card.
  static const guestTitle = 'سجّل الدخول للحصول على تجربة أفضل!';
  static const guestTrack = 'تتبّع منتجاتك المفضلة';
  static const guestDrops = 'تلقَّ تنبيهات بالتخفيضات';
  static const guestDevices = 'مفضلاتك على كل أجهزتك';
  static const login = 'تسجيل الدخول';
}
