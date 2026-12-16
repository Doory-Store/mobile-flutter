import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/favorites/favorites_controller.dart';
import '../../data/models/catalog_models.dart';
import '../../features/auth/account_gate.dart';
import '../../features/product/card_add_to_cart_button.dart';
import '../format/price_format.dart';
import '../l10n/card_strings.dart';
import '../l10n/doory_strings.dart';
import '../routing/nav.dart';
import '../theme/doory_colors.dart';
import '../theme/doory_tokens.dart';
import '../theme/doory_typography.dart';
import 'card_image_carousel.dart';
import 'chrome.dart';
import 'rating_stars.dart';
import 'safe_network_image.dart';

/// Fixed proportions of [ProductCard], measured from the Trendyol captures
/// (`trendyol-ref/screens/13-listing`, `02-home-scroll1`; 1080×2400 px):
///
/// - Listing: two cards per row, each 0.471 of the screen width, 0.02 gaps and
///   margins, card height ≈ 0.45 of the screen height.
/// - Home shelf: each card ≈ 0.33 of the screen width with a 0.02 gap, so
///   2.7–2.8 cards are visible and the next one is cut off; card height
///   ≈ 0.79 of the shelf width with a 2:3 photo.
///
/// The photo is 2:3, matching Trendyol's listing cards (`13-listing`).
abstract final class ProductCardMetrics {
  /// Photo width ÷ height (Trendyol listing).
  static const imageAspect = 2 / 3;

  /// Largest text scale the card honours; its rows are fixed-height lines.
  static const maxTextScale = 1.3;

  static double scaleOf(BuildContext context) =>
      MediaQuery.textScalerOf(context)
          .scale(1)
          .clamp(1.0, maxTextScale)
          .toDouble();

  /// Height of the text block under the photo. Fixed paddings and gaps are
  /// 14 (6 top + 4 bottom + two 2 gaps); the rows scale with the text:
  /// title 2×16 + rating 14 + price 18 = 64. That is 78 at 1× text scale.
  /// MD-59: the red «خصم صافٍ» row and the «اشترى 20 شخصاً» row are gone
  /// (not in `BuyerProductCard`). [showViewers] adds the 14 dp
  /// `viewer_activity` row and one 2 dp gap (94 at 1×).
  static double textBlockHeight(double textScale, {bool showViewers = false}) {
    var gaps = 14.0;
    var rows = 64.0;
    if (showViewers) {
      gaps += 2;
      rows += 14;
    }
    return gaps + rows * textScale;
  }

  /// Space between cards and around a shelf or grid (Trendyol: 0.02 × width).
  static const gap = 8.0;

  /// Shelf card width as a share of the shelf width.
  static const shelfWidthFactor = 0.335;

  /// Horizontal text padding (start + end) of the details block.
  static const textPaddingX = 8.0;

  /// Shelf card width. At 1	imes text this is [shelfWidthFactor] of the shelf
  /// (about 2.75 cards visible). At a larger text scale the card grows just
  /// enough that the badge and the full current price still fit; the struck
  /// old price yields.
  static double shelfCardWidth(double shelfWidth, double textScale) {
    final preferred = (shelfWidth * shelfWidthFactor)
        .clamp(112.0, 176.0)
        .toDouble();
    if (textScale <= 1.0) return preferred;
    // Badge (~32) + gap (3) + a 6-digit SYP price with currency (~80) at 1	imes.
    final minWidth = textPaddingX + 115 * textScale;
    final maxWidth = shelfWidth - gap < 112 ? 112.0 : shelfWidth - gap;
    if (preferred >= minWidth) return preferred;
    return minWidth.clamp(112.0, maxWidth).toDouble();
  }

  /// [showAddToCart] adds the fixed «إضافة إلى السلة» block (32 dp button,
  /// 4 above and 6 below; it does not scale with the text) so every card in
  /// a grid row keeps the same height.
  /// Whether a row or grid of [items] needs the `viewer_activity` slot.
  static bool anyViewers(Iterable<ProductCardModel> items) =>
      items.any((item) => item.viewers != null);

