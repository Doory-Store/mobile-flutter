// Cart + checkout copy (MD-22, Trendyol-style spec). Arabic RTL.

abstract final class CartStrings {
  static const cart = 'السلة';
  static String cartCount(int n) => ' ($n منتج)';
  static const selectAll = 'تحديد الكل';
  static String selectedOf(int n, int m) => '$n من $m محدد';
  static const deleteSelected = 'حذف المحدد';
  static String deleteSelectedConfirm(int n) =>
      'هل تريد حذف المنتجات المحددة ($n)؟';
  static String deletedMany(int n) => 'تم حذف $n منتجات';
  static const seller = 'البائع:';
  static String freeDeliveryRemaining(String amount) =>
      'أضف منتجات بقيمة $amount للحصول على توصيل مجاني من هذا المتجر';
  static const freeDeliveryReached = 'توصيلك مجاني من هذا المتجر';
  static const free = 'مجاني';
  static const priceDropped = 'انخفض السعر';
  static String perUnit(String price) => 'للقطعة: $price';
  static const deleteTitle = 'حذف المنتج من السلة؟';
  static const deleteBody = 'يمكنك نقله إلى المفضلات لتجده لاحقًا.';
  static const deleteAndFavorite = 'حذف ونقل إلى المفضلات';
  static const delete = 'حذف';
  static const moveToFavorites = 'نقل إلى المفضلات';
  static const couponRow = 'كود الخصم';
  static const couponEnter = 'أدخل الكود';
  static const couponCodes = 'رموز الخصم';
  static const useCoupon = 'استخدم رمز الخصم';
  static const couponSheetTitle = 'إدخال كود الخصم';
  static const couponHint = 'أدخل كود الخصم';
  static const paste = 'لصق';
  static const apply = 'تطبيق';
  static const couponApplied = 'تم تطبيق كود الخصم';
  static String couponDiscountRow(String code) => 'خصم الكود ($code)';
  static const couponDiscount = 'خصم الكود';
  static String unavailableSection(int n) => 'منتجات غير متوفرة ($n)';
  static const deleteAll = 'حذف الكل';
  static const outOfStock = 'نفد من المخزون';
  static const notPurchasable = 'غير متاح للشراء';
  static String saved(String amount) => 'وفّرت $amount';
  static const checkout = 'إتمام الطلب';
  static const pickOne = 'اختر منتجًا واحدًا على الأقل';
  static const discountNextStep = 'يُحسب الخصم النهائي في الخطوة التالية';
  static const forYou = 'مقترحات لك';
  static const startShopping = 'ابدأ التسوق';
  static const emptyTitle = 'سلتك فارغة';
  static const emptyBody =
      'أضف منتجات من الفئات أو البحث، وستظهر هنا مجمّعة حسب المتجر.';
  static const loginToRestore = 'لديك حساب؟ سجّل الدخول لاسترجاع سلتك';
  static const login = 'تسجيل الدخول';
  static const loadFailed = 'تعذّر تحميل السلة';
  static const refreshed = 'حدّثنا سلتك';
  static String itemsTotal(int n) => 'مجموع المنتجات ($n)';
  static String deliveryStores(int m) => 'رسوم التوصيل ($m متاجر)';
  static const codNote = 'الدفع نقداً عند التسليم متاح لكل الطلبات.';
  static const sampleNote =
      'الرسوم والخصومات تجريبية لأن السلة محفوظة على الجهاز (غير مدعوم)';
  static const unsupported = 'غير مدعوم';
  static const retryLabel = 'إعادة المحاولة';
  static const parkFailed = 'تعذّر تجهيز الطلب. حاول مرة أخرى.';
}

