import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/price_format.dart';
import '../../core/l10n/favorites_strings.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/widgets/chrome.dart';
import '../../data/models/catalog_models.dart';
import '../../data/repositories/providers.dart';
import '../../data/repositories/repo_result.dart';
import '../product/add_to_cart.dart';

TextStyle _t(
  double size,
  FontWeight weight, [
  Color color = DooryColors.textPrimary,
]) => TextStyle(
  fontFamily: 'Cairo',
  fontSize: size,
  fontWeight: weight,
  color: color,
);

/// One product the shopper set an alert on from the product page. The ids
/// are local (`price-watches`, `stock-watches`); the product is read from the
/// public `GET /products/{id}`.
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

  @override
  ConsumerState<AlertRowCard> createState() => _AlertRowCardState();
}

class _AlertRowCardState extends ConsumerState<AlertRowCard> {
  bool _busy = false;

  Future<void> _add(ProductDetailModel product) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await addProductToCart(context, ref, product);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(productProvider(widget.productId));
    if (async.isLoading && !async.hasValue) {
      return const SkeletonBox(height: 144);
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

  Widget _row(ProductDetailModel product) {
    final photo = product.photoUrls.isEmpty ? null : product.photoUrls.first;
    final buyable = product.available && product.canPurchase;
    final price = product.priceSyp;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => pushProduct(
          context,
          product.slug.isEmpty ? '${product.id}' : product.slug,
        ),
        child: Padding(
          padding: const EdgeInsetsDirectional.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: SizedBox(
                  width: 82,
                  height: 116,
                  child: photo == null
                      ? const _NoPhoto()
                      : CachedNetworkImage(
                          imageUrl: photo,
                          fit: BoxFit.cover,
                          memCacheWidth: 246,
                          placeholder: (context, _) =>
                              const SkeletonBox(height: double.infinity),
                          errorWidget: (context, _, _) => const _NoPhoto(),
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              product.storeName ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _t(14, FontWeight.w700),
                            ),
                          ),
                          _deleteButton(),
                        ],
                      ),
                      Text(
                        product.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _t(
                          14,
                          FontWeight.w400,
                          DooryColors.textSecondary,
                        ),
                      ),
                      if (price != null && price > 0) ...[
                        const SizedBox(height: 4),
                        Text(
                          formatSyp(price),
                          style: _t(16, FontWeight.w700, DooryColors.cardPrice),
                        ),
                      ],
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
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
                        ],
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
                                  Text(
                                    FavoritesStrings.inStockNow,
                                    style: _t(
                                      12,
                                      FontWeight.w600,
                                      DooryColors.success,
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
                      if (buyable) ...[
                        const SizedBox(height: 8),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: SizedBox(
                            width: 113,
                            height: 33,
                            child: OutlinedButton(
                              key: const ValueKey('alert-row-add'),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(113, 33),
                                padding: EdgeInsets.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                side: const BorderSide(
                                  color: DooryColors.primary,
                                  width: 1.5,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                              onPressed: _busy ? null : () => _add(product),
                              child: _busy
                                  ? const SizedBox.square(
                                      dimension: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Text(
                                      FavoritesStrings.addToCart,
                                      style: _t(
                                        13,
                                        FontWeight.w700,
                                        DooryColors.primary,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ],
                    ],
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
      height: 28,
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
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _t(12, FontWeight.w600, color),
            ),
          ),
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