  static double cardHeight(
    double width,
    double textScale, {
    bool showViewers = false,
    bool showAddToCart = false,
  }) =>
      width / imageAspect +
      textBlockHeight(textScale, showViewers: showViewers) +
      (showAddToCart ? cardAddToCartBlock : 0);
}

/// One 14 dp line of the text block, scaled with the text.
double _row(BuildContext context) => 14 * ProductCardMetrics.scaleOf(context);

/// Trendyol-style product card. Information order follows Doory's web card:
/// image (+ server badges) → seller + title → viewers (when sent) → rating →
/// price.
///
/// MD-59: only `BuyerProductCard` fields are shown (buyer spec 0.2.1); the
/// sample favorites count, purchased-by line and «خصم صافٍ» tag were removed
/// (BACKEND_GAPS.md §MD-59). The photo-review camera stays in
/// [DooryColors.backendMissing] (MD-48).
class ProductCard extends ConsumerWidget {
  const ProductCard({
    required this.product,
    this.width,
    this.showViewers = false,
    this.swipeImages = false,
    this.cachedGallery,
    this.showAddToCart = false,
    super.key,
  });

  final ProductCardModel product;
  final double? width;

  /// Photos already on the device for this product (favorites, history or
  /// a loaded detail); used by [swipeImages] when it has more than one.
  final List<String>? cachedGallery;

  /// Large grid cards only: swipe through [ProductCardModel.imageUrls]
  /// inside the card (dots; a tap opens the product). Off for shelves.
  final bool swipeImages;

  /// «X شاهدوه خلال 24 ساعة» under the title, from `viewer_activity`, in
  /// the slot of the removed sample counters (MD-59). Grids and shelves set it
  /// when any of their cards has viewers ([ProductCardMetrics.anyViewers]) so
  /// the height is reserved; a card whose `viewer_activity` is null shows
  /// nothing.
  final bool showViewers;

  /// Opt-in Trendyol «إضافة إلى السلة» pill under the price (MD-23): the
  /// categories listing, search results and the cart's «مقترحات لك» only.
  final bool showAddToCart;

  /// The whole-card tap target (tests).
  static const tapKey = ValueKey<String>('product-card-tap');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = DooryTokens.of(context);
    final scheme = Theme.of(context).colorScheme;
    final saved = ref
        .watch(favoritesProvider)
        .any((item) => item.id == product.id);

    void open() => pushProduct(context, product.ref, card: product);

    // MD-39: one InkWell over the whole card, so a tap anywhere (photo,
    // in-card gallery, text, empty space) opens the product. The heart and
    // «إضافة إلى السلة» are deeper tap targets and win the gesture arena; a
    // sideways drag on the gallery still goes to its PageView.
    final card = Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusCard),
        side: BorderSide(color: scheme.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ProductCard.tapKey,
        onTap: open,
        excludeFromSemantics: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ImageWell(
              product: product,
              saved: saved,
              swipe: swipeImages,
              gallery: cachedGallery,
            ),
            Expanded(
              child: Semantics(
                button: true,
                label: _semantics(product),
                onTap: open,
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(4, 6, 4, 4),
                  child: ExcludeSemantics(
                    child: MediaQuery.withClampedTextScaling(
                      maxScaleFactor: ProductCardMetrics.maxTextScale,
                      child: _Details(
                        product: product,
                        showViewers: showViewers,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (showAddToCart)
              // Claims taps on the block (also when the button is disabled)
              // so they never fall through to the card and open the product.
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTap: () {},
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(6, 4, 6, 6),
                  child: CardAddToCartButton(product: product),
                ),
              ),
          ],
        ),
      ),
    );

    if (width == null) return card;
    return SizedBox(width: width, child: card);
  }
}

String _semantics(ProductCardModel product) {
  final base = productSemantics(
    name: product.name,
    storeName: product.sellerLabel,
    priceSyp: product.priceSyp,
    priceIsEstimate: product.priceIsEstimate,
    available: product.available,
    canPurchase: product.canPurchase,
    rating: product.averageRating,
  );
  if (!product.hasDiscount) return base;
  return '$base، ${CardStrings.instead(formatSyp(product.compareAtSyp!), product.discountPercent!)}';
}