abstract final class CheckoutStrings {
  static const title = 'إتمام الطلب';
  static const stepAddress = 'العنوان';
  static const stepPayment = 'الدفع';
  static const stepDone = 'تم!';
  static const deliveryAddress = 'عنوان التوصيل';
  static const deliveryDetails = 'بيانات التوصيل';
  static const haveAccount = 'لديك حساب؟';
  static const login = 'تسجيل الدخول';
  static const change = 'تغيير';
  static const isDefault = 'الافتراضي';
  static const addNewAddress = 'إضافة عنوان جديد';
  static const addAddress = 'إضافة عنوان';
  static const noAddresses =
      'يمكنك إضافة معلومات عنوانك لأغراض التسليم والدفع.';
  static const fullName = 'الاسم الكامل';
  static const nameInvalid = 'أدخل الاسم الكامل (حرفان على الأقل).';
  static const mobile = 'رقم الموبايل';
  static const mobileHint = '9XX XXX XXX';
  static const mobileInvalid = 'أدخل رقم موبايل سوري صحيحًا';
  static const mobileNote =
      'سنرسل رمز تحقق لتأكيد الطلب. قد يتصل بك المتجر أو المندوب.';
  static const neighborhood = 'الحي';
  static const chooseNeighborhood = 'اختر الحي';
  static const notServed = 'لا نوصل إليه حاليًا';
  static const city = 'المدينة: حمص';
  static const addressDetails = 'تفاصيل العنوان';
  static const addressDetailsHint = 'الشارع، البناء، الطابق، أقرب معلم';
  static const addressDetailsInvalid = 'أدخل تفاصيل العنوان.';
  static const addressLabel = 'تسمية العنوان';
  static const labels = ['المنزل', 'العمل', 'أخرى'];

