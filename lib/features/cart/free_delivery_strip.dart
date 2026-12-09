import 'package:material_ui/material_ui.dart';

import '../../core/format/price_format.dart';
import '../../core/l10n/checkout_strings.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';
import '../../data/models/commerce_models.dart';
import 'cart_widgets.dart';

/// Free-delivery strip under a store header.
///
/// Green from live data: fee 0 and `delivery_funded_by` ≠ buyer. The orange
/// progress is a red sample: the threshold is not exposed.
// BACKEND: AVAILABLE free delivery (delivery_fee_syp 0 + delivery_funded_by).
// BACKEND: MISSING free_delivery_threshold_syp / remaining_syp per group:
// sample threshold [sampleThresholdSyp].
class FreeDeliveryStrip extends StatelessWidget {
  const FreeDeliveryStrip({required this.group, super.key});

  final CartStoreGroup group;

  static const sampleThresholdSyp = 100000;

  @override
  Widget build(BuildContext context) {
    final style = DooryTypography.label(context).copyWith(fontSize: 12);
    if (group.deliveryIsFree) {
      return _box(
        key: const ValueKey('free-delivery-reached'),
        color: DooryColors.shortcutGreen,
        child: Row(
          children: [
            const Icon(
              Icons.check_circle,
              size: 16,
              color: DooryColors.success,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                CartStrings.freeDeliveryReached,
                style: style.copyWith(
                  color: DooryColors.success,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    }
    final items = group.itemsTotalSyp ?? 0;
    final left = sampleThresholdSyp - items;
    if (left <= 0) return const SizedBox.shrink();
    return _box(
      key: const ValueKey('free-delivery-sample'),
      color: DooryColors.primarySubtle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.local_shipping_outlined,
                size: 16,
                color: DooryColors.backendMissing,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  CartStrings.freeDeliveryRemaining(formatSyp(left)),
                  style: style.copyWith(color: DooryColors.backendMissing),
                ),
              ),
              const SizedBox(width: 4),
              const UnsupportedTag(),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              minHeight: 4,
              value: (items / sampleThresholdSyp).clamp(0, 1).toDouble(),
              backgroundColor: DooryColors.border,
              color: DooryColors.primary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _box({required Key key, required Color color, required Widget child}) {
    return Container(
      key: key,
      margin: const EdgeInsetsDirectional.fromSTEB(12, 0, 12, 8),
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: 10,
        vertical: 8,
      ),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(6),
      ),
      child: child,
    );
  }
}
