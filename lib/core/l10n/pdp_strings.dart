/// Product detail page copy (Trendyol-style layout). Formal MSA.
abstract final class PdpStrings {
  static const searchHint = 'البحث عن منتج، أو متجر، أو فئة';
  static const back = 'رجوع';
  static const share = 'مشاركة';
  static const shareTitle = 'مشاركة المنتج';
  static const copyLink = 'نسخ الرابط';
  static const copyShareText = 'نسخ نص المشاركة';
  static const linkCopied = 'نُسخ الرابط';
  static const textCopied = 'نُسخ نص المشاركة';
  static const noShareLink = 'لا يتوفر رابط مشاركة لهذا المنتج بعد.';
  static const cart = 'السلة';
  static const visualSearch = 'البحث بالصورة';
  static const closeGallery = 'إغلاق المعرض';
  static const zoomHint = 'اسحب بإصبعين للتكبير';
  static String photoCounter(int index, int total) => '$index/$total';

  static const specialCode = 'رمز خاص لك';

  static String ratingsCount(int count) => '$count من التقييمات';
  static String commentsCount(int count) => '$count من التعليقات';

  /// «226 من التقييمات | 91 من التعليقات» (MD-65); ratings only while the
  /// comments count is unknown.
  static String ratingsSummary(int ratings, int? comments) => comments == null
      ? ratingsCount(ratings)
      : '${ratingsCount(ratings)} | ${commentsCount(comments)}';
  static String favoritesCount(String count) => '$count من التفضيلات';

  static const campaignsTitle = 'العروض المتوفرة';
  static const campaignCode = 'رمز الخصم';
  static const copyCode = 'نسخ الرمز';
  static const codeCopied = 'نُسخ الرمز';
  static const appliedAtCheckout = 'يُطبَّق عند الدفع';

  static const optionsTitle = 'الخيارات';
  static String optionsAvailable(int count) => 'تتوفر $count من الخيارات';
  static String chooseOption(String first, int more) =>
      more > 0 ? 'اختر ($first و$more خيارات إضافية)' : 'اختر ($first)';
  static const chooseOptionTitle = 'اختر الخيار';
  static const selected = 'مختار';
  static const notSelected = 'غير مختار';
  static const lowStock = 'كمية محدودة';
  static const soldOut = 'نفدت الكمية';

  static const featuresTitle = 'ميزات المنتج';
  static const descriptionTitle = 'وصف المنتج';
  static const showMore = 'عرض المزيد';
  static const showLess = 'عرض أقل';

  /// MD-62: the seller row's label, with a colon.
  static const sellerTitle = 'البائع:';

  /// «1.2 ألف متابع», «200 متابع», «3.4 مليون متابع».
  static String followers(int count) => '${compactCount(count)} متابع';

  /// Arabic compact count: 950 → «950», 1200 → «1.2 ألف», 3400000 →
  /// «3.4 مليون». One decimal, dropped when it is zero.
  static String compactCount(int count) {
    String one(double value) {
      final fixed = value.toStringAsFixed(1);
      return fixed.endsWith('.0')
          ? fixed.substring(0, fixed.length - 2)
          : fixed;
    }

    if (count < 1000) return '$count';
    final thousands = count / 1000;
    if (double.parse(thousands.toStringAsFixed(1)) < 1000) {
      return '${one(thousands)} ألف';
    }
    return '${one(count / 1000000)} مليون';
  }

  static const verifiedSeller = 'بائع موثّق';
  static const follow = 'تابع';
  static const following = 'متابَع';
  static const followedOnDevice = 'تمت المتابعة على هذا الجهاز';
  static const unfollowed = 'أُلغيت المتابعة';
  static const viewStore = 'زيارة المتجر';

  static const questionsTitle = 'أسئلة وأجوبة عن المنتج';
  static String all(int count) => 'الكل ($count)';
  static const sellerAnswer = 'إجابة البائع';
  static const sellerReply = 'رد البائع';
  static const askQuestion = 'اسأل البائع';
  static const questionHint = 'اكتب سؤالك للبائع عن المنتج';
  static const sendQuestion = 'إرسال السؤال';
  static const questionTooLong = 'السؤال أطول من الحد المسموح';
  static const questionPending =
      'تم استلام سؤالك. سيظهر بعد مراجعته ثم ردّ البائع عليه.';
  static const questionPublished = 'تم نشر سؤالك.';

  // «الإبلاغ عن هذا المنتج» (POST /abuse-reports; the backend takes any
  // reason text up to 120 characters).
  static const reportReasonLabel = 'ما سبب الإبلاغ؟';
  static const reportReasons = <String>[
    'منتج مخالف أو ممنوع',
    'معلومات أو صور مضللة',
    'السعر غير صحيح',
    'منتج مقلّد',
    'محتوى مسيء',
    'سبب آخر',
  ];
  static const reportDetailsHint = 'تفاصيل إضافية (اختياري)';
  static const sendReport = 'إرسال البلاغ';
  static const reportSent = 'وصلنا بلاغك وسيراجعه فريقنا. شكراً لك.';
  // MD-44: every failure ends with one of these (the sheet stays usable).
  static const reportTimeout =
      'انتهت مهلة الإرسال. تحقق من الاتصال وحاول مجددًا.';
  static const reportNetwork = 'تعذّر الاتصال بالخادم. تحقق من الإنترنت.';
  static const reportServer = 'حدث خطأ في الخادم. حاول لاحقًا.';
  static const reportForbidden = 'لا يمكنك الإبلاغ عن هذا المنتج.';
  static const reportNotFound = 'لم نجد هذا المنتج، ربما حُذف.';
  static const reportTooMany = 'أرسلت بلاغات كثيرة. حاول بعد قليل.';
  static const reportSessionExpired =
      'انتهت الجلسة. سجّل الدخول من جديد وحاول مرة أخرى.';
  static const reportInvalid = 'تحقق من البيانات وحاول مجددًا.';
  static const reportFailed = 'تعذّر إرسال البلاغ. حاول مجددًا.';
  static const noQuestions = 'لا توجد أسئلة عن هذا المنتج بعد.';
  static const anonymousAsker = 'متسوّق';

  static const otherSellersTitle = 'البائعون الآخرون';
  static const view = 'عرض';

  static const reviewsTitle = 'تقييمات المنتج';
  static const allReviews = 'كل التقييمات';
  static const allStars = 'الكل';
  static String stars(int count) => '$count نجوم';
  static const noReviewsForFilter = 'لا توجد تقييمات بهذا التصنيف';

  static const similarTitle = 'منتجات من نفس المتجر';
  static const similarProductsTitle = 'منتجات مشابهة';
  static const moreTitle = 'المزيد';

  static const addToCart = 'إضافة إلى السلة';

  // MD-61: choice after a successful add on the product page.
  static const goToCart = 'الانتقال إلى السلة';
  static const notifyMe = 'نبّهني عند التوفّر';
  static const priceDropAlert = 'تنبيه انخفاض السعر';
  static const backInStockAlert = 'تنبيه عودة التوفر';
  static const stockWatchOn = 'سنخبرك عند عودة التوفر';
  static const stockWatchOff = 'أُلغي التنبيه';
  static const unavailable = 'غير متاح للشراء';
  static const sampleNote = 'محتوى توضيحي حتى ربط الخادم';
}
