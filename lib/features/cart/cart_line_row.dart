import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format/price_format.dart';
import '../../core/l10n/checkout_strings.dart';
import '../../core/l10n/doory_strings.dart';
import '../../core/l10n/shop_strings.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/widgets/safe_network_image.dart';
import '../../core/widgets/ui_kit.dart';
import '../../data/favorites/favorites_controller.dart';
import '../../data/models/commerce_models.dart';
import '../auth/account_gate.dart';
import 'cart_controller.dart';
import 'cart_delete_dialog.dart';
import 'cart_selection.dart';
import 'cart_widgets.dart';

/// 66 × 108 cart photo (Trendyol `width_basket_item_image`), with the red
/// «انخفض السعر» band when the price fell since it was added.
class CartLineImage extends StatelessWidget {
  const CartLineImage({
    required this.line,
    this.width = 66,
    this.height = 108,
    this.dimmed = false,
    super.key,
  });

  final CartLine line;
  final double width;
  final double height;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final url = line.photoUrl;
    final placeholder = ColoredBox(
      color: DooryColors.surfaceSubtle,
      child: Icon(
        Icons.image_outlined,
        color: DooryColors.textMuted,
        size: width * 0.4,
      ),
    );
    return Opacity(
      opacity: dimmed ? 0.4 : 1,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: DooryColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (url == null || url.isEmpty)
              placeholder
            else
              SafeNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                placeholder: (_, _) => placeholder,
                errorWidget: (_, _, _) => placeholder,
              ),
            if (line.priceDropped && width >= 60)
              PositionedDirectional(
                start: 0,
                end: 0,
                bottom: 0,
                child: Container(
                  key: const ValueKey('cart-price-dropped'),
                  height: 18,
                  alignment: Alignment.center,
                  color: DooryColors.danger,
                  child: Text(
                    CartStrings.priceDropped,
                    style: DooryTypography.shortcut(context).copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: DooryColors.textOnStrong,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Delete with the Trendyol question first, then a 4 s «تراجع».
/// [askFirst] false skips the dialog (bulk paths).
Future<void> deleteCartLine(
  BuildContext context,
  WidgetRef ref,
  CartLine line,
) async {
  // The row goes away with the line: keep what the undo needs up front.
  final cart = ref.read(cartProvider.notifier);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final choice = await showCartDeleteDialog(context);
  if (choice == null || !context.mounted) return;
  if (choice == CartDeleteChoice.deleteAndFavorite) {
    final card = cardFromLine(line);
    // MD-14: a guest signs in first; the favorite is saved after login.
    if (!requireAccount(context, ref, then: PendingFavorite(card))) return;
    if (!ref.read(favoritesProvider.notifier).contains(line.productId)) {
      await ref.read(favoritesProvider.notifier).toggle(card);
    }
  }
  final removed = await cart.remove(line.id);
  if (removed == null || messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: const Text(ShopStrings.removedFromCart),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
        persist: false,
        action: SnackBarAction(
          label: ShopStrings.undo,
          onPressed: () => cart.restore(removed),
        ),
      ),
    );
}

/// Heart: guests go through login (MD-14).
Future<void> toggleCartFavorite(
  BuildContext context,
  WidgetRef ref,
  CartLine line,
) async {
  final card = cardFromLine(line);
  if (!requireAccount(context, ref, then: PendingFavorite(card))) return;
  final notifier = ref.read(favoritesProvider.notifier);
  final was = notifier.contains(line.productId);
  await notifier.toggle(card);
  if (!context.mounted) return;
  showToast(
    context,
    was ? ShopStrings.removedFromFavorites : ShopStrings.addedToFavorites,
  );
}

/// One cart line (Trendyol `epoxy_item_cart_product`).
class CartLineRow extends ConsumerWidget {
  const CartLineRow({required this.line, required this.busy, super.key});

  final CartLine line;
  final bool busy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!line.purchasable) return _UnavailableLineRow(line: line);
    final selected = ref.watch(
      cartSelectionProvider.select((ids) => ids.contains(line.id)),
    );
    final favorite = ref.watch(
      favoritesProvider.select(
        (items) => items.any((item) => item.id == line.productId),
      ),
    );
    final total = line.lineTotalSyp;
    final unit = line.priceSyp;
    final compare = line.compareAtSyp;
    final showCompare =
        compare != null && unit != null && compare > unit && total != null;
    final option = line.optionLabel;
    final prices = Wrap(
      spacing: 6,
      runSpacing: 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (showCompare)
          Text(
            formatSyp(compare * line.quantity),
            style: DooryTypography.cardMeta(
              context,
              color: DooryColors.textMuted,
            ).copyWith(decoration: TextDecoration.lineThrough),
          ),
        Text(
          total == null
              ? DooryStrings.toBeDetermined
              : '${line.priceIsEstimate ? '≈ ' : ''}'
                    '${formatSyp(total)}',
          key: ValueKey('cart-line-total-${line.id}'),
          style: DooryTypography.cardPrice(context).copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: DooryColors.cardPrice,
          ),
        ),
        if ((line.discountPercent ?? 0) > 0 && showCompare)
          Container(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 4,
              vertical: 2,
            ),
            decoration: BoxDecoration(
              color: DooryColors.shortcutRose,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              '-${line.discountPercent}%',
              textDirection: TextDirection.ltr,
              style: DooryTypography.cardMeta(
                context,
                color: DooryColors.danger,
              ).copyWith(fontWeight: FontWeight.w700),
            ),
          ),
      ],
    );
    // MD-24 (Trendyol cart row, RTL): checkbox centred at the right, photo,
    // then name (trash + heart at the top-left), option chip, and a bottom
    // row with the prices at the right and the stepper at the left.
    return Padding(
      key: ValueKey('cart-line-${line.id}'),
      padding: const EdgeInsetsDirectional.fromSTEB(4, 12, 4, 12),
      // The text column spans at least the image height so the prices and
      // stepper sit on the bottom line; the checkbox stays centred.
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 4),
              child: Center(
                child: CartCheckbox(
                  key: ValueKey('cart-line-check-${line.id}'),
                  value: selected,
                  onChanged: () =>
                      ref.read(cartSelectionProvider.notifier).toggle(line.id),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Align(
              alignment: AlignmentDirectional.topCenter,
              child: GestureDetector(
                onTap: () => pushProduct(
                  context,
                  line.productRef ?? '${line.productId}',
                  card: cardFromLine(line),
                ),
                child: CartLineImage(line: line),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsetsDirectional.only(top: 4),
                          child: Text.rich(
                            TextSpan(
                              children: [
                                if (line.brandName case final brand?
                                    when brand.isNotEmpty)
                                  TextSpan(
                                    text: '$brand ',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                TextSpan(text: line.productName),
                              ],
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: DooryTypography.body(context).copyWith(
                              fontSize: 13,
                              color: DooryColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                      _RowIcon(
                        key: ValueKey('cart-line-fav-${line.id}'),
                        tooltip: CartStrings.moveToFavorites,
                        icon: favorite ? Icons.favorite : Icons.favorite_border,
                        color: favorite
                            ? DooryColors.primary
                            : DooryColors.textSecondary,
                        onTap: () => toggleCartFavorite(context, ref, line),
                      ),
                      _RowIcon(
                        key: ValueKey('cart-line-delete-${line.id}'),
                        tooltip: CartStrings.delete,
                        icon: Icons.delete_outline,
                        color: DooryColors.textSecondary,
                        onTap: () => deleteCartLine(context, ref, line),
                      ),
                    ],
                  ),
                  if (option != null && option.isNotEmpty && option != 'قطعة')
                    Padding(
                      padding: const EdgeInsetsDirectional.only(top: 6),
                      child: Container(
                        key: ValueKey('cart-line-option-${line.id}'),
                        padding: const EdgeInsetsDirectional.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(color: DooryColors.border),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'الخيار: $option',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: DooryTypography.cardMeta(
                            context,
                            color: DooryColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  if (line.quantity > 1 && unit != null)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(top: 4),
                      child: Text(
                        CartStrings.perUnit(formatSyp(unit)),
                        style: DooryTypography.cardMeta(
                          context,
                          color: DooryColors.textSecondary,
                        ),
                      ),
                    ),
                  if (line.priceIsEstimate)
                    Text(
                      DooryStrings.estimate,
                      style: DooryTypography.cardMeta(
                        context,
                        color: DooryColors.textSecondary,
                      ),
                    ),
                  const SizedBox(height: 8),
                  const Spacer(),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(child: prices),
                      const SizedBox(width: 6),
                      CartLineStepper(line: line, busy: busy),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 36 × 36 icon at the row's top-left (trash, heart).
class _RowIcon extends StatelessWidget {
  const _RowIcon({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.onTap,
    super.key,
  });

  final String tooltip;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkResponse(
        onTap: onTap,
        radius: 18,
        child: SizedBox.square(
          dimension: 36,
          child: Icon(icon, size: 21, color: color),
        ),
      ),
    );
  }
}

/// Trendyol «+ 1 −» pill (MD-24): grey border, thin orange signs, the
/// quantity in a light-orange circle. «−» stays a minus; at 1 it is greyed
/// and does nothing (delete is the separate trash icon).
/// MD-62: public so the PDP «added to cart» sheet reuses the same pill.
class CartLineStepper extends ConsumerWidget {
  const CartLineStepper({required this.line, required this.busy, super.key});

  final CartLine line;
  final bool busy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final atMin = line.quantity <= 1;
    void set(int value) =>
        ref.read(cartProvider.notifier).setQuantity(line.id, value);
    return Container(
      key: ValueKey('cart-stepper-${line.id}'),
      width: 96,
      height: 32,
      decoration: BoxDecoration(
        color: DooryColors.surface,
        border: Border.all(color: DooryColors.border),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          _StepIcon(
            key: ValueKey('cart-step-plus-${line.id}'),
            icon: Icons.add,
            tooltip: DooryStrings.increase,
            onTap: busy || line.quantity >= 99
                ? null
                : () => set(line.quantity + 1),
          ),
          Expanded(
            child: Center(
              child: Container(
                key: ValueKey('cart-step-qty-${line.id}'),
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: DooryColors.primarySubtle,
                  shape: BoxShape.circle,
                ),
                child: busy
                    ? const SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${line.quantity}',
                          style: DooryTypography.labelStrong(context)
                              .copyWith(color: DooryColors.primary),
                        ),
                      ),
              ),
            ),
          ),
          _StepIcon(
            key: ValueKey('cart-step-minus-${line.id}'),
            icon: Icons.remove,
            tooltip: DooryStrings.decrease,
            onTap: busy || atMin ? null : () => set(line.quantity - 1),
          ),
        ],
      ),
    );
  }
}

class _StepIcon extends StatelessWidget {
  const _StepIcon({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkResponse(
        onTap: onTap,
        radius: 16,
        child: SizedBox(
          width: 32,
          height: 32,
          child: Icon(
            icon,
            size: 18,
            weight: 300,
            color: onTap == null ? DooryColors.textMuted : DooryColors.primary,
          ),
        ),
      ),
    );
  }
}

/// A7 row: dimmed photo, the reason in place of the price, «حذف» and
/// «نقل إلى المفضلات».
class _UnavailableLineRow extends ConsumerWidget {
  const _UnavailableLineRow({required this.line});

  final CartLine line;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      key: ValueKey('cart-line-${line.id}'),
      padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 12, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(width: 32),
          const SizedBox(width: 8),
          CartLineImage(line: line, dimmed: true),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  line.productName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: DooryTypography.body(context).copyWith(fontSize: 13),
                ),
                const SizedBox(height: 8),
                Text(
                  line.available
                      ? CartStrings.notPurchasable
                      : CartStrings.outOfStock,
                  style: DooryTypography.label(context).copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: DooryColors.danger,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: () async {
                        final removed = await ref
                            .read(cartProvider.notifier)
                            .remove(line.id);
                        if (removed == null || !context.mounted) return;
                        showToast(
                          context,
                          ShopStrings.removedFromCart,
                          actionLabel: ShopStrings.undo,
                          onAction: () =>
                              ref.read(cartProvider.notifier).restore(removed),
                        );
                      },
                      child: const Text(CartStrings.delete),
                    ),
                    TextButton(
                      onPressed: () async {
                        final card = cardFromLine(line);
                        if (!requireAccount(
                          context,
                          ref,
                          then: PendingFavorite(card),
                        )) {
                          return;
                        }
                        final favorites = ref.read(favoritesProvider.notifier);
                        if (!favorites.contains(line.productId)) {
                          await favorites.toggle(card);
                        }
                        await ref.read(cartProvider.notifier).remove(line.id);
                        if (context.mounted) {
                          showToast(context, ShopStrings.addedToFavorites);
                        }
                      },
                      child: const Text(CartStrings.moveToFavorites),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
