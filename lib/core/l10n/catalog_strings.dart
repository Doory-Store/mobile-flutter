/// Categories, listing, sort and filter copy (Trendyol-style). Formal MSA.
abstract final class CatalogStrings {
  static const unsupported = 'غير مدعوم';
  static const sort = 'الفرز';

  /// MD-52: the sort chip and sheet title on the categories listing.
  static const listingSort = 'الترتيب';
  static const filter = 'فلترة';
  static const clear = 'مسح';
  static const clearFilters = 'مسح الفلاتر';
  static const apply = 'تطبيق';
  static const showResults = 'عرض النتائج';
  static String showResultsCount(int count) => 'عرض النتائج ($count)';
  static const moreFilters = 'مزيد من الفلاتر';
  static const price = 'السعر';
  static const category = 'الفئة';

  /// MD-54: the live «الفئات» group of the categories filter screen.
  static const categories = 'الفئات';

  /// MD-55: «الكل» = the category the shopper entered, with no sub-category.
  static const categoriesAll = 'الكل';

  static const brand = 'الماركة';
  static const allBrands = 'كل الماركات';

  /// MD-64: shown on top of the brand list once the server cap is reached.
  static String brandLimit(int max) => 'يمكن اختيار $max ماركة كحد أقصى';

  /// MD-64: «الكل» clears one feature group; the cap note for all groups.
  static const featureAll = 'الكل';
  static String featureLimit(int max) =>
      'يمكن اختيار $max خياراً كحد أقصى من المواصفات';
  static const minPrice = 'الحد الأدنى';
  static const maxPrice = 'الحد الأقصى';
  static const close = 'إغلاق';

  static const sortRelevance = 'الأنسب';
  static const sortBestSelling = 'الأكثر مبيعاً';
  static const sortFavorites = 'المفضلة';
  static const sortNewest = 'وصل حديثاً';
  static const sortMostRated = 'الأكثر تقييماً';
  static const sortPriceHigh = 'الأعلى سعراً';
  static const sortPriceLow = 'الأقل سعراً';

  static const gender = 'الجنس';
  static const promo = 'منتجات ترويجية';
  static const campaign = 'الحملات';
  static const size = 'المقاس';
  static const color = 'اللون';
  static const discounted = 'منتجات مُخفضة';
  static const productType = 'تصنيف المنتج';
}
