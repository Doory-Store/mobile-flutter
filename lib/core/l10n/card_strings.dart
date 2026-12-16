/// Product card copy (Trendyol-style card, Doory web order). Formal MSA.
abstract final class CardStrings {
  static const verified = 'علامة تجارية موثّقة';

  // PDP social-proof ticker (product detail, unchanged by MD-59).
  static const viewersLead = 'شاهده ';
  static String viewersTail(int hours) => ' شخصاً خلال آخر $hours ساعة';
  static String viewers(int count, int hours) =>
      '$viewersLead$count${viewersTail(hours)}';

  /// MD-59 card line from `viewer_activity`: «1.2 ألف شاهدوه خلال 24 ساعة».
  static String cardViewers(String count, int hours) =>
      '$count شاهدوه خلال $hours ساعة';

  static String reviewCount(int count) => '($count)';
  static const photoReviews = 'تقييمات بالصور';

  static String discountBadge(int percent) => '\u2066-$percent%\u2069';
  static String instead(String oldPrice, int percent) =>
      'بدلًا من $oldPrice، خصم $percent%';

  /// Placeholder favorites count on the PDP ticker (BACKEND: MISSING). MD-59
  /// removed the listing-card and «مقترحات لك» purchase samples.
  static const sampleFavoritesCount = 25;

  /// «25 شخصاً أضافوه إلى المفضلة».
  static String favoritedBy(int count) => '$count شخصاً أضافوه إلى المفضلة';

  // Card «إضافة إلى السلة» (MD-23, Trendyol listing strings).
  static const addToCart = 'إضافة إلى السلة';
  static const inCart = 'في السلة';
  static const outOfStock = 'غير متوفر';
  static const addedToCart = 'تمت الإضافة إلى السلة';
  static const goToCart = 'الذهاب للسلة';
  static const addToCartFailed = 'حدث خطأ عند إضافة المنتج إلى سلة المشتريات.';
  static const addToCartUnsupported =
      'غير مدعوم: هذا منتج تجريبي بلا خيار حقيقي، فلا يُضاف إلى السلة.';
}
