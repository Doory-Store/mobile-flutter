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
import '../../core/widgets/rating_stars.dart';
import '../../data/models/catalog_models.dart';
import '../../data/repositories/providers.dart';
import '../../data/repositories/repo_result.dart';
import '../product/add_to_cart.dart';
import 'favorite_row_card.dart' show hasRating;
import '../../core/widgets/safe_network_image.dart';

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

/// One product the shopper set an alert on from the product page. The ids
/// are local (`price-watches`, `stock-watches`); the product is read from the
/// public `GET /products/{id}`.
///
/// MD-49: drawn like `FavoriteRowCard` (same 2:3 photo 119×179, padding,
/// radius, shadow, seller line, name, rating row with the camera, price row,
/// quantity and «إضافة إلى السلة»). The two alert chips, each with its own
/// close button, and the stock status line sit under that row across the
/// whole card, so both alerts fit in full. The trash button that deletes all
/// of the product's alerts sits where the Favorites card has its 3-dot menu.
/// The styling is copied, not shared, so `FavoriteRowCard` is untouched.
/// BACKEND: AVAILABLE GET/POST /product-watches, DELETE /product-watches/{id}
/// (auth; not wired, alerts stay on the device)
/// BACKEND: MISSING price at alert time (no «منخفض من» strip here), PATCH of
/// one alert type, push delivery in the app
class AlertRowCard extends ConsumerStatefulWidget {
  const AlertRowCard({
    required this.productId,
    required this.priceDrop,
    required this.backInStock,
    required this.onRemoveAll,
    required this.onRemovePrice,
    required this.onRemoveStock,
    super.key,
  });

  final int productId;
  final bool priceDrop;
  final bool backInStock;
  final VoidCallback onRemoveAll;
  final VoidCallback onRemovePrice;
  final VoidCallback onRemoveStock;

  static const imageWidth = 119.0;
  static const imageHeight = 179.0;
  static const maxQuantity = 10;

  @override
  ConsumerState<AlertRowCard> createState() => _AlertRowCardState();
}

class _AlertRowCardState extends ConsumerState<AlertRowCard> {
  int _quantity = 1;
  bool _busy = false;

  Future<void> _add(ProductDetailModel product) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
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

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(productProvider(widget.productId));
    if (async.isLoading && !async.hasValue) {
      return const SkeletonBox(height: AlertRowCard.imageHeight + 16);
    }
    final result = async.valueOrNull;
    final product = switch (result) {
      RepoOk<ProductDetailModel>(:final data) => data,
      RepoUnavailable<ProductDetailModel>(:final sample) => sample,
      _ => null,
    };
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
      child: product == null ? _failed() : _row(product),
    );
  }

  /// Deletes all of the product's alerts. Same 40 dp corner spot as the
  /// Favorites card's 3-dot menu.
  Widget _deleteButton() => IconButton(
    key: const ValueKey('alert-row-delete'),
    tooltip: FavoritesStrings.deleteAlerts,
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints.tightFor(width: 40, height: 40),
    iconSize: 22,
    onPressed: widget.onRemoveAll,
    icon: const Icon(Icons.delete_outline, color: DooryColors.textSecondary),
  );

  Widget _failed() {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 4, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              FavoritesStrings.productFailed,
              style: _t(14, FontWeight.w400, DooryColors.textSecondary),
            ),
          ),
          _deleteButton(),
        ],
      ),
    );
  }

  List<Widget> _alertChips() => [
    if (widget.priceDrop)
      _AlertChip(
        key: const ValueKey('alert-chip-price'),
        icon: Icons.trending_down,
        label: FavoritesStrings.alertPriceDrop,
        fill: DooryColors.shortcutRose,
        color: DooryColors.danger,
        onRemove: widget.onRemovePrice,
      ),
    if (widget.backInStock)
      _AlertChip(
        key: const ValueKey('alert-chip-stock'),
        icon: Icons.notifications_active_outlined,
        label: FavoritesStrings.alertBackInStock,
        fill: DooryColors.shortcutTeal,
        color: DooryColors.tileTeal,
        onRemove: widget.onRemoveStock,
      ),
  ];

  Widget _row(ProductDetailModel product) {
    final buyable = product.available && product.canPurchase;
    var price = product.priceSyp;
    if (price != null && price <= 0) price = null;
    final compare = product.compareAtSyp;
    final discounted =
        price != null &&
        compare != null &&
        compare > price &&
        (product.discountPercent ?? 0) > 0;
    final ref = product.slug.isEmpty ? '${product.id}' : product.slug;

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => pushProduct(context, ref),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: AlertRowCard.imageHeight,
                    ),
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Align(
                            alignment: AlignmentDirectional.topStart,
                            child: _Photo(
                              urls: product.photoUrls.take(1).toList(),
                              buyable: buyable,
                              onTap: () => pushProduct(context, ref),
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
                                  if (product.sellerLabel != null)
                                    Padding(
                                      padding: const EdgeInsetsDirectional.only(
                                        end: 32,
                                      ),
                                      child: _SellerLine(product: product),
                                    ),
                                  Padding(
                                    padding: EdgeInsetsDirectional.only(
                                      end: product.sellerLabel == null ? 32 : 0,
                                    ),
                                    child: Text(
                                      product.name,
                                      key: const ValueKey('alert-row-title'),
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
                                  const SizedBox(height: 4),
                                  // MD-58: no rating row when unrated (same
                                  // rule as the Favorites card).
                                  if (hasRating(
                                    product.averageRating,
                                    product.reviewsCount,
                                  )) ...[
                                    _RatingRow(
                                      value: product.averageRating!,
                                      count: product.reviewsCount,
                                    ),
                                    const SizedBox(height: 4),
                                  ],
                                  if (price != null)
                                    _PriceBlock(
                                      price: price,
                                      struck: discounted ? compare : null,
                                      percent: discounted
                                          ? product.discountPercent
                                          : null,
                                    ),
                                  const SizedBox(height: 8),
                                  const Spacer(),
                                  buyable
                                      ? _Controls(
                                          quantity: _quantity,
                                          busy: _busy,
                                          onQuantity: _pickQuantity,
                                          onAdd: () => _add(product),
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
                  // MD-49: the alerts under the Favorites-style row, across
                  // the whole card width so both chips show in full.
                  const SizedBox(height: 8),
                  const Divider(
                    height: 1,
                    thickness: 1,
                    color: DooryColors.border,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    key: const ValueKey('alert-row-chips'),
                    spacing: 8,
                    runSpacing: 6,
                    children: _alertChips(),
                  ),
                  if (widget.backInStock) ...[
                    const SizedBox(height: 6),
                    product.available
                        ? Row(
                            children: [
                              const Icon(
                                Icons.check_circle,
                                size: 14,
                                color: DooryColors.success,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  FavoritesStrings.inStockNow,
                                  style: _t(
                                    12,
                                    FontWeight.w600,
                                    DooryColors.success,
                                  ),
                                ),
                              ),
                            ],
                          )
                        : Text(
                            FavoritesStrings.outOfStock,
                            style: _t(
                              12,
                              FontWeight.w400,
                              DooryColors.textSecondary,
                            ),
                          ),
                  ],
                ],
              ),
            ),
            PositionedDirectional(top: 0, end: 0, child: _deleteButton()),
          ],
        ),
      ),
    );
  }
}

