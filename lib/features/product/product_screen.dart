import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format/price_format.dart';
import '../../core/l10n/card_strings.dart';
import '../../core/l10n/doory_strings.dart';
import '../../core/l10n/pdp_strings.dart';
import '../../core/l10n/shop_strings.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/widgets/chrome.dart';
import '../../core/widgets/product_shelf.dart';
import '../../core/widgets/sample_badge.dart';
import '../../core/widgets/social_proof_ticker.dart';
import '../../core/widgets/ui_kit.dart';
import '../../core/widgets/verified_seller_badge.dart';
import '../../data/account/account_scope.dart';
import '../../data/favorites/favorites_controller.dart';
import '../../data/models/catalog_models.dart';
import '../../data/models/commerce_models.dart';
import '../../data/models/product_engagement_models.dart';
import '../auth/account_gate.dart';
import '../auth/session_controller.dart';
import '../search/browsing_history.dart';
import '../../data/repositories/providers.dart';
import '../../data/repositories/repo_result.dart';
import '../account/local_preferences.dart';
import '../cart/cart_controller.dart';
import '../store/store_screen.dart';
import 'add_to_cart.dart';
import 'pdp_mock.dart';
import 'pdp_sheets.dart';
import 'pdp_shipping_alerts.dart';
import 'pdp_widgets.dart';

/// Product detail page, laid out after Trendyol's PDP (40–49 captures):
/// search top bar, tall gallery, white blocks on a grey page, in-page
/// expanders and sheets, and a sticky price + «إضافة إلى السلة» bar.
///
/// Section order: gallery, special-code strip, title (price + ticker),
/// seller, campaigns («العروض المتوفرة»), expected delivery,
/// shipping-info card (shipping, commitments, returns), options,
/// price-drop and back-in-stock alerts, features, description,
/// questions, reviews, other sellers, same-store shelf, more.
///
/// Live data: `GET /products/{id}` via [productProvider] (name, photos,
/// brand, price, struck price, option prices, options, store and its rating,
/// category, rating, description, attributes, badges, campaign, share link),
/// `GET /products/{id}/reviews`, `GET /products/{id}/questions`,
/// `GET /stores/{slug}` (same-store shelf), `GET /cities` and
/// `GET /payment-guide`. What the API lacks keeps sample content with the
/// neutral grey «تجريبي» pill ([SampleBadge.neutral], MD-33) and a
/// `BACKEND: MISSING` tag.
class ProductScreen extends ConsumerStatefulWidget {
  const ProductScreen({required this.ref, this.card, super.key});

  final String ref;

  /// The card the shopper tapped, when they came from a list. Browsing
  /// history keeps its struck price, discount, and brand.
  final ProductCardModel? card;

  @override
  ConsumerState<ProductScreen> createState() => _ProductScreenState();
}

class _ProductScreenState extends ConsumerState<ProductScreen> {
  int? _historyId;
  int? _optionId;

  /// True once the gallery has scrolled out under the top bar: the heart
  /// and share icons then move from the floating gallery buttons into the bar.
  bool _pastGallery = false;
  String? _city;

  /// The page list's scroll offset: the floating gallery buttons follow it
  /// to stay inside the visible part of the photo (MD-38).
  final _scroll = ValueNotifier<double>(0);

  /// The gallery block, measured on screen (MD-38) instead of assuming its
  /// height from the 4/5 ratio.
  final _galleryKey = GlobalKey();

  /// Last measured gallery height, used once the lazy list has dropped the
  /// gallery far above the screen.
  double? _galleryHeight;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// True once the gallery's bottom edge is at or above the top bar's bottom
  /// edge, i.e. the photo has fully gone. The gallery is the first child of
  /// the page list and the list starts right under the bar, so that is
  /// `pixels >= gallery height`, with the height measured from the laid-out
  /// gallery (positions read during a scroll notification are a frame old,
  /// sizes are not).
  bool _galleryGone(ScrollNotification notification, double fallback) {
    final gallery = _galleryKey.currentContext?.findRenderObject();
    if (gallery is RenderBox && gallery.hasSize) {
      _galleryHeight = gallery.size.height;
    }
    return notification.metrics.pixels >= (_galleryHeight ?? fallback);
  }

  ProductDetailModel? _product(RepoResult<ProductDetailModel>? result) {
    return switch (result) {
      RepoOk<ProductDetailModel>(:final data) => data,
      RepoUnavailable<ProductDetailModel>(:final sample) => sample,
      _ => null,
    };
  }

  ProductOptionModel? _selected(ProductDetailModel product) {
    if (product.options.isEmpty) return null;
    for (final option in product.options) {
      if (option.id == _optionId) return option;
    }
    // A single option is chosen for the shopper, as on Trendyol.
    return product.options.length == 1 ? product.options.first : null;
  }

  Future<void> _toggleFavorite(ProductDetailModel product, bool saved) async {
    // BACKEND: AVAILABLE POST /favorites, DELETE /favorites/{product_id} (auth; signed-in buyers only: guests go to login, then it is saved)
    // The detail payload knows the category and share link that a card lacks,
    // so the Favorites filters and «مشاركة» work without another call.
    final pending = saved
        ? null
        : PendingFavorite(
            product.toCard(),
            categoryId: product.categoryId,
            categoryName: product.categoryName,
            shareUrl: product.shareUrl,
          );
    if (!requireAccount(context, ref, then: pending)) return;
    await ref
        .read(favoritesProvider.notifier)
        .toggle(
          product.toCard(),
          categoryId: product.categoryId,
          categoryName: product.categoryName,
          shareUrl: product.shareUrl,
        );
    if (mounted) {
      showToast(
        context,
        saved ? ShopStrings.removedFromFavorites : ShopStrings.addedToFavorites,
      );
    }
  }

