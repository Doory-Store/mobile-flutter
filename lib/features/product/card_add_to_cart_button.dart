import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/card_strings.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';
import '../../data/models/catalog_models.dart';
import '../../data/repositories/commerce/commerce_contracts.dart';
import '../../data/repositories/providers.dart';
import '../../data/repositories/repo_result.dart';
import '../cart/cart_controller.dart';
import 'add_to_cart.dart';
import 'pdp_sheets.dart';

/// Height of the card's «إضافة إلى السلة» button (Trendyol listing card).
const double cardAddToCartHeight = 32;

/// Space the button takes under the card text: 4 above, 6 below.
const double cardAddToCartBlock = cardAddToCartHeight + 10;

enum _AddState { idle, busy, added }

/// Trendyol listing «إضافة إلى السلة»: a full-width outlined pill under the
/// price. Lives outside the card's tap area, so it never opens the product.
///
/// - One purchasable option: added straight away (quantity 1).
/// - Several options: the product page's option sheet, then added.
/// - Sold out / not purchasable: disabled «غير متوفر».
/// - No real option id (demo products, or no options on the detail): a
///   red «غير مدعوم» note.
// BACKEND: MISSING option ids / option count / stock on card payloads
// (GET /products, GET /search send only `available` and `can_purchase`), so
// a tap reads GET /products/{id} first.
// BACKEND: AVAILABLE GET /products/{id} → options[] {id, label, available}.
// BACKEND: AVAILABLE POST /carts/{public_id}/lines {product_option_id,
// quantity} (guests: the public guest cart; signed in: the account cart).
class CardAddToCartButton extends ConsumerStatefulWidget {
  const CardAddToCartButton({required this.product, super.key});

  final ProductCardModel product;

  @override
  ConsumerState<CardAddToCartButton> createState() =>
      _CardAddToCartButtonState();
}

class _CardAddToCartButtonState extends ConsumerState<CardAddToCartButton> {
  _AddState _state = _AddState.idle;
  Timer? _reset;

  bool get _soldOut => !widget.product.available || !widget.product.canPurchase;

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  Future<void> _add() async {
    if (_state != _AddState.idle) return;
    final product = widget.product;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (product.sample) {
      _unsupported(messenger);
      return;
    }
    setState(() => _state = _AddState.busy);
    RepoResult<ProductDetailModel>? result;
    try {
      result = await ref.read(productRepositoryProvider).fetch(product.id);
    } catch (_) {
      result = null;
    }
    if (!mounted) return;
    if (result is! RepoOk<ProductDetailModel>) {
      _failed(messenger);
      return;
    }
    final detail = result.data;
    // No real option id (demo data, or a product sent without options):
    // say so in red instead of failing silently.
    if (detail.sample || detail.options.isEmpty) {
      setState(() => _state = _AddState.idle);
      _unsupported(messenger);
      return;
    }
    final buyable = [
      for (final option in detail.options)
        if (option.available) option,
    ];
    if (!detail.available || !detail.canPurchase || buyable.isEmpty) {
      setState(() => _state = _AddState.idle);
      _show(messenger, CardStrings.outOfStock);
      return;
    }
    var option = buyable.length == 1 && detail.options.length == 1
        ? buyable.single
        : null;
    if (option == null) {
      // No spinner behind the sheet: the shopper is choosing.
      setState(() => _state = _AddState.idle);
      final picked = await showPdpVariantSheet(
        context,
        product: detail,
        selectedId: null,
      );
      if (!mounted) return;
      if (picked == null) {
        setState(() => _state = _AddState.idle);
        return;
      }
      option = effectiveOption(detail, picked);
      setState(() => _state = _AddState.busy);
    }
    final failure = await ref
        .read(cartProvider.notifier)
        .add(
          CartLineDraft(
            product: product,
            quantity: 1,
            optionId: option?.id,
            optionLabel: option?.label,
            storeId: detail.storeId,
          ),
        );
    if (!mounted) return;
    if (failure != null) {
      _failed(messenger);
      return;
    }
    setState(() => _state = _AddState.added);
    _reset?.cancel();
    _reset = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _state = _AddState.idle);
    });
    final router = GoRouter.maybeOf(context);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text(CardStrings.addedToCart),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
          persist: false,
          action: router == null
              ? null
              : SnackBarAction(
                  label: CardStrings.goToCart,
                  onPressed: () => router.go('/cart'),
                ),
        ),
      );
  }

  void _failed(ScaffoldMessengerState? messenger) {
    if (mounted) setState(() => _state = _AddState.idle);
    _show(messenger, CardStrings.addToCartFailed);
  }

  void _unsupported(ScaffoldMessengerState? messenger) => _show(
    messenger,
    CardStrings.addToCartUnsupported,
    color: DooryColors.backendMissing,
  );

  void _show(ScaffoldMessengerState? messenger, String text, {Color? color}) {
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          key: color == null ? null : const ValueKey('card-cart-unsupported'),
          content: Text(text),
          backgroundColor: color,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
          persist: false,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final soldOut = _soldOut;
    final enabled = !soldOut && _state == _AddState.idle;
    final color = soldOut ? DooryColors.textMuted : DooryColors.primary;
    final style = DooryTypography.labelStrong(context)
        .copyWith(fontSize: 13, height: 18 / 13, color: color);
    final Widget label = switch ((soldOut, _state)) {
      (true, _) => Text(CardStrings.outOfStock, style: style),
      (_, _AddState.busy) => const SizedBox.square(
        dimension: 16,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: DooryColors.primary,
        ),
      ),
      (_, _AddState.added) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.check, size: 16, color: DooryColors.primary),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              CardStrings.inCart,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
        ],
      ),
      _ => Text(
        CardStrings.addToCart,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      ),
    };
    return Semantics(
      button: true,
      enabled: enabled,
      label: soldOut ? CardStrings.outOfStock : CardStrings.addToCart,
      child: SizedBox(
        height: cardAddToCartHeight,
        child: OutlinedButton(
          key: ValueKey('card-add-to-cart-${widget.product.id}'),
          onPressed: enabled ? _add : null,
          style: OutlinedButton.styleFrom(
            backgroundColor: DooryColors.surface,
            disabledBackgroundColor: DooryColors.surface,
            foregroundColor: DooryColors.primary,
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 8),
            minimumSize: const Size.fromHeight(cardAddToCartHeight),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: const StadiumBorder(),
            side: BorderSide(
              color: soldOut ? DooryColors.border : DooryColors.primary,
            ),
          ),
          child: ExcludeSemantics(child: label),
        ),
      ),
    );
  }
}
