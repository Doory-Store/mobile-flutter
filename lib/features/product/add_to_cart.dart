import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/shop_strings.dart';
import '../../core/widgets/ui_kit.dart';
import '../../data/models/catalog_models.dart';
import '../../data/repositories/commerce/commerce_contracts.dart';
import '../cart/cart_controller.dart';
import 'pdp_sheets.dart';

/// The option the shopper has effectively chosen: the one at [selectedId], or
/// the only option, or none (several options and nothing picked yet).
ProductOptionModel? effectiveOption(
  ProductDetailModel product,
  int? selectedId,
) {
  if (product.options.isEmpty) return null;
  for (final option in product.options) {
    if (option.id == selectedId) return option;
  }
  return product.options.length == 1 ? product.options.first : null;
}

/// Adds [quantity] units (default one) of [product] to the cart, exactly as
/// the product page does: several options open the option sheet first, then
/// a toast offers «عرض السلة». With [confirmWithSheet] (the product page,
/// MD-61) a success opens [showAddedToCartSheet] instead; a failure keeps
/// the toast. [onOptionPicked] reports the option chosen in the sheet.
Future<void> addProductToCart(
  BuildContext context,
  WidgetRef ref,
  ProductDetailModel product, {
  int? selectedId,
  ValueChanged<int>? onOptionPicked,
  int quantity = 1,
  bool confirmWithSheet = false,
}) async {
  var option = effectiveOption(product, selectedId);
  if (product.options.length > 1 && option == null) {
    final picked = await showPdpVariantSheet(
      context,
      product: product,
      selectedId: selectedId,
    );
    if (picked == null || !context.mounted) return;
    onOptionPicked?.call(picked);
    option = effectiveOption(product, picked);
  }
  // BACKEND: AVAILABLE POST /carts/{public_id}/lines (signed in: the
  // account's server cart; guest: the device cart).
  final failure = await ref
      .read(cartProvider.notifier)
      .add(
        CartLineDraft(
          product: product.toCard(),
          quantity: quantity,
          optionId: option?.id,
          optionLabel: option?.label,
          storeId: product.storeId,
        ),
      );
  if (!context.mounted) return;
  if (failure != null) {
    showToast(context, failure);
    return;
  }
  if (confirmWithSheet) {
    final choice = await showAddedToCartSheet(
      context,
      product: product,
      option: option,
      quantity: quantity,
    );
    // Dismiss (null) = «متابعة التسوق»: stay on the page, no toast.
    if (choice == AddedSheetChoice.cart && context.mounted) {
      context.go('/cart');
    }
    return;
  }
  showToast(
    context,
    ShopStrings.addedToCart(quantity),
    actionLabel: ShopStrings.viewCart,
    onAction: () => context.go('/cart'),
  );
}