  Future<void> _addToCart(ProductDetailModel product) {
    return addProductToCart(
      context,
      ref,
      product,
      selectedId: _optionId,
      onOptionPicked: (id) {
        if (mounted) setState(() => _optionId = id);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final id = parseProductRef(widget.ref);
    if (id == null) {
      return Scaffold(
        appBar: AppBar(),
        body: StatusMessage(
          title: DooryStrings.notFoundProduct,
          actionLabel: DooryStrings.browseCategories,
          onAction: () => context.go('/categories'),
        ),
      );
    }
    final async = ref.watch(productProvider(id));
    final result = async.asData?.value;
    final product = _product(result);
    if (product != null && _historyId != product.id) {
      // Saved once per opened product, after the frame (a provider cannot
      // change while building).
      // The server records the view on this GET /products/{id} (signed in);
      // no extra view call. BACKEND: AVAILABLE
      _historyId = product.id;
      final entry = HistoryEntry.fromDetail(product, tapped: widget.card);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(browsingHistoryProvider.notifier).record(entry);
      });
    }
    final saved =
        product != null &&
        ref.watch(favoritesProvider).any((item) => item.id == product.id);
    // Only a fallback before the gallery is first laid out: the switch uses
    // the gallery's measured position (_galleryGone).
    final galleryHeight =
        MediaQuery.sizeOf(context).width / pdpGalleryAspectRatio;

    return Scaffold(
      backgroundColor: DooryColors.surfaceSubtle,
      appBar: _PdpTopBar(
        product: product,
        saved: saved,
        showActions: _pastGallery && product != null,
        onFavorite: product == null
            ? null
            : () => _toggleFavorite(product, saved),
      ),
      bottomNavigationBar: product == null
          ? null
          : _StickyBuyBar(
              product: product,
              option: _selected(product),
              onAdd: () => _addToCart(product),
            ),
      body: async.when(
        loading: () => const _PdpSkeleton(),
        error: (error, stack) => StatusMessage(
          title: DooryStrings.unavailableProduct,
          actionLabel: DooryStrings.retry,
          onAction: () => ref.invalidate(productProvider(id)),
        ),
        data: (result) {
          void retry() => ref.invalidate(productProvider(id));
          if (result is RepoNotFound<ProductDetailModel>) {
            return StatusMessage(
              title: DooryStrings.notFoundProduct,
              actionLabel: DooryStrings.browseCategories,
              onAction: () => context.go('/categories'),
            );
          }
          if (result case RepoRejected<ProductDetailModel>(:final message)) {
            return StatusMessage(
              title: message,
              actionLabel: DooryStrings.retry,
              onAction: retry,
            );
          }
          final product = _product(result);
          if (product == null) {
            return StatusMessage(
              title: DooryStrings.unavailableProduct,
              actionLabel: DooryStrings.retry,
              onAction: retry,
            );
          }
          return NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (notification.depth == 0 &&
                  notification.metrics.axis == Axis.vertical) {
                _scroll.value = notification.metrics.pixels;
                final pastGallery = _galleryGone(notification, galleryHeight);
                // Rebuild only when the threshold flips, not on every pixel.
                if (pastGallery != _pastGallery) {
                  setState(() => _pastGallery = pastGallery);
                }
              }
              return false;
            },
            child: RefreshIndicator(
              onRefresh: () async => retry(),
              child: _PdpBody(
                product: product,
                saved: saved,
                actionsInBar: _pastGallery,
                scroll: _scroll,
                galleryKey: _galleryKey,
                selected: _selected(product),
                city: _city,
                onFavorite: () => _toggleFavorite(product, saved),
                onOption: (value) => setState(() => _optionId = value),
                onCity: (value) => setState(() => _city = value),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _PdpTopBar extends ConsumerWidget implements PreferredSizeWidget {
  const _PdpTopBar({
    required this.product,
    required this.saved,
    required this.showActions,
    required this.onFavorite,
  });

  final ProductDetailModel? product;
  final bool saved;

  /// Heart and share show in the bar only once the gallery (and its
  /// floating buttons) has scrolled away, as on Trendyol.
  final bool showActions;
  final VoidCallback? onFavorite;

  static const _actionMotion = Duration(milliseconds: 220);

  /// One bar slot that animates in/out with the gallery threshold. The slot's
  /// width grows and shrinks with the animation, so the search pill eases
  /// aside while the cart (pinned to the end edge) and the back button never
  /// move. Hidden, the button leaves the tree.
  static Widget _animatedSlot({required Widget? child, required String key}) {
    return AnimatedSwitcher(
      duration: _actionMotion,
      reverseDuration: _actionMotion,
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeOut,
      transitionBuilder: (child, animation) => SizeTransition(
        sizeFactor: animation,
        axis: Axis.horizontal,
        // Centred on both axes: keeps the icon on the cart's row.
        alignment: Alignment.center,
        child: FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.6, end: 1).animate(animation),
            child: child,
          ),
        ),
      ),
      child: child ?? SizedBox.shrink(key: ValueKey('$key-slot')),
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(60);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cartCount = ref.watch(cartCountProvider);
    return AppBar(
      toolbarHeight: 60,
      titleSpacing: 0,
      backgroundColor: DooryColors.surface,
      surfaceTintColor: Colors.transparent,
      leading: const BackButton(),
      title: _SearchPill(onTap: () => pushSearch(context)),
      actions: [
        _animatedSlot(
          key: 'pdp-bar-favorite',
          child: showActions
              ? IconButton(
                  key: const ValueKey('pdp-bar-favorite'),
                  tooltip: saved
                      ? DooryStrings.removeFavorite
                      : DooryStrings.addFavorite,
                  onPressed: onFavorite,
                  icon: Icon(
                    saved ? Icons.favorite : Icons.favorite_border,
                    color: saved ? DooryColors.primary : null,
                  ),
                )
              : null,
        ),
        _animatedSlot(
          key: 'pdp-bar-share',
          child: showActions
              ? IconButton(
                  key: const ValueKey('pdp-bar-share'),
                  tooltip: PdpStrings.share,
                  onPressed: () => showPdpShareSheet(
                    context,
                    url: product!.shareUrl,
                    name: product!.name,
                    text: product!.shareText,
                  ),
                  icon: const Icon(Icons.share_outlined),
                )
              : null,
        ),
        IconButton(
          key: const ValueKey('pdp-bar-cart'),
          tooltip: PdpStrings.cart,
          onPressed: () => context.go('/cart'),
          icon: Badge(
            isLabelVisible: cartCount > 0,
            label: Text(cartCount > 99 ? '99+' : '$cartCount'),
            backgroundColor: DooryColors.primary,
            textColor: DooryColors.textOnStrong,
            child: const Icon(Icons.shopping_cart_outlined),
          ),
        ),
        const SizedBox(width: 4),
      ],
      bottom: const PreferredSize(
        preferredSize: Size.fromHeight(1),
        child: Divider(height: 1, color: DooryColors.border),
      ),
    );
  }
}

class _SearchPill extends StatelessWidget {
  const _SearchPill({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Semantics(
      button: true,
      label: PdpStrings.searchHint,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          height: 40,
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: DooryColors.surfaceSubtle,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              const Icon(Icons.search, size: 20, color: DooryColors.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  PdpStrings.searchHint,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: DooryTypography.label(context).copyWith(color: muted),
                ),
              ),
              // BACKEND: MISSING visual (image) search endpoint
              Icon(Icons.photo_camera_outlined, size: 20, color: muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _PdpSkeleton extends StatelessWidget {
  const _PdpSkeleton();

  @override
  Widget build(BuildContext context) {
    return const SingleChildScrollView(
      child: Column(
        children: [
          AspectRatio(aspectRatio: 4 / 5, child: SkeletonBox(height: 400)),
          Padding(
            padding: EdgeInsetsDirectional.all(16),
            child: Column(
              children: [
                SkeletonBox(height: 24),
                SizedBox(height: 8),
                SkeletonBox(height: 48),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PdpBody extends ConsumerWidget {
  const _PdpBody({
    required this.product,
    required this.saved,
    required this.actionsInBar,
    required this.scroll,
    required this.galleryKey,
    required this.selected,
    required this.city,
    required this.onFavorite,
    required this.onOption,
    required this.onCity,
  });

  final ProductDetailModel product;
  final bool saved;
  final bool actionsInBar;
  final ValueListenable<double> scroll;
  final GlobalKey galleryKey;
  final ProductOptionModel? selected;
  final String? city;
  final VoidCallback onFavorite;
  final ValueChanged<int> onOption;
  final ValueChanged<String> onCity;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final description = product.description;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsetsDirectional.only(bottom: 16),
      children: [
        _GalleryBlock(
          key: galleryKey,
          product: product,
          saved: saved,
          actionsInBar: actionsInBar,
          scroll: scroll,
          onFavorite: onFavorite,
        ),
        // BACKEND: AVAILABLE GET /products/{id} → campaign_badge (hidden when null)
        if (product.campaign != null)
          _SpecialCodeStrip(campaign: product.campaign!),
        _TitleBlock(product: product),
        _SellerBlock(product: product),
        _CampaignsBlock(campaign: product.campaign),
        _DeliveryBlock(city: city, onCity: onCity),
        const PdpShippingInfoCard(),
        if (product.options.isNotEmpty)
          _OptionsBlock(
            product: product,
            selected: selected,
            onOption: onOption,
          ),
        PdpAlertsCard(productId: product.id),
        // BACKEND: AVAILABLE GET /products/{id} → buyer_attributes[{label,value}] (hidden when empty)
        if (product.attributes.isNotEmpty)
          PdpExpandable(
            title: PdpStrings.featuresTitle,
            summary: _featuresSummary(product.attributes),
            child: _FeaturesTable(attributes: product.attributes),
          ),
        if (description != null && description.isNotEmpty)
          PdpExpandable(
            title: PdpStrings.descriptionTitle,
            initiallyExpanded: true,
            // MD-34: the arrow turns like «ميزات المنتج» (same PdpExpandable
            // AnimatedRotation, 200 ms): down while open, back when closed.
            child: PdpReadMore(text: description, trimLines: 4),
          ),
        _QuestionsBlock(productId: product.id, sellerName: product.storeName),
        _ReviewsBlock(product: product),
        const _OtherSellersBlock(),
        // BACKEND: AVAILABLE GET /products/{id}/recommendations → similar
        // (hidden when empty or on failure). related / also_viewed unused.
        _SimilarShelf(product: product),
        if (product.storeSlug != null)
          // BACKEND: AVAILABLE GET /stores/{slug} → products (same-store shelf, live).
          _SameStore(slug: product.storeSlug!, productId: product.id),
        _MoreBlock(product: product),
      ],
    );
  }

  static String _featuresSummary(List<ProductAttribute> attributes) {
    final shown = attributes.take(2).map((e) => '${e.label}: ${e.value}');
    final more = attributes.length - 2;
    return '${shown.join('، ')}${more > 0 ? ' ...+$more' : ''}';
  }
}

class _GalleryBlock extends StatelessWidget {
  const _GalleryBlock({
    required this.product,
    required this.saved,
    required this.actionsInBar,
    required this.scroll,
    required this.onFavorite,
    super.key,
  });

  final ProductDetailModel product;
  final bool saved;

  /// Once true the heart and share have moved into the top bar: the floating
  /// buttons fade and shrink away (same timing as the bar icons) and stop
  /// taking taps.
  final bool actionsInBar;

  /// The page scroll offset (MD-38): keeps the buttons in the visible part.
  final ValueListenable<double> scroll;
  final VoidCallback onFavorite;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: DooryColors.surface,
      child: PdpGallery(
        // Photos stay on the server URLs from GET /products/{id}.
        urls: product.photoUrls,
        name: product.name,
        overlays: [
          // BACKEND: AVAILABLE GET /products/{id} → badges[{code,label}]; green top-start chip slot, as on Trendyol
          if (product.sample)
            const PositionedDirectional(
              top: 12,
              start: 12,
              child: SampleBadge.neutral(),
            )
          else if (product.badgeLabels.isNotEmpty)
            PositionedDirectional(
              top: 12,
              start: 12,
              child: _GalleryBadge(label: product.badgeLabels.first),
            ),
          // MD-38: pinned 8 px under the top bar while any of the photo is
          // on screen (they used to scroll off with the top of the photo
          // long before the photo had gone), clamped inside the gallery.
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, box) => ValueListenableBuilder<double>(
                valueListenable: scroll,
                builder: (context, offset, _) {
                  // Less photo left than the stacked buttons need: put them
                  // side by side so both stay on the remaining strip.
                  final visible = box.maxHeight - math.max(0.0, offset);
                  final sideBySide =
                      visible < _PinnedActionsLayout.stackedExtent;
                  return CustomSingleChildLayout(
                    delegate: _PinnedActionsLayout(
                      scroll: scroll,
                      textDirection: Directionality.of(context),
                    ),
                    child: Flex(
                      direction: sideBySide ? Axis.horizontal : Axis.vertical,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _GalleryAction(
                          hidden: actionsInBar,
                          child: PdpRoundButton(
                            key: const ValueKey('pdp-gallery-favorite'),
                            tooltip: saved
                                ? DooryStrings.removeFavorite
                                : DooryStrings.addFavorite,
                            icon: saved
                                ? Icons.favorite
                                : Icons.favorite_border,
                            color: saved ? DooryColors.primary : null,
                            onTap: onFavorite,
                          ),
                        ),
                        const SizedBox.square(dimension: 8),
                        _GalleryAction(
                          hidden: actionsInBar,
                          child: PdpRoundButton(
                            key: const ValueKey('pdp-gallery-share'),
                            tooltip: PdpStrings.share,
                            icon: Icons.share_outlined,
                            onTap: () => showPdpShareSheet(
                              context,
                              url: product.shareUrl,
                              name: product.name,
                              text: product.shareText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Places the gallery buttons [inset] from the gallery's end edge and [inset]
/// under the visible top of the photo: `scroll` px down while the photo
/// slides under the top bar, never past the gallery's bottom edge.
class _PinnedActionsLayout extends SingleChildLayoutDelegate {
  _PinnedActionsLayout({required this.scroll, required this.textDirection})
    : super(relayout: scroll);

  static const inset = 8.0;

  /// Two 48 px round buttons, the 8 px gap and both insets.
  static const stackedExtent = 48.0 * 2 + 8 + inset * 2;

  final ValueListenable<double> scroll;
  final TextDirection textDirection;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    // At the end the buttons sit on the gallery's bottom edge.
    final lowest = math.max(inset, size.height - childSize.height);
    final top = (inset + math.max(0.0, scroll.value)).clamp(inset, lowest);
    final x = textDirection == TextDirection.rtl
        ? inset
        : size.width - childSize.width - inset;
    return Offset(x, top);
  }

  @override
  bool shouldRelayout(_PinnedActionsLayout oldDelegate) =>
      oldDelegate.scroll != scroll ||
      oldDelegate.textDirection != textDirection;
}

/// Green product badge chip (`badges[0].label`) on the gallery.
class _GalleryBadge extends StatelessWidget {
  const _GalleryBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('pdp-gallery-badge'),
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: 8,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: DooryColors.success,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: DooryTypography.cardMeta(
          context,
          color: DooryColors.textOnStrong,
        ),
      ),
    );
  }
}

/// A floating gallery button that fades and shrinks to 60% (and stops taking
/// taps) while its twin animates into the top bar.
class _GalleryAction extends StatelessWidget {
  const _GalleryAction({required this.hidden, required this.child});

  final bool hidden;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: hidden,
      child: AnimatedOpacity(
        opacity: hidden ? 0 : 1,
        duration: _PdpTopBar._actionMotion,
        curve: Curves.easeOut,
        child: AnimatedScale(
          scale: hidden ? 0.6 : 1,
          duration: _PdpTopBar._actionMotion,
          curve: Curves.easeOut,
          child: child,
        ),
      ),
    );
  }
}

class _SpecialCodeStrip extends StatelessWidget {
  const _SpecialCodeStrip({required this.campaign});

  final ProductCampaign campaign;

  @override
  Widget build(BuildContext context) {
    // BACKEND: AVAILABLE GET /products/{id} → campaign_badge {title, detail, code}
    // BACKEND: MISSING campaign end time (no countdown; the title shows instead)
    final live = _pdpCampaign(campaign);
    return Material(
      color: DooryColors.primary,
      child: InkWell(
        onTap: () => showPdpCampaignSheet(context, live, sample: false),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 12, 8),
          child: Row(
            children: [
              const Icon(
                Icons.confirmation_number_outlined,
                color: DooryColors.textOnStrong,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                PdpStrings.specialCode,
                style: DooryTypography.labelStrong(context)
                    .copyWith(color: DooryColors.textOnStrong),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  campaign.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: DooryTypography.label(context)
                      .copyWith(color: DooryColors.textOnStrong),
                ),
              ),
              const PdpRowChevron(color: DooryColors.textOnStrong),
            ],
          ),
        ),
      ),
    );
  }
}

class _TitleBlock extends ConsumerWidget {
  const _TitleBlock({required this.product});

  final ProductDetailModel product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rating = product.averageRating;
    return PdpBlock(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (product.sample) ...[
            const SampleBadge.neutral(),
            const SizedBox(height: 6),
          ],
          Semantics(
            header: true,
            child: Text.rich(
              TextSpan(
                children: [
                  // BACKEND: AVAILABLE GET /products/{id} → brand_name (store name when there is no brand)
                  if (product.sellerLabel != null)
                    TextSpan(
                      text: '${product.sellerLabel} ',
                      style: DooryTypography.productTitle(context)
                          .copyWith(fontWeight: FontWeight.w700),
                    ),
                  TextSpan(
                    text: product.name,
                    style: DooryTypography.productTitle(context),
                  ),
                ],
              ),
            ),
          ),
          if (product.categoryName != null && product.categorySlug != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 4),
              child: InkWell(
                onTap: () => pushCategory(context, product.categorySlug!),
                child: Text(
                  product.categoryName!,
                  style: DooryTypography.label(context)
                      .copyWith(color: DooryColors.primary),
                ),
              ),
            ),
          if (rating != null) ...[
            const SizedBox(height: 8),
            InkWell(
              onTap: () => _openReviews(context, ref, product),
              child: Padding(
                padding: const EdgeInsetsDirectional.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Text(
                      rating.toStringAsFixed(1),
                      style: DooryTypography.labelStrong(context),
                    ),
                    const SizedBox(width: 4),
                    StarsRow(rating: rating.round(), size: 16),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        PdpStrings.ratingsCount(product.reviewsCount),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: DooryTypography.label(context),
                      ),
                    ),
                    const PdpRowChevron(size: 18),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: _PdpSocialProof(product: product)),
              const SizedBox(width: 8),
              // Marks the sample favourites line of the ticker.
              const SampleBadge.neutral(),
            ],
          ),
          if (!product.available || !product.canPurchase) ...[
            const SizedBox(height: 8),
            Text(
              !product.available
                  ? DooryStrings.soldOut
                  : DooryStrings.cannotPurchase,
              style: DooryTypography.labelStrong(context)
                  .copyWith(color: DooryColors.danger),
            ),
          ],
        ],
      ),
    );
  }
}

/// Social-proof ticker on the product page: live views, then the sample
/// favorites count. Replaces the old static «1.2K+ من التفضيلات» line.
class _PdpSocialProof extends StatelessWidget {
  const _PdpSocialProof({required this.product});

  final ProductDetailModel product;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = DooryTypography.label(context);
    final viewers = product.viewers;
    return SocialProofTicker(
      style: style,
      iconColor: scheme.onSurfaceVariant,
      height: 20,
      messages: [
        // BACKEND: AVAILABLE `viewer_activity {count, window_hours}`
        // on GET /products/{id}.
        if (viewers != null)
          SocialProofMessage(
            icon: Icons.visibility_outlined,
            spans: [
              const TextSpan(text: CardStrings.viewersLead),
              TextSpan(
                text: '${viewers.count}',
                style: style.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              TextSpan(text: CardStrings.viewersTail(viewers.windowHours)),
            ],
          ),
        // BACKEND: MISSING per-product favorites count (no `favorites_count`
        // on GET /products/{id}). The number is sample data.
        SocialProofMessage(
          icon: Icons.favorite_border,
          color: DooryColors.textSecondary,
          spans: [
            TextSpan(
              text: CardStrings.favoritedBy(CardStrings.sampleFavoritesCount),
            ),
          ],
        ),
      ],
    );
  }
}

Future<void> _openReviews(
  BuildContext context,
  WidgetRef ref,
  ProductDetailModel product,
) async {
  // BACKEND: AVAILABLE GET /products/{id}/reviews
  final result = await ref.read(productReviewPageProvider(product.id).future);
  if (!context.mounted) return;
  final reviews = result is RepoOk<ProductReviewPage>
      ? result.data.items
      : const <Review>[];
  await showPdpReviewsSheet(
    context,
    reviews: reviews,
    averageRating: product.averageRating,
    reviewsCount: product.reviewsCount,
    sellerName: product.storeName,
  );
}

class _DeliveryBlock extends ConsumerWidget {
  const _DeliveryBlock({required this.city, required this.onCity});

  final String? city;
  final ValueChanged<String> onCity;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // BACKEND: AVAILABLE GET /cities (picker list; sample list until it loads)
    final citiesResult = ref.watch(deliveryCitiesProvider).asData?.value;
    final cities = citiesResult is RepoOk<List<CityModel>>
        ? [for (final item in citiesResult.data) item.name]
        : null;
    return PdpBlock(
      child: Column(
        children: [
          Row(
            children: [
              const Icon(
                Icons.event_available_outlined,
                color: DooryColors.primary,
                size: 22,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      city == null
                          ? PdpStrings.expectedDelivery
                          : PdpStrings.deliverTo(city!),
                      style: DooryTypography.labelStrong(context),
                    ),
                    // BACKEND: MISSING delivery date estimate per product/city
                    // (`buyer_delivery_rows` holds planning placeholders only).
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            PdpMock.expectedDelivery,
                            style: DooryTypography.label(context)
                                .copyWith(color: DooryColors.textSecondary),
                          ),
                        ),
                        const SizedBox(width: 6),
                        const SampleBadge.neutral(),
                      ],
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: DooryColors.primary,
                  side: const BorderSide(color: DooryColors.primary),
                  shape: const StadiumBorder(),
                  minimumSize: const Size(44, 36),
                  padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: 10,
                  ),
                ),
                onPressed: () async {
                  final picked = await showPdpCitySheet(
                    context,
                    city,
                    cities: cities,
                  );
                  if (picked != null) onCity(picked);
                },
                icon: const Icon(Icons.location_on_outlined, size: 18),
                label: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 110),
                  child: Text(
                    city ?? PdpStrings.chooseAddress,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 20),
          Row(
            children: [
              const Icon(
                Icons.local_shipping_outlined,
                color: DooryColors.success,
                size: 22,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  PdpStrings.fastDelivery,
                  style: DooryTypography.label(context),
                ),
              ),
              // BACKEND: MISSING fast-delivery eligibility per product/area
              const SampleBadge.neutral(),
            ],
          ),
        ],
      ),
    );
  }
}

/// A live `campaign_badge` in the shape the campaign rows and sheet use.
PdpCampaign _pdpCampaign(ProductCampaign campaign) => PdpCampaign(
  title: campaign.title,
  detail: campaign.detail ?? '',
  code: campaign.code,
);

class _CampaignsBlock extends StatelessWidget {
  const _CampaignsBlock({required this.campaign});

  /// The product's live `campaign_badge`, if any.
  final ProductCampaign? campaign;

  @override
  Widget build(BuildContext context) {
    // BACKEND: AVAILABLE GET /products/{id} → campaign_badge (one campaign)
    // BACKEND: MISSING more campaigns per product and the free-delivery
    // threshold: that row stays a sample with the neutral marker.
    final rows = <(PdpCampaign, bool)>[
      if (campaign != null) (_pdpCampaign(campaign!), false),
      (PdpMock.campaigns.last, true),
    ];
    return PdpBlock(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    PdpStrings.campaignsTitle,
                    style: DooryTypography.section(context).copyWith(
                      fontSize: 16,
                      height: 20 / 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final (campaign, sample) in rows)
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 8),
              child: InkWell(
                onTap: () =>
                    showPdpCampaignSheet(context, campaign, sample: sample),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 8, 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: DooryColors.border),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: DooryColors.primary,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Icon(
                          Icons.local_offer_outlined,
                          size: 18,
                          color: DooryColors.textOnStrong,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              campaign.title,
                              style: DooryTypography.labelStrong(context),
                            ),
                            Text(
                              campaign.endsIn != null
                                  ? PdpStrings.endsIn(campaign.endsIn!)
                                  : PdpStrings.appliedAtCheckout,
                              style: DooryTypography.cardMeta(
                                context,
                                color: DooryColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (sample) ...[
                        const SizedBox(width: 6),
                        const SampleBadge.neutral(),
                      ],
                      const PdpRowChevron(),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _OptionsBlock extends StatelessWidget {
  const _OptionsBlock({
    required this.product,
    required this.selected,
    required this.onOption,
  });

  final ProductDetailModel product;
  final ProductOptionModel? selected;
  final ValueChanged<int> onOption;

  @override
  Widget build(BuildContext context) {
    final options = product.options;
    final first = selected ?? options.first;
    return PdpBlock(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PdpHeader(
            title: PdpStrings.optionsTitle,
            trailing: Text(
              PdpStrings.optionsAvailable(options.length),
              style: DooryTypography.label(context),
            ),
          ),
          const SizedBox(height: 10),
          PdpOptionBoxes(
            options: options,
            selectedId: selected?.id,
            onSelect: onOption,
          ),
          if (options.length > 1) ...[
            const SizedBox(height: 12),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () async {
                final picked = await showPdpVariantSheet(
                  context,
                  product: product,
                  selectedId: selected?.id,
                );
                if (picked != null) onOption(picked);
              },
              child: Container(
                height: 48,
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: DooryColors.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        selected?.label ??
                            PdpStrings.chooseOption(
                              first.label,
                              options.length - 1,
                            ),
                        style: DooryTypography.label(context),
                      ),
                    ),
                    const Icon(Icons.keyboard_arrow_down),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FeaturesTable extends StatelessWidget {
  const _FeaturesTable({required this.attributes});

  final List<ProductAttribute> attributes;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < attributes.length; i++)
          Container(
            color: i.isEven ? DooryColors.surfaceSubtle : DooryColors.surface,
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 10,
              vertical: 10,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    attributes[i].label,
                    style: DooryTypography.label(context),
                  ),
                ),
                Expanded(
                  child: Text(
                    attributes[i].value,
                    style: DooryTypography.labelStrong(context),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _SellerBlock extends ConsumerWidget {
  const _SellerBlock({required this.product});

  final ProductDetailModel product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = product.storeName;
    final slug = product.storeSlug;
    if (name == null) return const SizedBox.shrink();
    final followKey = slug ?? '${product.storeId}';
    final following = ref
        .watch(localIdSetProvider(followedStoresKey))
        .contains(followKey);
    return PdpBlock(
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: DooryColors.primarySubtle,
            child: Text(
              name.characters.first,
              style: DooryTypography.section(context)
                  .copyWith(color: DooryColors.primary),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              onTap: slug == null ? null : () => pushStore(context, slug),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: DooryTypography.labelStrong(context),
                        ),
                      ),
                      if (product.storeVerified != false) ...[
                        const SizedBox(width: 4),
                        // BACKEND: MISSING store verified flag (grey sample tick)
                        VerifiedSellerBadge(
                          sample: product.storeVerified == null,
                          neutral: true,
                        ),
                      ],
                      // BACKEND: AVAILABLE GET /products/{id} → store.average_rating (hidden when null)
                      if (product.storeAverageRating != null) ...[
                        const SizedBox(width: 6),
                        Container(
                          key: const ValueKey('pdp-seller-score'),
                          padding: const EdgeInsetsDirectional.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: DooryColors.success,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            product.storeAverageRating!.toStringAsFixed(1),
                            style: DooryTypography.cardMeta(
                              context,
                              color: DooryColors.textOnStrong,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // BACKEND: AVAILABLE POST/DELETE /stores/{slug}/follow (auth; signed-in buyers only: guests go to login, then it is followed)
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: following
                      ? DooryColors.textSecondary
                      : DooryColors.primary,
                  side: BorderSide(
                    color: following ? DooryColors.border : DooryColors.primary,
                  ),
                  minimumSize: const Size(72, 36),
                ),
                onPressed: () async {
                  final pending = following ? null : PendingFollow(followKey);
                  if (!requireAccount(context, ref, then: pending)) return;
                  final now = await ref
                      .read(localIdSetProvider(followedStoresKey).notifier)
                      .toggle(followKey);
                  if (context.mounted) {
                    showToast(
                      context,
                      now
                          ? (ref.read(accountUserIdProvider) != null
                                ? ShopStrings.followed
                                : PdpStrings.followedOnDevice)
                          : PdpStrings.unfollowed,
                    );
                  }
                },
                child: Text(
                  following ? PdpStrings.following : PdpStrings.follow,
                ),
              ),
              const SizedBox(height: 2),
              if (product.storeFollowersCount == null)
                const SampleBadge.neutral(),
              // BACKEND: AVAILABLE GET /products/{id} → store.followers_count
              // (grey sample only when the field is absent).
              Text(
                PdpStrings.followers(
                  product.storeFollowersCount ?? PdpMock.sellerFollowers,
                ),
                key: const ValueKey('pdp-seller-followers'),
                style: DooryTypography.cardMeta(
                  context,
                  color: product.storeFollowersCount == null
                      ? DooryColors.textMuted
                      : DooryColors.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 24.11.2026 | 15:53: short enough for the question card's header row.
String _questionDate(DateTime? value) {
  if (value == null) return '';
  final local = value.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.day)}.${two(local.month)}.${local.year} | '
      '${two(local.hour)}:${two(local.minute)}';
}

/// «اسأل البائع» (MD-36). Asking needs an account: a guest is sent to login
/// (the same gate as favourites and follow) and comes back to the page.
void _askSeller(BuildContext context, WidgetRef ref, int productId) {
  if (!requireAccount(context, ref)) return;
  showPdpAskSheet(
    context,
    // BACKEND: AVAILABLE POST /products/{id}/questions (auth; pending review)
    submit: (text) => ref
        .read(productEngagementRepositoryProvider)
        .submitQuestion(productId, text),
    onSent: () => ref.invalidate(productQuestionsProvider(productId)),
  );
}

class _QuestionsBlock extends ConsumerWidget {
  const _QuestionsBlock({required this.productId, required this.sellerName});

  final int productId;
  final String? sellerName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // BACKEND: AVAILABLE GET /products/{id}/questions (live; empty list shows
    // the empty message, never samples). POST /products/{id}/questions is wired
    // in _askSeller (auth; new questions are pending moderation).
    final async = ref.watch(productQuestionsProvider(productId));
    final result = async.asData?.value;
    final page = result is RepoOk<ProductQuestionPage> ? result.data : null;
    final questions = [
      for (final item in page?.items ?? const <ProductQuestion>[])
        PdpQuestion(
          author: item.author ?? PdpStrings.anonymousAsker,
          date: _questionDate(item.createdAt),
          question: item.question,
          answer: item.answer,
        ),
    ];
    return PdpBlock(
      padding: const EdgeInsetsDirectional.fromSTEB(0, 14, 0, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
            child: PdpHeader(
              title: PdpStrings.questionsTitle,
              actionLabel: questions.isEmpty
                  ? null
                  : PdpStrings.all(page?.total ?? questions.length),
              onAction: questions.isEmpty
                  ? null
                  : () => showPdpQuestionsSheet(
                      context,
                      questions: questions,
                      sellerName: sellerName,
                      onAsk: () => _askSeller(context, ref, productId),
                    ),
            ),
          ),
          const SizedBox(height: 8),
          if (async.isLoading)
            const Padding(
              padding: EdgeInsetsDirectional.symmetric(horizontal: 16),
              child: LinearProgressIndicator(),
            )
          else if (page == null)
            Padding(
              padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      DooryStrings.unavailable,
                      style: DooryTypography.label(context),
                    ),
                  ),
                  TextButton(
                    onPressed: () =>
                        ref.invalidate(productQuestionsProvider(productId)),
                    child: const Text(DooryStrings.retry),
                  ),
                ],
              ),
            )
          else if (questions.isEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
              child: Text(
                PdpStrings.noQuestions,
                key: const ValueKey('pdp-no-questions'),
                style: DooryTypography.label(context),
              ),
            )
          else
            SizedBox(
              height: 230,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
                itemCount: questions.length,
                separatorBuilder: (context, index) => const SizedBox(width: 10),
                itemBuilder: (context, index) => SingleChildScrollView(
                  child: PdpQuestionCard(
                    question: questions[index],
                    sellerName: sellerName,
                    width: 280,
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 0),
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
              ),
              onPressed: () => _askSeller(context, ref, productId),
              icon: const Icon(Icons.help_outline),
              label: const Text(PdpStrings.askQuestion),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReviewsBlock extends ConsumerWidget {
  const _ReviewsBlock({required this.product});

  final ProductDetailModel product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // BACKEND: AVAILABLE GET /products/{id}/reviews (live list; empty shows
    // the empty message). Author name is MISSING: cards say «متسوّق».
    final async = ref.watch(productReviewPageProvider(product.id));
    final result = async.asData?.value;
    final failed = !async.isLoading && result is! RepoOk<ProductReviewPage>;
    final reviews = result is RepoOk<ProductReviewPage>
        ? result.data.items
        : const <Review>[];
    final rating = product.averageRating;
    return PdpBlock(
      padding: const EdgeInsetsDirectional.fromSTEB(0, 14, 0, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
            child: PdpHeader(
              title: PdpStrings.reviewsTitle,
              actionLabel: PdpStrings.all(product.reviewsCount),
              onAction: () => _openReviews(context, ref, product),
            ),
          ),
          if (rating != null)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 16, 8),
              child: Row(
                children: [
                  Text(
                    rating.toStringAsFixed(1),
                    style: DooryTypography.page(context),
                  ),
                  const SizedBox(width: 6),
                  StarsRow(rating: rating.round(), size: 16),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      PdpStrings.ratingsCount(product.reviewsCount),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DooryTypography.label(context),
                    ),
                  ),
                ],
              ),
            ),
          if (async.isLoading)
            const Padding(
              padding: EdgeInsetsDirectional.symmetric(horizontal: 16),
              child: LinearProgressIndicator(),
            )
          else if (failed)
            Padding(
              padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      DooryStrings.unavailable,
                      style: DooryTypography.label(context),
                    ),
                  ),
                  TextButton(
                    onPressed: () =>
                        ref.invalidate(productReviewPageProvider(product.id)),
                    child: const Text(DooryStrings.retry),
                  ),
                ],
              ),
            )
          else if (reviews.isEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
              child: Text(
                ShopStrings.noReviews,
                style: DooryTypography.label(context),
              ),
            )
          else
            SizedBox(
              // Taller only when a shown review carries a seller reply (MD-34),
              // the same height as the questions rail.
              height: reviews.take(6).any((r) => r.sellerReply != null)
                  ? 230
                  : 150,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
                itemCount: reviews.length.clamp(0, 6),
                separatorBuilder: (context, index) => const SizedBox(width: 10),
                itemBuilder: (context, index) => InkWell(
                  onTap: () => _openReviews(context, ref, product),
                  child: SingleChildScrollView(
                    child: PdpReviewCard(
                      review: reviews[index],
                      width: 260,
                      sellerName: product.storeName,
                    ),
                  ),
                ),
              ),
            ),
          _AddReviewButton(product: product),
        ],
      ),
    );
  }
}

