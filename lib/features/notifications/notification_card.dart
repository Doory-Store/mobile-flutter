import 'package:material_ui/material_ui.dart';

import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/widgets/safe_network_image.dart';
import '../../core/widgets/sample_badge.dart';
import '../../data/models/commerce_models.dart';
import 'notification_kind.dart';
import 'notification_time.dart';

/// One notification row (Trendyol style): a round icon or image thumbnail,
/// a bold title, two lines of body, the relative time, and for an unread one
/// an orange dot with a faint orange tint.
class NotificationCard extends StatelessWidget {
  const NotificationCard({
    required this.item,
    required this.onTap,
    this.now,
    this.sample = false,
    super.key,
  });

  final AppNotification item;
  final VoidCallback onTap;

  /// Clock for the relative time (tests pass a fixed one).
  final DateTime? now;

  /// Sample data (MD-42): a «تجريبي» badge after the title.
  final bool sample;

  static const unreadDotKey = ValueKey('notification-unread-dot');

  @override
  Widget build(BuildContext context) {
    final unread = !item.isRead;
    return Material(
      color: unread ? DooryColors.primarySubtle : DooryColors.surface,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Thumbnail(item: item),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DooryTypography.labelStrong(context)
                                .copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: DooryColors.textPrimary,
                                ),
                          ),
                        ),
                        if (sample) ...[
                          const SizedBox(width: 6),
                          const SampleBadge(),
                        ],
                      ],
                    ),
                    if (item.body.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        item.body,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: DooryTypography.label(context)
                            .copyWith(color: DooryColors.textSecondary),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      formatNotificationTime(item.createdAt, now: now),
                      style: DooryTypography.cardMeta(
                        context,
                        color: DooryColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (unread) ...[
                const SizedBox(width: 12),
                const Padding(
                  padding: EdgeInsetsDirectional.only(top: 6),
                  child: _UnreadDot(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _UnreadDot extends StatelessWidget {
  const _UnreadDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: NotificationCard.unreadDotKey,
      width: 10,
      height: 10,
      decoration: const BoxDecoration(
        color: DooryColors.primaryStrong,
        shape: BoxShape.circle,
      ),
    );
  }
}

/// Round 48 dp thumbnail: the picture when the notification has one
/// (BACKEND: MISSING `image_url`), else an icon on a tinted disc.
class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.item});

  final AppNotification item;

  @override
  Widget build(BuildContext context) {
    final kind = notificationKindOf(item.eventKey);
    final (background, foreground) = switch (kind) {
      NotificationKind.order => (
        DooryColors.shortcutTerracotta,
        DooryColors.primaryStrong,
      ),
      NotificationKind.coupon => (
        DooryColors.shortcutGreen,
        DooryColors.success,
      ),
      NotificationKind.productAlert => (
        DooryColors.shortcutTeal,
        DooryColors.tileTeal,
      ),
      NotificationKind.other => (
        DooryColors.surfaceSubtle,
        DooryColors.textSecondary,
      ),
    };
    final icon = Icon(notificationIconFor(item.eventKey), color: foreground);
    final image = item.imageUrl;
    return SizedBox(
      width: 48,
      height: 48,
      child: ClipOval(
        child: DecoratedBox(
          decoration: BoxDecoration(color: background),
          child: image == null
              ? Center(child: icon)
              : SafeNetworkImage(
                  imageUrl: image,
                  width: 48,
                  height: 48,
                  fit: BoxFit.cover,
                  errorWidget: (context, url, error) => Center(child: icon),
                ),
        ),
      ),
    );
  }
}

/// Icon for [eventKey] (`order.out_for_delivery`, `product.price_drop`…).
IconData notificationIconFor(String eventKey) {
  final key = eventKey.toLowerCase();
  if (key.contains('delivered')) return Icons.check_circle_outline;
  if (key.contains('delivery')) return Icons.local_shipping_outlined;
  if (key.contains('payment')) return Icons.payments_outlined;
  if (key.contains('coupon') || key.contains('voucher')) {
    return Icons.local_offer_outlined;
  }
  if (key.contains('price_drop')) return Icons.trending_down;
  if (key.contains('back_in_stock')) return Icons.inventory_2_outlined;
  return switch (notificationKindOf(key)) {
    NotificationKind.order => Icons.receipt_long_outlined,
    NotificationKind.coupon => Icons.local_offer_outlined,
    NotificationKind.productAlert => Icons.notifications_active_outlined,
    NotificationKind.other => Icons.notifications_none,
  };
}
