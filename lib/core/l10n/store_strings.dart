/// Store page copy (Trendyol-style store: home, products, reviews tabs).
abstract final class StoreStrings {
  // Header
  static const searchHint = 'البحث في المتجر';
  static const follow = 'تابع';
  static const following = 'متابَع';
  static const share = 'مشاركة';
  static const searchNeedsId =
      'البحث داخل المتجر غير متاح لهذا المتجر التجريبي (غير مدعوم).';

  // Tabs
  static const tabHome = 'الصفحة الرئيسية';
  static const tabProducts = 'المنتجات';
  static const tabReviews = 'التعليقات';

  // Home tab
  static const unsupported = 'غير مدعوم';
  static const sampleUnsupported = 'عينة · غير مدعوم';
  static const shopNow = 'تسوق الآن';
  static const bestSellers = 'الأكثر مبيعاً';
  static const bestSellersNote =
      'ترتيب الأكثر مبيعاً غير مدعوم على الخادم: هذه أحدث منتجات المتجر.';
  static const exclusiveOffers = 'عروض حصرية';
  static const exclusiveTitle = 'خصومات خاصة لمتابعي المتجر';
  static const exclusiveBody = 'وفّر على منتجات مختارة من هذا المتجر';
  static const campaigns = 'الحملات';
  static const otherProducts = 'منتجات أخرى من متجر هذا البائع';
  static const banners = <({String title, String subtitle})>[
    (title: 'عروض الأسبوع', subtitle: 'خصومات حتى 30٪'),
    (title: 'وصل حديثاً', subtitle: 'تشكيلة جديدة كل يوم'),
    (title: 'توصيل مجاني', subtitle: 'للطلبات فوق 150٬000 ل.س'),
    (title: 'اشترِ أكثر ووفّر', subtitle: 'القطعة الثانية بنصف السعر'),
    (title: 'عروض نهاية الشهر', subtitle: 'لفترة محدودة'),
  ];
  static const campaignTiles = <String>[
    'توصيل مجاني',
    'خصم 20٪',
    'اشترِ 2 واحصل على 1',
    'عروض نهاية الأسبوع',
    'هدية مع الطلب',
  ];
  static String bannerCounter(int index, int total) => '$index/$total';

  // Products tab
  static const sort = 'الفرز';
  static const filter = 'فلترة';
  static const flashDeals = 'العروض الخاطفة';
  static const newest = 'جديد';
  static const chipUnsupported =
      'هذا الاختصار غير مدعوم على الخادم بعد (غير مدعوم).';
  static const clearSearch = 'مسح البحث';
  static const noResults = 'لا توجد منتجات مطابقة في هذا المتجر';
  static String searchResults(String q) => 'نتائج البحث عن «$q»';

  // Reviews
  static const reviewPolicy = 'سياسة التعليقات';
  static const reviewPolicyBody =
      'تُنشر التعليقات من مشترين أكملوا طلباً من هذا المتجر. نحذف التعليقات '
      'المسيئة أو الإعلانية أو التي تتضمن معلومات شخصية.';
  static const photoReviews = 'تعليقات مع صور';
  static const buyer = 'مشتري هذا المنتج';
  static const maskedName = '**** ****';
  static const productMissing = 'المنتج غير مدعوم';
  static const helpfulMissing = 'مفيد · غير مدعوم';
  static const sellerReply = 'رد البائع';
  static const reportReview = 'الإبلاغ عن التعليق';
  static const reportReviewFeature = 'الإبلاغ عن تعليق';
  static const productReviewsTitle = 'تعليقات المنتج';
  static const filterByStars = 'تصفية حسب النجوم';
  static const allStars = 'الكل';
  static const noReviews = 'لا توجد تعليقات على هذا المتجر بعد';
  static const noReviewsForFilter = 'لا توجد تعليقات بهذا التقييم';
  static const countsPartial =
      'الأعداد من التعليقات المحمّلة فقط (أعداد النجوم غير مدعومة على الخادم).';
  static String reviewsCount(int count) => '$count تعليق';
  static String starChip(int stars, int count) => '${'★' * stars} ($count)';
}
