import 'package:material_ui/material_ui.dart';

import '../../core/format/price_format.dart';
import '../../core/l10n/checkout_strings.dart';
import '../../core/l10n/doory_strings.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/widgets/ui_kit.dart';
import '../../data/models/commerce_models.dart';

/// Summary rows shared by the «ملخص الطلب» card and the bar's sheet.
class CartSummaryRows extends StatelessWidget {
  const CartSummaryRows({
    required this.summary,
    this.sample = false,
    super.key,
  });

  final CartSummary summary;
  final bool sample;

  @override
  Widget build(BuildContext context) {
    final stores = [
      for (final group in summary.groups)
        if (group.lines.any((line) => line.purchasable)) group,
    ].length;
    final items = summary.groups
        .expand((group) => group.lines)
        .where((line) => line.purchasable)
        .fold<int>(0, (sum, line) => sum + line.quantity);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MoneyRow(
          label: CartStrings.itemsTotal(items),
          amount: summary.itemsTotalSyp,
        ),
        MoneyRow(
          key: const ValueKey('cart-summary-delivery'),
          label: CartStrings.deliveryStores(stores),
          amount: summary.deliveryFeeTotalSyp,
        ),
        if (summary.discountTotalSyp > 0)
          MoneyRow(
            label: CartStrings.couponDiscount,
            amount: summary.discountTotalSyp,
            negative: true,
          ),
        const Divider(height: 24, color: DooryColors.border),
        Row(
          children: [
            Text(
              CheckoutStrings.total,
              style: DooryTypography.labelStrong(context),
            ),
            const Spacer(),
            Text(
              summary.grandTotalSyp == null
                  ? DooryStrings.toBeDetermined
                  : formatSyp(summary.grandTotalSyp!),
              key: const ValueKey('cart-summary-total'),
              style: DooryTypography.cardPrice(context).copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: DooryColors.cardPrice,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

Future<void> showCartSummarySheet(BuildContext context, CartSummary summary) {
  return showDoorySheet<void>(
    context,
    title: CheckoutStrings.orderSummary,
    builder: (_) => Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 24),
      child: CartSummaryRows(summary: summary),
    ),
  );
}

/// Sticky bar (Trendyol `cart_summary_approve_view`): the total at the start
/// (tap → summary sheet) and the action at the end.
class CartBottomBar extends StatelessWidget {
  const CartBottomBar({
    required this.summary,
    required this.actionLabel,
    required this.onAction,
    this.enabled = true,
    this.busy = false,
    this.actionKey,
    super.key,
  });

  final CartSummary summary;
  final String actionLabel;
  final VoidCallback onAction;
  final bool enabled;
  final bool busy;
  final Key? actionKey;

  @override
  Widget build(BuildContext context) {
    final total = summary.grandTotalSyp;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: DooryColors.surface,
        border: Border(top: BorderSide(color: DooryColors.border)),
        boxShadow: [
          BoxShadow(
            color: DooryColors.shadowCard,
            blurRadius: 8,
            offset: Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: 16,
            vertical: 10,
          ),
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  key: const ValueKey('cart-bar-total'),
                  onTap: () => showCartSummarySheet(context, summary),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        CheckoutStrings.total,
                        style: DooryTypography.cardMeta(
                          context,
                          color: DooryColors.textSecondary,
                        ),
                      ),
                      Row(
                        children: [
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: Text(
                                total == null
                                    ? DooryStrings.toBeDetermined
                                    : formatSyp(total),
                                key: const ValueKey('cart-bar-amount'),
                                style: DooryTypography.cardPrice(context)
                                    .copyWith(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                      color: DooryColors.cardPrice,
                                    ),
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.keyboard_arrow_up,
                            size: 18,
                            color: DooryColors.textSecondary,
                          ),
                        ],
                      ),
                      if (summary.discountTotalSyp > 0)
                        Text(
                          CartStrings.saved(
                            formatSyp(summary.discountTotalSyp),
                          ),
                          style: DooryTypography.cardMeta(
                            context,
                            color: DooryColors.success,
                          ).copyWith(fontWeight: FontWeight.w700),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Opacity(
                opacity: enabled ? 1 : 0.4,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 168),
                  child: SizedBox(
                    height: 48,
                    child: FilledButton(
                      key: actionKey,
                      style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        textStyle: DooryTypography.cta(
                          context,
                        ).copyWith(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                      onPressed: busy ? null : onAction,
                      child: busy
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: DooryColors.textOnStrong,
                              ),
                            )
                          : Text(actionLabel),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