/// «أضف تقييمك» (MD-35): only for a signed-in buyer who may review the
/// product and has not yet; hidden for guests (nothing to gate: a guest
/// cannot have bought it).
class _AddReviewButton extends ConsumerWidget {
  const _AddReviewButton({required this.product});

  final ProductDetailModel product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(sessionProvider.select((s) => s.signedIn))) {
      return const SizedBox.shrink();
    }
    // BACKEND: MISSING per-product eligibility (sample, «تجريبي»).
    final result = ref
        .watch(productReviewEligibilityProvider(product.id))
        .asData
        ?.value;
    if (result is! RepoOk<ReviewEligibility> || !result.data.canReview) {
      return const SizedBox.shrink();
    }
    final eligibility = result.data;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 0),
      child: Row(
        children: [
          TextButton.icon(
            key: const ValueKey('pdp-add-review'),
            // BACKEND: AVAILABLE POST /orders/{public_id}/product-reviews
            // (auth; after delivery; sent only with a real order)
            onPressed: () => showPdpAddReviewSheet(
              context,
              eligibility: eligibility,
              submit: (rating, comment) => ref
                  .read(productEngagementRepositoryProvider)
                  .submitReview(
                    orderPublicId: eligibility.orderPublicId!,
                    productId: product.id,
                    rating: rating,
                    comment: comment,
                  ),
              onSent: () {
                ref.invalidate(productReviewPageProvider(product.id));
                ref.invalidate(productReviewEligibilityProvider(product.id));
              },
            ),
            icon: const Icon(Icons.rate_review_outlined),
            label: const Text(PdpStrings.addReview),
          ),
          if (eligibility.sample) const SampleBadge.neutral(),
        ],
      ),
    );
  }
}