/// Card text sizes: Trendyol's listing text is ≈ 12 sp on a 390 dp screen.
TextStyle _meta(BuildContext context, {Color? color}) =>
    DooryTypography.cardMeta(
      context,
      color: color,
    ).copyWith(fontSize: 11, height: 14 / 11);

TextStyle _title(BuildContext context, {bool bold = false}) =>
    (bold
            ? DooryTypography.cardBrand(context)
            : DooryTypography.cardTitle(context))
        .copyWith(fontSize: 12, height: 16 / 12);

class _ImageWell extends StatelessWidget {
  const _ImageWell({
    required this.product,
    required this.saved,
    this.swipe = false,
    this.gallery,
  });

  final ProductCardModel product;
  final bool saved;
  final bool swipe;
  final List<String>? gallery;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        AspectRatio(
          aspectRatio: ProductCardMetrics.imageAspect,
          child: ColoredBox(
            color: Theme.of(context).colorScheme.surface,
            // BACKEND: AVAILABLE `photo` (card.webp) on every card payload.
            // BACKEND: MISSING `photos[]` on card payloads — the gallery
            // swipes only when the card came from a product detail.
            child: swipe
                ? CardImageCarousel(
                    urls: (gallery?.length ?? 0) > 1
                        ? gallery!
                        : product.imageUrls,
                    // No own onTap: the card-wide InkWell opens the product.
                    imageBuilder: (context, url) =>
                        _Photo(url: url, name: product.name),
                  )
                : _Photo(url: product.photoUrl, name: product.name),
          ),
        ),
        PositionedDirectional(
          top: 0,
          end: 0,
          child: _FavoriteButton(product: product, saved: saved),
        ),
        // MD-59: server badges top-right (RTL start), stacked; nothing when
        // `badges` is empty. The sample tag, when present, sits above them.
        if (product.sample || product.badgeLabels.isNotEmpty)
          PositionedDirectional(
            top: 6,
            start: 6,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (product.sample) const DemoLabel(),
                // BACKEND: AVAILABLE `badges[]` {code: best_price |
                // local_product, label} (GET /products, /search, /home).
                for (var i = 0; i < product.badgeLabels.length; i++) ...[
                  if (i > 0 || product.sample) const SizedBox(height: 2),
                  _ImageBadge(
                    key: ValueKey('card-badge-$i'),
                    label: product.badgeLabels[i],
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({required this.product, this.showViewers = false});

  final ProductCardModel product;
  final bool showViewers;

  @override
  Widget build(BuildContext context) {
    final tokens = DooryTokens.of(context);
    final rating = product.averageRating;
    final viewers = product.viewers;
    // MD-58 rule on every card: a rating only above 0 with reviews.
    final rated = rating != null && rating > 0 && product.reviewsCount > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _TitleLine(product: product),
        // Null `viewer_activity` leaves no line and no gap; the Spacer above
        // the price takes the room.
        if (showViewers && viewers != null) ...[
          const SizedBox(height: 2),
          _ViewersLine(viewers: viewers),
        ],
        const SizedBox(height: 2),
        // Sold-out / unpurchasable takes the rating row so the block height
        // stays fixed.
        if (!product.available)
          _StatusLine(text: DooryStrings.soldOut, color: tokens.danger)
        else if (!product.canPurchase)
          _StatusLine(text: DooryStrings.cannotPurchase, color: tokens.danger)
        else if (rated)
          _RatingRow(value: rating, count: product.reviewsCount)
        else
          SizedBox(height: _row(context)),
        const Spacer(),
        _PriceRow(product: product),
      ],
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _row(context),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: _meta(context, color: color),
      ),
    );
  }
}

/// «دار المونة ✓ زيت زيتون، 1 لتر» — seller in bold, then the title, 2 lines.
class _TitleLine extends StatelessWidget {
  const _TitleLine({required this.product});

  final ProductCardModel product;

