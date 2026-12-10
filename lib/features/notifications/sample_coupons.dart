import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/notification_strings.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/widgets/sample_badge.dart';

/// A coupon the buyer owns.
///
/// BACKEND: MISSING «كوبوناتي». The server has only
/// `POST /carts/{public_id}/coupons` (apply a code) and no list of the
/// coupons a buyer holds, so this tab shows [sampleCoupons] with a «تجريبي»
/// badge on each. Contract: BACKEND_HOOKS.md → «Notifications — MD-41».
class BuyerCoupon {
  const BuyerCoupon({
    required this.code,
    required this.title,
    required this.condition,
    required this.expiry,
    required this.discountLabel,
  });

  final String code;
  final String title;
  final String condition;
  final String expiry;

  /// Big text on the orange stub, e.g. «10%».
  final String discountLabel;
}

const sampleCoupons = <BuyerCoupon>[
  BuyerCoupon(
    code: 'DOORY10',
    title: 'خصم 10% على طلبك القادم',
    condition: 'للطلبات التي تزيد عن 50,000 ل.س',
    expiry: 'ينتهي خلال 5 أيام',
    discountLabel: '10%',
  ),
  BuyerCoupon(
    code: 'FREESHIP',
    title: 'توصيل مجاني',
    condition: 'على أي طلب من المتاجر المشاركة',
    expiry: 'ينتهي خلال 12 يومًا',
    discountLabel: 'مجاني',
  ),
  BuyerCoupon(
    code: 'WELCOME5',
    title: 'خصم 5% للمشتري الجديد',
    condition: 'صالح لمرة واحدة',
    expiry: 'ينتهي خلال 30 يومًا',
    discountLabel: '5%',
  ),
];

/// The coupons shown on «كوبوناتي» while the server has no list of them.
/// Tests override it (an empty list shows the empty state).
final sampleCouponsProvider = Provider<List<BuyerCoupon>>(
  (ref) => sampleCoupons,
);

/// Header above the sample coupons: title, «تجريبي» badge and a short note.
class SampleCouponsHeader extends StatelessWidget {
  const SampleCouponsHeader({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                NotificationStrings.couponsSampleTitle,
                style: DooryTypography.labelStrong(context)
                    .copyWith(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(width: 8),
              const SampleBadge(),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            NotificationStrings.couponsSampleNote,
            style: DooryTypography.cardMeta(
              context,
              color: DooryColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// A ticket-style coupon card: orange stub with the discount, then the title,
/// condition, code and expiry. Every sample card carries the «تجريبي» badge.
class CouponCard extends StatelessWidget {
  const CouponCard({required this.coupon, super.key});

  final BuyerCoupon coupon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 6, 16, 6),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: DooryColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: DooryColors.border),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(11),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 84,
                  color: DooryColors.primaryStrong,
                  alignment: Alignment.center,
                  padding: const EdgeInsetsDirectional.all(8),
                  child: Text(
                    coupon.discountLabel,
                    textAlign: TextAlign.center,
                    style: DooryTypography.section(context).copyWith(
                      color: DooryColors.textOnStrong,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      12,
                      12,
                      12,
                      12,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                coupon.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: DooryTypography.labelStrong(context)
                                    .copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            const SizedBox(width: 8),
                            const SampleBadge(),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          coupon.condition,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: DooryTypography.label(context)
                              .copyWith(color: DooryColors.textSecondary),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: DooryColors.primarySubtle,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Padding(
                                padding: const EdgeInsetsDirectional.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                child: Text(
                                  coupon.code,
                                  textDirection: TextDirection.ltr,
                                  style: DooryTypography.cardMeta(
                                    context,
                                    color: DooryColors.primaryStrong,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                coupon.expiry,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: DooryTypography.cardMeta(
                                  context,
                                  color: DooryColors.textMuted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