class _OtherSellersBlock extends StatelessWidget {
  const _OtherSellersBlock();

  @override
  Widget build(BuildContext context) {
    return PdpBlock(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PdpHeader(
            title: PdpStrings.otherSellersTitle,
            trailing: SampleBadge.neutral(),
          ),
          const SizedBox(height: 8),
          // BACKEND: MISSING other sellers / offers for the same product
          for (final seller in PdpMock.otherSellers)
            Container(
              padding: const EdgeInsetsDirectional.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: DooryColors.border),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                seller.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: DooryTypography.labelStrong(context),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsetsDirectional.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: DooryColors.success,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                seller.score,
                                style: DooryTypography.cardMeta(
                                  context,
                                  color: DooryColors.textOnStrong,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          seller.delivery,
                          style: DooryTypography.cardMeta(context),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          formatSyp(seller.priceSyp),
                          style: DooryTypography.compactPrice(context)
                              .copyWith(color: DooryColors.primary),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () => showNotWired(
                      context,
                      feature: PdpStrings.otherSellersTitle,
                    ),
                    child: const Text(PdpStrings.view),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _MoreBlock extends StatelessWidget {
  const _MoreBlock({required this.product});

  final ProductDetailModel product;

  @override
  Widget build(BuildContext context) {
    return PdpBlock(
      padding: const EdgeInsetsDirectional.symmetric(vertical: 4),
      // ListTile inks need a Material between them and PdpBlock's colour.
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            if (product.storeSlug != null)
              ListTile(
                // Same end inset as the other rows (M3 ListTile defaults to 24).
                contentPadding: const EdgeInsetsDirectional.symmetric(
                  horizontal: pdpRowSideInset,
                ),
                leading: const Icon(Icons.storefront_outlined),
                title: const Text(PdpStrings.viewStore),
                trailing: const PdpRowChevron(),
                onTap: () => pushStore(context, product.storeSlug!),
              ),
            ListTile(
              contentPadding: const EdgeInsetsDirectional.symmetric(
                horizontal: pdpRowSideInset,
              ),
              leading: const Icon(Icons.flag_outlined),
              title: const Text(ShopStrings.reportListing),
              trailing: const PdpRowChevron(),
              // BACKEND: AVAILABLE POST /abuse-reports (auth; not wired)
              onTap: () =>
                  showNotWired(context, feature: ShopStrings.reportFeature),
            ),
          ],
        ),
      ),
    );
  }
}

/// Sticky bottom bar: price on the start side, orange add-to-cart at the end.
class _StickyBuyBar extends ConsumerWidget {
  const _StickyBuyBar({
    required this.product,
    required this.option,
    required this.onAdd,
  });