  // MD-25: plain «اسم العنوان» and «علامة مميزة» fields.
  static const addressName = 'اسم العنوان';
  static const addressNameHint = 'المنزل';
  static const addressMark = 'علامة مميزة';
  static const addressMarkHint = 'مثال: بجانب مسجد...';
  static const sampleNotOnServer = 'تجريبي — غير مدعوم في الخادم';
  static const mapPin = 'تحديد الموقع على الخريطة';
  static const optional = 'اختياري';
  static const delivery = 'التوصيل';
  static const standard = 'توصيل عادي';
  static const standardCaption = 'حسب الحي';
  static const scheduled = 'جدولة موعد';
  static const scheduledCaption = 'اختر الوقت';
  static const pickup = 'الاستلام من نقطة';
  static const pickupCaption = 'اختر النقطة';
  static const pickSlotTitle = 'اختر موعد التوصيل';
  static const pickPointTitle = 'اختر نقطة الاستلام';
  static const pickSlot = 'اختر الموعد';
  static const slotFull = 'ممتلئ';
  static const noSlots = 'لا توجد مواعيد متاحة لهذا الحي.';
  static const oneMethodNote =
      'طريقة التوصيل واحدة لكل المتاجر في هذا الطلب (اختيار طريقة لكل متجر غير مدعوم)';
  static String itemsCount(int n) => '$n منتجات';
  static const expected = 'التوصيل المتوقع:';
  static const samplePromise = 'خلال 30–60 دقيقة (غير مدعوم)';
  static String deliveryFee(String fee) => 'رسوم التوصيل: $fee';
  static const finalFeeNote = 'تُحسب الرسوم النهائية عند التأكيد';
  static const saveAndContinue = 'حفظ ومتابعة';
  static const otpTitle = 'تأكيد رقم الموبايل';
  static const otpBody =
      'أكّد رقم هاتفك لتسليم طلبيتك بسلاسة! قد يضطر شركاؤنا في الشحن إلى الاتصال بك.';
  static String resendIn(String time) => 'إعادة الإرسال بعد $time';
  static const resend = 'إعادة إرسال الرمز';
  static const editNumber = 'تعديل الرقم';
  static const wrongCode = 'الرمز غير صحيح';
  static const tooMany = 'محاولات كثيرة، حاول بعد قليل';
  static const verify = 'تأكيد';
  static const addedOld = 'أضفنا منتجات كانت في سلتك السابقة';
  static const addedOldBody =
      'تركناها في سلتك دون تحديد، ولن تدخل في هذا الطلب.';
  static const continueLabel = 'متابعة';
  static const reviewCart = 'مراجعة السلة';
  static const paymentMethod = 'طريقة الدفع';
  static const cod = 'الدفع نقداً عند الاستلام';
  static const codCaption = 'ادفع للمندوب بالليرة السورية عند استلام طلبك.';
  static const mostUsed = 'الأكثر استخدامًا';
  static const walletCaption = 'حوّل المبلغ بعد تأكيد الطلب وأدخل رقم العملية.';
  static const card = 'بطاقة مصرفية';
  static const cardUnavailable = 'الدفع بالبطاقة غير متاح حاليًا';
  static const orderSummary = 'ملخص الطلب';
  static String showItems(int n) => 'عرض المنتجات ($n)';
  static const itemsTotal = 'مجموع المنتجات';
  static const total = 'الإجمالي';
  static const deliverTo = 'التوصيل إلى:';
  static const notes = 'ملاحظة للمتجر';
  static const notesHint = 'لا تُرسل للمتجر بعد (غير مدعوم)';
  static const agreeLead = 'قرأت ووافقت على ';
  static const terms = 'شروط الاستخدام';
  static const and = ' و';
  static const privacy = 'سياسة الخصوصية';
  static const agreeTail = ' وسياسة الدفع والإرجاع.';
  static const mustAgree = 'يجب الموافقة على الشروط للمتابعة';
  static const confirm = 'تأكيد الطلب';
  static const placing = 'جارٍ إنشاء طلبك…';
  static const outOfStockTitle = 'بعض المنتجات لم تعد متوفرة';
  static const removeUnavailable = 'حذف غير المتوفر والمتابعة';
  static const backToCart = 'العودة إلى السلة';
  static const priceChanged = 'تغيّر سعر بعض المنتجات';
  static String newTotal(String amount) => 'الإجمالي الجديد: $amount';
  static const closedHood = 'لا نوصل إلى هذا الحي حاليًا. اختر حيًا آخر.';
  static const slotTaken = 'هذا الموعد لم يعد متاحًا';
  static const placeFailed =
      'تعذّر إنشاء الطلب. تحقّق من الاتصال وحاول مرة أخرى.';
  static const cartExpired = 'انتهت صلاحية السلة، أعدنا إنشاءها';
  static const sessionEnded = 'انتهت الجلسة. أكّد رقمك مرة أخرى.';
  static const pageUnavailable = 'تعذّر تحميل الصفحة.';
  static const sampleOrder =
      'طلب تجريبي: لا يصل إلى أي متجر لأن التطبيق يعمل دون خادم.';
  // Success «تم!»
  static const received = 'تم استلام طلبك';
  static const createdPay = 'تم إنشاء طلبك، أكمل الدفع';
  static String orderNumber(String id) => 'رقم الطلب: #$id';
  static const seeOrders = 'يمكنك رؤية التفاصيل في صفحة طلبياتي.';
  static const nextSteps = 'الخطوات التالية';
  static const stepStore = 'يؤكد المتجر طلبك خلال دقائق';
  static const stepCourier = 'نجهّز طلبك ويخرج مع المندوب';
  static String stepCod(String amount) =>
      'ادفع نقداً للمندوب عند الاستلام: $amount';
  static const track = 'تتبّع الطلب';
  static const continueShopping = 'متابعة التسوق';
  static const payerAccount = 'رقم الحساب الذي حوّلت منه';
  static const payerAccountInvalid = 'أدخل رقم الحساب.';
  static const paymentSent = 'أرسلنا إثبات الدفع. سنؤكده قريبًا.';
  static const paymentFailed = 'تعذّر إرسال إثبات الدفع. حاول مرة أخرى.';
}