class _Photo extends StatelessWidget {
  const _Photo({
    required this.urls,
    required this.buyable,
    required this.onTap,
  });

  final List<String> urls;
  final bool buyable;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final image = CardImageCarousel(
      urls: urls,
      onTap: onTap,
      dotsBottom: !buyable ? 30 : 6,
      imageBuilder: (context, url) => url == null
          ? const _NoPhoto()
          : SafeNetworkImage(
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
        key: const ValueKey('alert-row-image'),
        width: AlertRowCard.imageWidth,
        height: AlertRowCard.imageHeight,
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
            key: const ValueKey('alert-row-discount'),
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
        // BACKEND: AVAILABLE `price_syp`.
        Text(
          formatSyp(price),
          key: const ValueKey('alert-row-price'),
          maxLines: 1,
          style: _t(16, FontWeight.w700, DooryColors.cardPrice, 22),
        ),
        if (struck != null) ...[
          const SizedBox(width: 4),
          // BACKEND: AVAILABLE `compare_at_syp`.
          Flexible(
            child: Text(
              formatSypDigits(struck!),
              key: const ValueKey('alert-row-struck'),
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

/// The store or brand in bold on its own line.
class _SellerLine extends StatelessWidget {
  const _SellerLine({required this.product});

  final ProductDetailModel product;

  @override
  Widget build(BuildContext context) {
    final verified = product.brandName != null && product.brandVerified;
    return Row(
      key: const ValueKey('alert-row-seller'),
      children: [
        Flexible(
          child: Text(
            product.sellerLabel!,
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
              key: const ValueKey('alert-row-quantity'),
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
              key: const ValueKey('alert-row-add'),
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
        key: const ValueKey('alert-row-unavailable'),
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

/// «4.5 ★★★★☆ (270) 📷», as on the Favorites card. Only built for a rated
/// product ([hasRating], MD-58).
class _RatingRow extends StatelessWidget {
  const _RatingRow({required this.value, required this.count});

  final double value;
  final int count;

  @override
  Widget build(BuildContext context) {
    final muted = _t(12, FontWeight.w400, DooryColors.textSecondary);
    final rating = value;
    return SizedBox(
      height: 16,
      child: Row(
        children: [
          // BACKEND: AVAILABLE `average_rating`.
          Text(
            value.toStringAsFixed(1),
            key: const ValueKey('alert-row-rating'),
            style: _t(12, FontWeight.w600, DooryColors.textPrimary),
          ),
          const SizedBox(width: 4),
          // MD-65: the exact average, partially filled (no half-star rounding).
          RatingStars(
            rating: rating,
            size: 12,
            icon: Icons.star,
            emptyIcon: Icons.star_border,
            filledColor: DooryColors.rating,
            emptyColor: DooryColors.rating,
          ),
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
          const SizedBox(width: 4),
          // BACKEND: MISSING photo-review flag/count per product.
          const Icon(
            Icons.photo_camera_outlined,
            key: ValueKey('alert-row-photo-reviews'),
            size: 12,
            color: DooryColors.backendMissing,
            semanticLabel: CardStrings.photoReviews,
          ),
        ],
      ),
    );
  }
}

class _AlertChip extends StatelessWidget {
  const _AlertChip({
    required this.icon,
    required this.label,
    required this.fill,
    required this.color,
    required this.onRemove,
    super.key,
  });

  final IconData icon;
  final String label;
  final Color fill;
  final Color color;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 28),
      padding: const EdgeInsetsDirectional.only(start: 10, end: 4),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Flexible(child: Text(label, style: _t(12, FontWeight.w600, color))),
          InkResponse(
            key: ValueKey('${(key as ValueKey<String>?)?.value}-close'),
            radius: 14,
            onTap: onRemove,
            child: Padding(
              padding: const EdgeInsetsDirectional.all(4),
              child: Semantics(
                button: true,
                label: FavoritesStrings.removeAlert,
                child: Icon(Icons.close, size: 14, color: color),
              ),
            ),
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
                  for (var n = 1; n <= AlertRowCard.maxQuantity; n++)
                    InkWell(
                      key: ValueKey('alert-qty-$n'),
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
