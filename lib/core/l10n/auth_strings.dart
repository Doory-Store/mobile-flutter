/// Buyer sign-in / sign-up / sign-out copy (Arabic, RTL).
abstract final class AuthStrings {
  static const title = 'تسجيل الدخول';
  static const heading = 'سجّل الدخول أو أنشئ حسابًا';
  static const subheading =
      'أدخل رقم جوالك. إن لم يكن لديك حساب ننشئه لك تلقائيًا عند التحقق.';
  static const modeOtp = 'رمز التحقق';
  static const modePassword = 'كلمة المرور';
  static const phone = 'رقم الجوال';
  static const phonePrefix = '+963';
  static const phoneHint = '9XX XXX XXX';
  static const phoneInvalid = 'أدخل رقم جوال سوري صحيحًا، مثل 944123456.';
  static const password = 'كلمة المرور';
  static const passwordHint = '8 أحرف على الأقل';
  static const passwordRequired = 'أدخل كلمة المرور.';
  static const showPassword = 'إظهار كلمة المرور';
  static const hidePassword = 'إخفاء كلمة المرور';
  static const invalidCredentials = 'رقم الجوال أو كلمة المرور غير صحيحة.';
  static const passwordNote =
      'لا توجد كلمة مرور بعد؟ ادخل برمز التحقق، ثم عيّنها من حسابك.';
  static const sendCode = 'إرسال رمز التحقق';
  static const signIn = 'تسجيل الدخول';
  static const or = 'أو';
  static const google = 'المتابعة باستخدام Google';
  static const apple = 'المتابعة باستخدام Apple';
  static const unsupported = 'غير مدعوم';
  static const terms =
      'بمتابعتك فإنك توافق على شروط الاستخدام وسياسة الخصوصية.';

  static const otpTitle = 'أدخل رمز التحقق';
  static String otpBody(String phone) => 'أرسلنا رمزًا من 6 أرقام إلى $phone';
  static const otpLength = 'الرمز مكوّن من 6 أرقام.';
  static const otpCodeLabel = 'رمز التحقق';
  static const verify = 'تحقّق وتابع';
  static const resend = 'إعادة إرسال الرمز';
  static String resendIn(String clock) => 'إعادة الإرسال بعد $clock';
  static String expiresIn(String clock) => 'ينتهي الرمز خلال $clock';
  static const expired = 'انتهت صلاحية الرمز. اطلب رمزًا جديدًا.';
  static const changePhone = 'تغيير الرقم';
  static const whatsappMissing =
      'إرسال الرمز عبر واتساب غير مفعّل بعد على الخادم.';
  static const debugCode = 'رمز تجريبي (وضع التطوير فقط)';
  static const referralToggle = 'لديك رمز دعوة؟';
  static const referral = 'رمز الدعوة (اختياري)';

  static String retryAfter(int seconds) =>
      'محاولات كثيرة. أعد المحاولة بعد $seconds ث.';
  static const offline =
      'تعذّر الاتصال بالخادم. تحقّق من الإنترنت وأعد المحاولة.';
  static const failed = 'تعذّر إتمام العملية. أعد المحاولة.';
  static const sessionExpired = 'انتهت جلستك. سجّل الدخول من جديد.';
  static String welcome(String name) =>
      name.trim().isEmpty ? 'تم تسجيل الدخول' : 'أهلًا $name';

  // Google sign-in.
  static const notEnabled = 'غير مفعّل';
  static const googleFailed =
      'تعذّر تسجيل الدخول عبر Google. أعد المحاولة أو استخدم رقم الجوال.';
  static const googleServerOff =
      'تسجيل الدخول عبر Google غير مفعّل على الخادم بعد.';

  // Account settings.
  static const settingsTitle = 'إعدادات الحساب';
  static const personalInfo = 'المعلومات الشخصية';
  static const noPhone = 'لا يوجد رقم';
  static const addPhoneMissing = 'إضافة رقم لحساب Google غير مدعومة بعد.';
  static const email = 'البريد الإلكتروني';
  static const emailInvalid = 'أدخل بريدًا إلكترونيًا صحيحًا.';
  static const saveEmail = 'حفظ البريد';
  static const emailSaved = 'تم حفظ البريد الإلكتروني';
  static const passwordSection = 'كلمة المرور';
  static const passwordSectionNote =
      'عيّن كلمة مرور لتدخل بها مع رقم جوالك بدل رمز التحقق.';
  static const newPassword = 'كلمة المرور الجديدة';
  static const confirmPassword = 'تأكيد كلمة المرور';
  static const passwordLength = 'كلمة المرور من 8 إلى 128 حرفًا.';
  static const mismatch = 'كلمتا المرور غير متطابقتين.';
  static const savePassword = 'حفظ كلمة المرور';
  static const passwordSaved = 'تم حفظ كلمة المرور';
  static const myReferral = 'رمز الدعوة الخاص بي';
  static String referralUsed(int used, int max) =>
      max > 0 ? 'استُخدم $used من $max' : 'استُخدم $used مرة';
  static const copied = 'تم النسخ';
  static const retry = 'إعادة المحاولة';
  static const deleteTitle = 'حذف الحساب؟';
  static const deleteBody =
      'سيُجدول حذف حسابك وتُسجَّل خارجه. نحتفظ بسجلات الطلبات والمدفوعات '
      'كما يفرض القانون. لا يمكن التراجع من التطبيق.';
  static const deleteConfirm = 'احذف حسابي';
  static const deleteRequested = 'تم استلام طلب حذف الحساب';

  // Sessions.
  static const revoke = 'إنهاء';
  static const revokeTitle = 'إنهاء هذه الجلسة؟';
  static const revokeCurrentTitle = 'إنهاء جلسة هذا الجهاز؟';
  static const revokeCurrentBody = 'ستُسجَّل خروجك من هذا الجهاز.';
  static const revoked = 'تم إنهاء الجلسة';
  static const noSessions = 'لا توجد جلسات نشطة';
  static const unknownDevice = 'جهاز';
  static const thisDevice = 'هذا الجهاز';
  static const oneSessionNote =
      'يبقى حسابك مفتوحًا على جهاز واحد: الدخول من جهاز آخر يُنهي الجلسة السابقة.';
  static String lastUsed(DateTime at) {
    final local = at.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return 'آخر استخدام ${local.year}/${two(local.month)}/${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  // Phone change.
  static const phoneChangeTitle = 'تغيير رقم الجوال';
  static const phoneChangeStep1 = '1. تأكيد رقمك الحالي';
  static const phoneChangeStep2 = '2. الرقم الجديد';
  static const newPhone = 'رقم الجوال الجديد';
  static const samePhone = 'هذا هو رقمك الحالي.';
  static const phoneChangeSubmit = 'تأكيد تغيير الرقم';
  static const phoneChanged = 'تم تغيير رقم الجوال';

  /// «04:59».
  static String clock(int seconds) {
    final safe = seconds < 0 ? 0 : seconds;
    final m = (safe ~/ 60).toString().padLeft(2, '0');
    final s = (safe % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}