  final ProductDetailModel product;
  final ProductOptionModel? option;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final optionBlocks = option != null && !option!.available;
    final canPurchase =
        product.available && product.canPurchase && !optionBlocks;
    // The chosen option's own price, else the product's.
    final price = option?.priceSyp ?? product.priceSyp;
    final compare = option != null
        ? option!.compareAtSyp
        : product.compareAtSyp;
    final percent = option != null
        ? option!.discountPercent
        : product.discountPercent;
    final struck =
        price != null &&
        compare != null &&
        compare > price &&
        (percent ?? 0) > 0;
    return Material(
      color: DooryColors.surface,
      child: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: DooryColors.border)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 8),
            child: Row(
              children: [
                Expanded(
                  // MD-40: the button is a little wider than the price
                  // block (13 : 12 of the row).
                  flex: product.available ? 12 : 4,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // BACKEND: AVAILABLE GET /products/{id} → price_syp, compare_at_syp, discount_percent, options[].price_syp/compare_at_syp/discount_percent
                      // MD-40: struck price (15 px, grey, visible line) and
                      // a 20 dp discount chip stacked above the price.
                      if (price != null && struck)
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                formatSypDigits(compare),
                                key: const ValueKey('pdp-old-price'),
                                style: DooryTypography.cardMeta(context)
                                    .copyWith(
                                      fontSize: 15,
                                      height: 20 / 15,
                                      fontWeight: FontWeight.w500,
                                      color: DooryColors.textMuted,
                                      decoration: TextDecoration.lineThrough,
                                      decorationColor: DooryColors.textMuted,
                                      decorationThickness: 1.6,
                                    ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                key: const ValueKey('pdp-discount-chip'),
                                height: 20,
                                alignment: Alignment.center,
                                padding: const EdgeInsetsDirectional.symmetric(
                                  horizontal: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: DooryColors.primarySubtle,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  CardStrings.discountBadge(percent!),
                                  key: const ValueKey('pdp-discount'),
                                  style:
                                      DooryTypography.cardMeta(
                                        context,
                                        color: DooryColors.primary,
                                      ).copyWith(
                                        fontSize: 13,
                                        height: 16 / 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (price != null)
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            formatSyp(price),
                            key: const ValueKey('pdp-price'),
                            // MD-38: clearly bigger and bold.
                            style: DooryTypography.pdpPrice(context).copyWith(
                              color: DooryColors.primary,
                              fontSize: 28,
                              height: 32 / 28,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      if (product.priceIsEstimate)
                        Text(
                          DooryStrings.estimate,
                          style: DooryTypography.cardMeta(context),
                        )
                      else if (option != null)
                        Text(
                          option!.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: DooryTypography.cardMeta(context),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                if (product.available)
                  // MD-40: «أضف إلى السلة» takes 13/25 of the row (≈ 52%,
                  // slightly wider than the price block), 48 high.
                  Expanded(
                    flex: 13,
                    child: FilledButton(
                      key: const ValueKey('pdp-add-to-cart'),
                      style: FilledButton.styleFrom(
                        backgroundColor: DooryColors.primary,
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsetsDirectional.symmetric(
                          horizontal: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: canPurchase ? onAdd : null,
                      child: Text(
                        canPurchase
                            ? PdpStrings.addToCart
                            : PdpStrings.unavailable,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                else
                  Expanded(
                    flex: 6,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      // BACKEND: AVAILABLE POST /product-watches
                      // {product_id, back_in_stock} (auth). On-device only.
                      onPressed: () =>
                          toggleStockWatch(context, ref, product.id),
                      icon: const Icon(Icons.notifications_active_outlined),
                      label: const Text(PdpStrings.notifyMe),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// «منتجات مشابهة»: the same shelf as the same-store section, fed by
/// `similar[]`. «عرض الكل» opens the existing «منتجات مشابهة» page.
class _SimilarShelf extends ConsumerWidget {
  const _SimilarShelf({required this.product});

  final ProductDetailModel product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = ref.watch(productSimilarProvider(product.id)).asData?.value;
    final items = result is RepoOk<List<ProductCardModel>>
        ? result.data
        : const <ProductCardModel>[];
    if (items.isEmpty) return const SizedBox.shrink();
    return Container(
      key: const ValueKey('pdp-similar-shelf'),
      margin: const EdgeInsetsDirectional.only(bottom: 8),
      color: DooryColors.surface,
      padding: const EdgeInsetsDirectional.symmetric(vertical: 8),
      child: ProductShelf(
        title: PdpStrings.similarProductsTitle,
        products: items,
        onViewAll: () => pushSimilar(
          context,
          product.id,
          name: product.name,
          categoryId: product.categoryId,
        ),
      ),
    );
  }
}

class _SameStore extends ConsumerWidget {
  const _SameStore({required this.slug, required this.productId});

  final String slug;
  final int productId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(storeProvider(slug));
    final result = async.asData?.value;
    if (result == null) return const SizedBox.shrink();
    // BACKEND: AVAILABLE GET /stores/{slug} → products. Only live data shows;
    // a sample fallback store is hidden rather than passed off as real.
    final store = switch (result) {
      RepoOk<StoreModel>(:final data) => data,
      _ => null,
    };
    if (store == null) return const SizedBox.shrink();
    final others = [
      for (final item in store.products)
        if (item.id != productId) item,
    ];
    if (others.isEmpty) return const SizedBox.shrink();
    return Container(
      key: const ValueKey('pdp-same-store-shelf'),
      margin: const EdgeInsetsDirectional.only(bottom: 8),
      color: DooryColors.surface,
      padding: const EdgeInsetsDirectional.symmetric(vertical: 8),
      child: ProductShelf(
        title: PdpStrings.similarTitle,
        products: others,
        sample: store.sample,
        onViewAll: () => pushStore(context, slug),
      ),
    );
  }
}
