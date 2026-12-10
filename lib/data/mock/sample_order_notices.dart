import '../models/commerce_models.dart';

/// Sample order notifications for «طلباتي» on the Notifications screen
/// (MD-42), each with a matching sample order for the order details page.
///
/// BACKEND: MISSING `order_public_id` on `BuyerNotification`, so a live order
/// notification cannot open its order yet. These four show the intended flow
/// (confirmed → shipped → out for delivery → delivered) and always carry the
/// «تجريبي» badge, on the card and on the details page.
class SampleOrderNotice {
  const SampleOrderNotice({
    required this.notificationId,
    required this.publicId,
    required this.eventKey,
    required this.status,
    required this.statusLabel,
    required this.title,
    required this.body,
    required this.storeName,
    required this.ago,
    required this.read,
    required this.lines,
  });

  /// Negative, so it never matches a server notification id.
  final int notificationId;

  /// Order id; the order number shown in the app is its first 8 characters
  /// in capitals (`OrderListItem.shortId`).
  final String publicId;
  final String eventKey;

  /// One of `OrderStatus.flow`, drawn by the order timeline.
  final String status;
  final String statusLabel;
  final String title;
  final String body;
  final String storeName;
  final Duration ago;
  final bool read;

  /// (product name, option, quantity, unit price SYP).
  final List<(String, String, int, int)> lines;

  String get orderNumber => publicId.substring(0, 8).toUpperCase();
}

const sampleOrderNotices = <SampleOrderNotice>[
  SampleOrderNotice(
    notificationId: -4201,
    publicId: '4f9c2d71-8a3b-4c5e-9d10-2e6f7a8b9c01',
    eventKey: 'order.confirmed',
    status: 'accepted_by_store',
    statusLabel: 'تم التأكيد',
    title: 'تم تأكيد طلبك',
    body: 'أكّد سوبرماركت الوعر طلبك رقم #4F9C2D71، وسيبدأ تجهيزه خلال دقائق.',
    storeName: 'سوبرماركت الوعر',
    ago: Duration(minutes: 8),
    read: false,
    lines: [('رز مصري', '2 كغ', 1, 38000), ('سكر أبيض', '1 كغ', 2, 14500)],
  ),
  SampleOrderNotice(
    notificationId: -4202,
    publicId: 'c61d90f4-3e2a-4b1c-9d8e-7f6a5b4c3d21',
    eventKey: 'order.out_for_delivery',
    status: 'out_for_delivery',
    statusLabel: 'خرج للتوصيل',
    title: 'طلبك خرج للتوصيل',
    body: 'المندوب في الطريق إليك بطلبك رقم #C61D90F4 من فرن الياسمين. جهّز المبلغ إن كان الدفع عند الاستلام.',
    storeName: 'فرن الياسمين',
    ago: Duration(minutes: 35),
    read: false,
    lines: [('خبز صاج طازج', 'ربطة', 2, 6000), ('كعك بالسمسم', 'كيس', 1, 9000)],
  ),
  SampleOrderNotice(
    notificationId: -4203,
    publicId: 'a83e6b05-1c2d-4e3f-8a4b-5c6d7e8f9012',
    eventKey: 'order.shipped',
    status: 'out_for_delivery',
    statusLabel: 'تم الشحن',
    title: 'تم شحن طلبك',
    body:
        'سلّمت مكتبة النور طلبك رقم #A83E6B05 لشركة التوصيل، وسيصلك خلال يوم.',
    storeName: 'مكتبة النور',
    ago: Duration(hours: 3),
    read: false,
    lines: [
      ('دفتر سلك A4', '100 ورقة', 3, 7500),
      ('أقلام حبر جاف', 'علبة 10', 1, 12000),
    ],
  ),
  SampleOrderNotice(
    notificationId: -4204,
    publicId: '2b7e5a98-6d4c-4a3b-8e2f-1a0b9c8d7e65',
    eventKey: 'order.delivered',
    status: 'delivered',
    statusLabel: 'تم التسليم',
    title: 'تم تسليم طلبك',
    body: 'وصل طلبك رقم #2B7E5A98 من حلويات الشام. نتمنى أن ينال إعجابك، قيّم تجربتك.',
    storeName: 'حلويات الشام',
    ago: Duration(days: 1),
    read: true,
    lines: [('بقلاوة مشكّلة', 'نصف كيلو', 1, 60000)],
  ),
];

final _byOrderId = {for (final n in sampleOrderNotices) n.publicId: n};

/// True for the order ids of [sampleOrderNotices].
bool isSampleOrderId(String publicId) => _byOrderId.containsKey(publicId);

/// The four sample notifications, timed from [now].
List<AppNotification> sampleOrderNotifications(DateTime now) => [
  for (final n in sampleOrderNotices)
    AppNotification(
      id: n.notificationId,
      eventKey: n.eventKey,
      title: n.title,
      body: n.body,
      createdAt: now.subtract(n.ago),
      readAt: n.read ? now.subtract(n.ago) : null,
      orderPublicId: n.publicId,
    ),
];

/// The sample order behind a sample notification, or null for any other id.
/// Its timeline stops at the notification's status.
OrderDetail? sampleOrderDetail(String publicId, {DateTime? now}) {
  final n = _byOrderId[publicId];
  if (n == null) return null;
  final at = (now ?? DateTime.now()).subtract(n.ago);
  final reached = OrderStatus.flow.indexOf(n.status);
  final steps = OrderStatus.flow.sublist(0, reached + 1);
  final itemsTotal = n.lines.fold<int>(0, (sum, l) => sum + l.$3 * l.$4);
  return OrderDetail.fromJson({
    'public_id': n.publicId,
    'store_name': n.storeName,
    'status': n.status,
    'status_label_ar': n.statusLabel,
    'items_total_syp': itemsTotal,
    'delivery_fee_syp': 5000,
    'delivery_promise': {'message_ar': 'التوصيل داخل حمص خلال 24 ساعة'},
    'created_at': at
        .subtract(Duration(minutes: 20 * steps.length))
        .toIso8601String(),
    'address_summary': 'المنزل — الإنشاءات، حمص',
    'payment_method_label_ar': 'شام كاش',
    'lines': [
      for (var i = 0; i < n.lines.length; i++)
        {
          'id': i + 1,
          'product_name_ar': n.lines[i].$1,
          'option_label_ar': n.lines[i].$2,
          'quantity': n.lines[i].$3,
          'unit_price_syp': n.lines[i].$4,
          'line_total_syp': n.lines[i].$3 * n.lines[i].$4,
        },
    ],
    'status_history': [
      for (var i = 0; i < steps.length; i++)
        {
          'from_status': i == 0 ? null : steps[i - 1],
          'to_status': steps[i],
          'to_status_label_ar': OrderStatus.label(steps[i]),
          'at': at
              .subtract(Duration(minutes: 20 * (steps.length - 1 - i)))
              .toIso8601String(),
        },
    ],
    'cancellation_requests': <Map<String, dynamic>>[],
  });
}
