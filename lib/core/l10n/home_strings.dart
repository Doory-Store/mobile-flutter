/// Home tab copy for the Trendyol layout (MD-27).
abstract final class HomeStrings {
  static const brandsTitle = 'تسوق حسب الماركة';
  static const dealsTitle = 'عروض اليوم';
  static const bundlesTitle = 'مجموعات للتصفح';
  static const feedTitle = 'أشياء قد تعجبك';
  static const sample = 'تجريبي';
  static const sampleSemantics = 'بيانات تجريبية';
  static const brandsPage = 'الماركات';
  static const categoriesFailed = 'تعذّر تحميل الفئات';
  static const productsFailed = 'تعذّر تحميل المنتجات';
  static const sampleBanner = 'هذا إعلان تجريبي';
  static const shopNow = 'تسوق الآن';

  /// Sample banners drawn in code while `banners[]` is empty on the server:
  /// (headline, subline).
  static const sampleBanners = <(String, String)>[
    ('عروض دوري اليوم', 'خصومات على منتجات مختارة'),
    ('توصيل سريع داخل حمص', 'من المتجر إلى باب بيتك'),
    ('أشهر المتاجر اللي تحبّها', 'كل متاجر حمص في مكان واحد'),
    ('وفّر أكثر مع دوري', 'أسعار أقل كل يوم'),
  ];

  static String bundleTitle(String name) => 'مجموعة $name';
  static String bundleCount(int count) => '$count منتجات';
  static String fromPrice(String price) => 'ابتداءً من $price';
  static String dealEndsIn(int hours, int minutes) =>
      'ينتهي العرض خلال $hours ساعة و$minutes دقيقة';
  static String bannerOf(int index, int total) => 'إعلان $index من $total';
  static String brandSemantics(String name, int count) =>
      '$name، علامة تجارية، $count منتج';
  static String categorySemantics(String name) => '$name، فئة';
  static String bundleSemantics(String name, int count) =>
      'مجموعة $name، $count منتجات';
  static String days(int count) => '$count يوم';
}
