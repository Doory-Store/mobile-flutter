import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/price_format.dart';
import '../../core/l10n/card_strings.dart';
import '../../core/l10n/doory_strings.dart';
import '../../core/l10n/favorites_strings.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/widgets/card_image_carousel.dart';
import '../../core/widgets/chrome.dart';
import '../../core/widgets/ui_kit.dart';
import '../../data/favorites/favorites_controller.dart';
import '../../data/models/catalog_models.dart';
import '../../data/repositories/providers.dart';
import '../../data/repositories/repo_result.dart';
import '../product/add_to_cart.dart';
import '../product/pdp_sheets.dart';

TextStyle _t(
  double size,
  FontWeight weight, [
  Color color = DooryColors.textPrimary,
  double? height,
]) => TextStyle(
  fontFamily: 'Cairo',
  fontSize: size,
  fontWeight: weight,
  color: color,
  height: height == null ? null : height / size,
);

/// The live price of a saved product. Null for estimates and when the
/// product cannot be read (the row then keeps its snapshot, with no strip).
final favoriteLivePriceProvider = FutureProvider.autoDispose.family<int?, int>((
  ref,
  id,
) async {
  final result = await ref.watch(productProvider(id).future);
  return switch (result) {
    RepoOk<ProductDetailModel>(:final data) =>
      data.priceIsEstimate ? null : data.priceSyp,
    _ => null,
  };
});

enum FavoriteRowAction { similar, share, delete }

/// A Favorites row after Trendyol's capture: a 2:3 photo with the red
/// «منخفض من» strip, then the Home card's details: the store/brand line,
/// the product name under it, rating (+ photo-review camera), «خصم صافٍ»,
/// the price row and «اشترى 20 شخصاً هذا المنتج»; then a quantity field and
/// «إضافة إلى السلة», and a 3-dot menu (similar, share, delete).
// BACKEND: MISSING stock per card / min-max quantity (client cap of 10)
// BACKEND: MISSING purchase count, net-discount tag, photo-review flag (red samples)
class FavoriteRowCard extends ConsumerStatefulWidget {
  const FavoriteRowCard({
    required this.entry,
    required this.onDelete,
    super.key,
  });

  final FavoriteEntry entry;
  final VoidCallback onDelete;

  static const imageWidth = 119.0;
  static const imageHeight = 179.0;
  static const maxQuantity = 10;

  @override
  ConsumerState<FavoriteRowCard> createState() => _FavoriteRowCardState();
}

class _FavoriteRowCardState extends ConsumerState<FavoriteRowCard> {
  int _quantity = 1;
  bool _busy = false;

  ProductCardModel get _card => widget.entry.card;

  Future<ProductDetailModel?> _detail() async {
    final result = await ref.read(productRepositoryProvider).fetch(_card.id);
    return switch (result) {
      RepoOk<ProductDetailModel>(:final data) => data,
      RepoUnavailable<ProductDetailModel>(:final sample) => sample,
      _ => null,
    };
  }