  @override
  Widget build(BuildContext context) {
    // BACKEND: AVAILABLE `brand_name` + `brand_verified`; `store_name` fallback.
    final seller = product.sellerLabel;
    final verified = product.brandName != null && product.brandVerified;
    return Text.rich(
      TextSpan(
        style: _title(context),
        children: [
          if (seller != null) ...[
            TextSpan(text: seller, style: _title(context, bold: true)),
            if (verified)
              WidgetSpan(
                alignment: PlaceholderAlignment.aboveBaseline,
                baseline: TextBaseline.alphabetic,
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 2),
                  child: Icon(
                    Icons.verified,
                    size: 12,
                    color: Theme.of(context).colorScheme.primary,
                    semanticLabel: CardStrings.verified,
                  ),
                ),
              ),
            const TextSpan(text: ' '),
          ],
          // BACKEND: AVAILABLE `name`.
          TextSpan(text: product.name, style: _title(context)),
        ],
      ),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// «4.5 ★★★★☆ (4) 📷».
class _RatingRow extends StatelessWidget {
  const _RatingRow({required this.value, required this.count});

  final double value;
  final int count;

  @override
  Widget build(BuildContext context) {
    final meta = _meta(context, color: Theme.of(context).colorScheme.onSurface);
    return SizedBox(
      height: _row(context),
      child: Row(
        children: [
          // BACKEND: AVAILABLE `average_rating`.
          Flexible(
            child: Text(
              value.toStringAsFixed(1),
              style: meta,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 2),
          _Stars(value: value),
          if (count > 0) ...[
            const SizedBox(width: 2),
            // BACKEND: AVAILABLE `reviews_count`.
            Flexible(
              child: Text(
                CardStrings.reviewCount(count),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _meta(context),
              ),
            ),
          ],
          const SizedBox(width: 3),
          // BACKEND: MISSING photo-review flag/count per product (reviews carry
          // no buyer photos; `product_image_url` is the catalog photo).
          const Icon(
            Icons.photo_camera_outlined,
            size: 12,
            color: DooryColors.backendMissing,
            semanticLabel: CardStrings.photoReviews,
          ),
        ],
      ),
    );
  }
}

class _Stars extends StatelessWidget {
  const _Stars({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    final filled = DooryTokens.of(context).rating;
    final empty = Theme.of(context).colorScheme.outline;
    // MD-65: the exact average, partially filled (no rounding).
    return RatingStars(
      rating: value,
      size: 10,
      icon: Icons.star,
      filledColor: filled,
      emptyColor: empty,
    );
  }
}

/// MD-59: «👁 96 شاهدوه خلال 24 ساعة» from `viewer_activity` (metric
/// `unique_viewers`), in the slot of the removed sample counters. Only built
/// when the server sends it.
// BACKEND: AVAILABLE `viewer_activity {metric, count, window_hours, as_of}`
// (nullable; on live GET /products most cards send null).
class _ViewersLine extends StatelessWidget {
  const _ViewersLine({required this.viewers});

  final ViewerActivity viewers;

