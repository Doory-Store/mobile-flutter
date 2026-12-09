import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format/price_format.dart';
import '../../core/l10n/checkout_strings.dart';
import '../../core/l10n/shop_strings.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';
import '../../data/models/commerce_models.dart';
import 'cart_controller.dart';
import 'cart_line_row.dart';
import 'cart_selection.dart';
import 'cart_widgets.dart';
import 'free_delivery_strip.dart';

/// One store's card: header with the store checkbox, the free-delivery
/// strip, its purchasable lines and the delivery fee.
// BACKEND: AVAILABLE store_groups[] {store_id, store_name, delivery_fee_syp}.
// BACKEND: MISSING store_slug / logo / rating on cart groups (the slug comes
// from the line extras kept at add time; rating hidden).
class CartStoreGroupCard extends ConsumerWidget {
  const CartStoreGroupCard({
    required this.group,
    required this.sample,
    super.key,
  });

  final CartStoreGroup group;

  /// Device cart: the fee is the fixture (red sample).
  final bool sample;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lines = [
      for (final line in group.lines)
        if (line.purchasable) line,
    ];
    if (lines.isEmpty) return const SizedBox.shrink();
    final busy = ref.watch(cartProvider.select((s) => s.busyLineIds));
    final selected = ref.watch(cartSelectionProvider);
    final ticked = lines.where((line) => selected.contains(line.id)).length;
    final value = ticked == 0
        ? false
        : ticked == lines.length
        ? true
        : null;
    final slug = group.storeSlug;
    final fee = group.deliveryFeeSyp;
    final feeColor = sample ? DooryColors.backendMissing : null;
    return Container(
      key: ValueKey('cart-group-${group.storeId}'),
      margin: const EdgeInsetsDirectional.fromSTEB(8, 0, 8, 8),
      decoration: BoxDecoration(
        color: DooryColors.surface,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: DooryColors.shadowCard,
            blurRadius: 6,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 52,
            child: Row(
              children: [
                const SizedBox(width: 4),
                CartCheckbox(
                  key: ValueKey('cart-group-check-${group.storeId}'),
                  value: value,
                  onChanged: () => ref
                      .read(cartSelectionProvider.notifier)
                      .setMany([for (final l in lines) l.id], value != true),
                ),
                const SizedBox(width: 8),
                // MD-24 (Trendyol): checkbox, store name, ‹ to the store.
                Expanded(
                  child: InkWell(
                    key: ValueKey('cart-group-store-${group.storeId}'),
                    onTap: slug == null ? null : () => pushStore(context, slug),
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            group.storeName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DooryTypography.labelStrong(context)
                                .copyWith(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                        // chevron_right mirrors to ‹ in RTL.
                        if (slug != null)
                          const Icon(
                            Icons.chevron_right,
                            size: 20,
                            color: DooryColors.textMuted,
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
          ),
          if (!sample) FreeDeliveryStrip(group: group),
          for (var i = 0; i < lines.length; i++) ...[
            if (i > 0)
              const Divider(
                height: 1,
                indent: 12,
                endIndent: 12,
                color: DooryColors.border,
              ),
            CartLineRow(line: lines[i], busy: busy.contains(lines[i].id)),
          ],
          const Divider(height: 1, color: DooryColors.border),
          Padding(
            padding: const EdgeInsetsDirectional.all(12),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          ShopStrings.deliveryFee,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: DooryTypography.cardMeta(
                            context,
                            color: feeColor ?? DooryColors.textSecondary,
                          ),
                        ),
                      ),
                      if (sample) ...[
                        const SizedBox(width: 4),
                        const UnsupportedTag(),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  fee == 0 ? CartStrings.free : formatSyp(fee),
                  key: ValueKey('cart-group-fee-${group.storeId}'),
                  style: DooryTypography.cardMeta(
                    context,
                    color:
                        feeColor ??
                        (fee == 0
                            ? DooryColors.success
                            : DooryColors.textPrimary),
                  ).copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