  Future<void> _add() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final product = await _detail();
      if (!mounted) return;
      if (product == null || !product.available || !product.canPurchase) {
        showToast(context, DooryStrings.unavailableProduct);
        return;
      }
      await addProductToCart(context, ref, product, quantity: _quantity);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickQuantity() async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      useRootNavigator: true,
      backgroundColor: DooryColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      isScrollControlled: true,
      builder: (sheetContext) => _QuantitySheet(current: _quantity),
    );
    if (picked != null && mounted) setState(() => _quantity = picked);
  }

  Future<void> _onAction(FavoriteRowAction action) async {
    switch (action) {
      case FavoriteRowAction.similar:
        // BACKEND: AVAILABLE (live only) GET /products/{id}/recommendations
        // → similar / related; the page uses same-category GET /products.
        pushSimilar(
          context,
          _card.id,
          name: _card.name,
          categoryId: widget.entry.categoryId,
        );
      case FavoriteRowAction.share:
        // BACKEND: AVAILABLE card share.url / detail share URL
        var url = widget.entry.shareUrl;
        if (url == null) {
          final product = await _detail();
          url = product?.shareUrl;
          if (url != null) {
            await ref
                .read(favoriteEntriesProvider.notifier)
                .enrich(_card.id, shareUrl: url);
          }
        }
        if (!mounted) return;
        await showPdpShareSheet(context, url: url, name: _card.name);
      case FavoriteRowAction.delete:
        widget.onDelete();
    }
  }

  @override
  Widget build(BuildContext context) {
    final live = ref.watch(favoriteLivePriceProvider(_card.id)).valueOrNull;
    final snapshot = _card.priceSyp;
    var price = live ?? snapshot;
    if (price != null && price <= 0) price = null;
    final favorited = widget.entry.favoritedPriceSyp;
    final dropped =
        live != null &&
        favorited != null &&
        favorited > 0 &&
        !_card.priceIsEstimate &&
        live < favorited;
    final buyable = _card.available && _card.canPurchase;
    // Favorite rows keep one static photo (no in-card swiping here, by
    // design); the gallery is for the large grid cards only.
    final photos = [if (_card.photoUrl != null) _card.photoUrl!];

    int? struck;
    int? percent;
    if (_card.hasDiscount && (live == null || live == snapshot)) {
      struck = _card.compareAtSyp;
      percent = _card.discountPercent;
    } else if (dropped) {
      percent = (((favorited - live) * 100) / favorited).round();
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: DooryColors.surface,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: DooryColors.shadowCard,
            blurRadius: 2,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => pushProduct(context, _card.ref, card: _card),
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.all(8),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: FavoriteRowCard.imageHeight,
                  ),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: AlignmentDirectional.topStart,
                          child: _Photo(
                            card: _card,
                            urls: photos,
                            buyable: buyable,
                            droppedFrom: dropped && buyable ? favorited : null,
                            onTap: () =>
                                pushProduct(context, _card.ref, card: _card),
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: MediaQuery.withClampedTextScaling(
                            maxScaleFactor: 1.2,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // BACKEND: AVAILABLE `brand_name` +
                                // `brand_verified`; `store_name` fallback.
                                if (_card.sellerLabel != null)
                                  Padding(
                                    padding: const EdgeInsetsDirectional.only(
                                      end: 32,
                                    ),
                                    child: _SellerLine(card: _card),
                                  ),
                                // BACKEND: AVAILABLE `name`, under the store.
                                Padding(
                                  padding: EdgeInsetsDirectional.only(
                                    end: _card.sellerLabel == null ? 32 : 0,
                                  ),
                                  child: Text(
                                    _card.name,
                                    key: const ValueKey('fav-row-title'),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: _t(
                                      13,
                                      FontWeight.w400,
                                      DooryColors.textSecondary,
                                      18,
                                    ),
                                  ),
                                ),
                                // Directly under the name (BACKEND: MISSING
                                // purchase count; red sample).
                                const SizedBox(height: 2),
                                _MissingLine(
                                  key: const ValueKey('fav-row-purchased-by'),
                                  icon: Icons.shopping_bag_outlined,
                                  text: CardStrings.purchasedBy(
                                    CardStrings.samplePurchasedCount,
                                  ),
                                ),
                                if (_card.averageRating != null) ...[
                                  const SizedBox(height: 4),
                                  _RatingRow(
                                    value: _card.averageRating!,
                                    count: _card.reviewsCount,
                                  ),
                                ],
                                const SizedBox(height: 4),
                                const _MissingLine(
                                  key: ValueKey('fav-row-net-discount'),
                                  icon: Icons.local_offer_outlined,
                                  text: CardStrings.netDiscountPlaceholder,
                                ),
                                const SizedBox(height: 4),
                                if (price != null)
                                  _PriceBlock(
                                    price: price,
                                    struck: struck,
                                    percent: percent,
                                  ),
                                const SizedBox(height: 8),
                                const Spacer(),
                                buyable
                                    ? _Controls(
                                        quantity: _quantity,
                                        busy: _busy,
                                        onQuantity: _pickQuantity,
                                        onAdd: _add,
                                      )
                                    : const _Unavailable(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              PositionedDirectional(
                top: 0,
                end: 0,
                child: PopupMenuButton<FavoriteRowAction>(
                  key: const ValueKey('fav-row-more'),
                  tooltip: FavoritesStrings.more,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 280,
                    maxWidth: 280,
                  ),
                  color: DooryColors.surface,
                  elevation: 8,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4),
                  ),
                  icon: const Icon(
                    Icons.more_vert,
                    size: 24,
                    color: DooryColors.textPrimary,
                  ),
                  iconSize: 24,
                  style: IconButton.styleFrom(
                    fixedSize: const Size(40, 40),
                    minimumSize: const Size(40, 40),
                  ),
                  onSelected: _onAction,
                  itemBuilder: (context) => const [
                    PopupMenuItem(
                      key: ValueKey('fav-menu-similar'),
                      value: FavoriteRowAction.similar,
                      height: 56,
                      child: _MenuRow(
                        icon: Icons.image_search,
                        label: FavoritesStrings.menuSimilar,
                      ),
                    ),
                    PopupMenuItem(
                      key: ValueKey('fav-menu-share'),
                      value: FavoriteRowAction.share,
                      height: 56,
                      child: _MenuRow(
                        icon: Icons.share,
                        label: FavoritesStrings.menuShare,
                      ),
                    ),
                    PopupMenuItem(
                      key: ValueKey('fav-menu-delete'),
                      value: FavoriteRowAction.delete,
                      height: 56,
                      child: _MenuRow(
                        icon: Icons.delete,
                        label: FavoritesStrings.menuDelete,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 24, color: DooryColors.textSecondary),
        const SizedBox(width: 16),
        Expanded(child: Text(label, style: _t(16, FontWeight.w600))),
      ],
    );
  }
}

class _Photo extends StatelessWidget {
  const _Photo({
    required this.card,
    required this.urls,
    required this.buyable,
    required this.droppedFrom,
    required this.onTap,
  });

  final ProductCardModel card;
  final List<String> urls;
  final bool buyable;
  final int? droppedFrom;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final image = CardImageCarousel(
      urls: urls,
      onTap: onTap,
      // Above the 33 dp «منخفض من» strip / 24 dp «غير متوفر» bar.
      dotsBottom: !buyable ? 30 : (droppedFrom != null ? 39 : 6),
      imageBuilder: (context, url) => url == null
          ? const _NoPhoto()
          : CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.cover,
              memCacheWidth: 360,
              placeholder: (context, _) =>
                  const SkeletonBox(height: double.infinity, radius: 0),
              errorWidget: (context, _, _) => const _NoPhoto(),
            ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        key: const ValueKey('fav-row-image'),
        width: FavoriteRowCard.imageWidth,
        height: FavoriteRowCard.imageHeight,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Opacity(opacity: buyable ? 1 : 0.6, child: image),
            if (!buyable)
              PositionedDirectional(
                start: 0,
                end: 0,
                bottom: 0,
                height: 24,
                child: ColoredBox(
                  color: DooryColors.textSecondary,
                  child: Center(
                    child: Text(
                      FavoritesStrings.unavailable,
                      style: _t(12, FontWeight.w700, DooryColors.textOnStrong),
                    ),
                  ),
                ),
              )
            else if (droppedFrom != null)
              PositionedDirectional(
                start: 0,
                end: 0,
                bottom: 0,
                height: 33,
                child: ColoredBox(
                  key: const ValueKey('fav-row-drop-strip'),
                  color: DooryColors.danger,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: 8,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: MediaQuery.withNoTextScaling(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  FavoritesStrings.droppedFrom,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: _t(
                                    11,
                                    FontWeight.w700,
                                    DooryColors.textOnStrong,
                                    13,
                                  ),
                                ),
                                Text(
                                  formatSyp(droppedFrom!),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: _t(
                                    12,
                                    FontWeight.w700,
                                    DooryColors.textOnStrong,
                                    14,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Container(
                          width: 16,
                          height: 16,
                          decoration: const BoxDecoration(
                            color: DooryColors.surface,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.trending_down,
                            size: 12,
                            color: DooryColors.danger,
                          ),
                        ),
                      ],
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

class _PriceBlock extends StatelessWidget {
  const _PriceBlock({required this.price, this.struck, this.percent});

  final int price;
  final int? struck;
  final int? percent;

  /// Home card order (RTL): «-20%» badge, the current price in full, then
  /// the struck old price, which yields when the row is tight.
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (percent != null && percent! > 0) ...[
          Container(
            key: const ValueKey('fav-row-discount'),
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 4,
              vertical: 1,
            ),
            decoration: BoxDecoration(
              color: DooryColors.primarySubtle,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              CardStrings.discountBadge(percent!),
              style: _t(12, FontWeight.w700, DooryColors.primary),
            ),
          ),
          const SizedBox(width: 4),
        ],
        // BACKEND: AVAILABLE `price_syp` (live via GET /products/{id}).
        Text(
          formatSyp(price),
          key: const ValueKey('fav-row-price'),
          maxLines: 1,
          style: _t(16, FontWeight.w700, DooryColors.cardPrice, 22),
        ),
        if (struck != null) ...[
          const SizedBox(width: 4),
          // BACKEND: AVAILABLE `compare_at_syp`.
          Flexible(
            child: Text(
              formatSypDigits(struck!),
              key: const ValueKey('fav-row-struck'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _t(12, FontWeight.w400, DooryColors.textSecondary)
                  .copyWith(
                    decoration: TextDecoration.lineThrough,
                    decorationColor: DooryColors.textSecondary,
                  ),
            ),
          ),
        ],
      ],
    );
  }
}

/// «دار المونة ✓» — the store or brand in bold on its own line.
class _SellerLine extends StatelessWidget {
  const _SellerLine({required this.card});

  final ProductCardModel card;

  @override
  Widget build(BuildContext context) {
    final verified = card.brandName != null && card.brandVerified;
    return Row(
      key: const ValueKey('fav-row-seller'),
      children: [
        Flexible(
          child: Text(
            card.sellerLabel!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _t(14, FontWeight.w700, DooryColors.textPrimary, 20),
          ),
        ),
        if (verified) ...[
          const SizedBox(width: 2),
          const Icon(
            Icons.verified,
            size: 12,
            color: DooryColors.primary,
            semanticLabel: CardStrings.verified,
          ),
        ],
      ],
    );
  }
}

/// A one-line sample the server does not send yet, in red.
class _MissingLine extends StatelessWidget {
  const _MissingLine({required this.icon, required this.text, super.key});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 16,
      child: Row(
        children: [
          Icon(icon, size: 12, color: DooryColors.backendMissing),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _t(11, FontWeight.w600, DooryColors.backendMissing, 14),
            ),
          ),
        ],
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.quantity,
    required this.busy,
    required this.onQuantity,
    required this.onAdd,
  });

  final int quantity;
  final bool busy;
  final VoidCallback onQuantity;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 32,
      child: Row(
        children: [
          Material(
            color: DooryColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
              side: const BorderSide(color: DooryColors.border),
            ),
            child: InkWell(
              key: const ValueKey('fav-row-quantity'),
              borderRadius: BorderRadius.circular(6),
              onTap: onQuantity,
              child: SizedBox(
                width: 108,
                height: 32,
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 10, end: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '$quantity',
                          style: _t(14, FontWeight.w600),
                        ),
                      ),
                      const Icon(
                        Icons.keyboard_arrow_down,
                        size: 20,
                        color: DooryColors.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton(
              key: const ValueKey('fav-row-add'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 32),
                fixedSize: const Size.fromHeight(32),
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 6),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                side: const BorderSide(color: DooryColors.primary, width: 1.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              onPressed: busy ? null : onAdd,
              child: busy
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        FavoritesStrings.addToCart,
                        maxLines: 1,
                        style: _t(13, FontWeight.w700, DooryColors.primary),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Unavailable extends StatelessWidget {
  const _Unavailable();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 32,
      width: double.infinity,
      child: OutlinedButton(
        key: const ValueKey('fav-row-unavailable'),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 32),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
        onPressed: null,
        child: Text(
          FavoritesStrings.unavailable,
          style: _t(13, FontWeight.w700, DooryColors.textMuted),
        ),
      ),
    );
  }
}

/// Home card order: «4.5 ★★★★☆ (270) 📷».
class _RatingRow extends StatelessWidget {
  const _RatingRow({required this.value, required this.count});

  final double value;
  final int count;

  @override
  Widget build(BuildContext context) {
    final muted = _t(12, FontWeight.w400, DooryColors.textSecondary);
    return SizedBox(
      height: 16,
      child: Row(
        children: [
          // BACKEND: AVAILABLE `average_rating`.
          Text(
            value.toStringAsFixed(1),
            style: _t(12, FontWeight.w600, DooryColors.textPrimary),
          ),
          const SizedBox(width: 4),
          for (var i = 1; i <= 5; i++)
            Icon(
              value >= i
                  ? Icons.star
                  : (value >= i - 0.5 ? Icons.star_half : Icons.star_border),
              size: 12,
              color: DooryColors.rating,
            ),
          if (count > 0) ...[
            const SizedBox(width: 4),
            // BACKEND: AVAILABLE `reviews_count`.
            Flexible(
              child: Text(
                CardStrings.reviewCount(count),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: muted,
              ),
            ),
          ],
          const SizedBox(width: 4),
          // BACKEND: MISSING photo-review flag/count per product.
          const Icon(
            Icons.photo_camera_outlined,
            key: ValueKey('fav-row-photo-reviews'),
            size: 12,
            color: DooryColors.backendMissing,
            semanticLabel: CardStrings.photoReviews,
          ),
        ],
      ),
    );
  }
}

class _NoPhoto extends StatelessWidget {
  const _NoPhoto();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: DooryColors.surfaceSubtle,
      child: Center(
        child: Icon(
          Icons.image_outlined,
          color: DooryColors.textMuted,
          size: 28,
        ),
      ),
    );
  }
}

class _QuantitySheet extends StatelessWidget {
  const _QuantitySheet({required this.current});

  final int current;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ColoredBox(
              color: DooryColors.surfaceSubtle,
              child: SizedBox(
                height: 56,
                child: Padding(
                  padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: 16,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          FavoritesStrings.quantity,
                          style: _t(16, FontWeight.w700),
                        ),
                      ),
                      IconButton(
                        tooltip: DooryStrings.close,
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close, size: 16),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (var n = 1; n <= FavoriteRowCard.maxQuantity; n++)
                    InkWell(
                      key: ValueKey('fav-qty-$n'),
                      onTap: () => Navigator.of(context).pop(n),
                      child: SizedBox(
                        height: 48,
                        child: Padding(
                          padding: const EdgeInsetsDirectional.symmetric(
                            horizontal: 16,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                n == current
                                    ? Icons.radio_button_checked
                                    : Icons.radio_button_unchecked,
                                size: 22,
                                color: n == current
                                    ? DooryColors.primary
                                    : DooryColors.borderControl,
                              ),
                              const SizedBox(width: 12),
                              Text('$n', style: _t(16, FontWeight.w400)),
                            ],
                          ),
                        ),
                      ),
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