  static const lineKey = ValueKey<String>('card-viewers');

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return SizedBox(
      key: lineKey,
      height: _row(context),
      child: Row(
        children: [
          Icon(Icons.visibility_outlined, size: 12, color: color),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              CardStrings.cardViewers(
                formatCompactCount(viewers.count),
                viewers.windowHours,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _meta(context, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// RTL reading order: «-20%» badge, then «54,000 ل.س», then ~~67,500~~.
class _PriceRow extends StatelessWidget {
  const _PriceRow({required this.product});

  final ProductCardModel product;

  @override
  Widget build(BuildContext context) {
    final amount = product.priceSyp;
    final priceHeight = 18 * ProductCardMetrics.scaleOf(context);
    if (amount == null) return SizedBox(height: priceHeight);
    final tokens = DooryTokens.of(context);
    final scheme = Theme.of(context).colorScheme;
    final priceStyle = DooryTypography.cardPrice(context).copyWith(
      fontSize: 14,
      height: 18 / 14,
      fontWeight: FontWeight.w700,
      color: DooryColors.cardPrice,
    );
    return SizedBox(
      height: priceHeight,
      child: Row(
        children: [
          if (product.hasDiscount) ...[
            // BACKEND: AVAILABLE `discount_percent`. First in RTL, so it sits
            // at the inline start (right).
            DecoratedBox(
              decoration: BoxDecoration(
                color: tokens.primarySubtle,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Padding(
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 3),
                child: Text(
                  CardStrings.discountBadge(product.discountPercent!),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _meta(context, color: scheme.primary),
                ),
              ),
            ),
            const SizedBox(width: 3),
          ],
          // BACKEND: AVAILABLE `price_syp` (+ `price_is_estimate`).
          // The current price always shows in full; the struck old price
          // yields if the row is tight.
          Text(formatSyp(amount), maxLines: 1, style: priceStyle),
          if (product.hasDiscount) ...[
            const SizedBox(width: 3),
            // BACKEND: AVAILABLE `compare_at_syp` (digits only, as on the web
            // card; the currency is on the current price).
            Flexible(
              child: Text(
                formatSypDigits(product.compareAtSyp!),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _meta(context, color: DooryColors.textSecondary)
                    .copyWith(
                      fontWeight: FontWeight.w400,
                      decoration: TextDecoration.lineThrough,
                      decorationColor: DooryColors.textSecondary,
                    ),
              ),
            ),
          ],
          if (product.priceIsEstimate) ...[
            const SizedBox(width: 3),
            Flexible(
              child: Text(
                DooryStrings.estimate,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _meta(context),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One server badge over the photo: «أفضل سعر» (`best_price`) in the brand
/// orange, anything else («منتج محلي», `local_product`) dark. The card DTO
/// keeps only `badges[].label`, so the colour keys on the spec's label.
class _ImageBadge extends StatelessWidget {
  const _ImageBadge({required this.label, super.key});

  final String label;

  static const bestPriceLabel = 'أفضل سعر';

  @override
  Widget build(BuildContext context) {
    final color = label == bestPriceLabel
        ? DooryColors.primary
        : DooryColors.surfaceInverse;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: 5,
          vertical: 1,
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: DooryTypography.shortcut(context)
              .copyWith(color: DooryColors.textOnStrong),
        ),
      ),
    );
  }
}

class _Photo extends StatelessWidget {
  const _Photo({required this.url, required this.name});

  final String? url;
  final String name;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    if (url == null) {
      return Center(child: Icon(Icons.image_outlined, color: muted, size: 28));
    }
    return SafeNetworkImage(
      imageUrl: url!,
      fit: BoxFit.contain,
      fadeInDuration: const Duration(milliseconds: 200),
      memCacheWidth: 360,
      placeholder: (context, _) => const SkeletonBox(height: double.infinity),
      errorWidget: (context, _, _) =>
          Center(child: Icon(Icons.image_outlined, color: muted, size: 28)),
    );
  }
}

/// Heart on a white circle at the image's inline end (Trendyol). 44 dp target.
class _FavoriteButton extends ConsumerWidget {
  const _FavoriteButton({required this.product, required this.saved});

  final ProductCardModel product;
  final bool saved;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = DooryTokens.of(context);
    final scheme = Theme.of(context).colorScheme;
    // BACKEND: AVAILABLE POST/DELETE /favorites (auth). Guests are sent to
    // login first; the heart is saved for them after signing in.
    return IconButton(
      tooltip: saved ? DooryStrings.removeFavorite : DooryStrings.addFavorite,
      onPressed: () {
        final pending = saved ? null : PendingFavorite(product);
        if (!requireAccount(context, ref, then: pending)) return;
        ref.read(favoritesProvider.notifier).toggle(product);
      },
      icon: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surface,
          shape: BoxShape.circle,
          boxShadow: const [
            BoxShadow(color: DooryColors.shadowFavorite, blurRadius: 3),
          ],
        ),
        child: SizedBox.square(
          dimension: 26,
          child: Icon(
            saved ? Icons.favorite : Icons.favorite_border,
            size: 16,
            color: saved ? tokens.danger : scheme.onSurfaceVariant,
          ),
        ),
      ),
      style: IconButton.styleFrom(
        minimumSize: const Size(44, 44),
        padding: EdgeInsets.zero,
      ),
    );
  }
}
