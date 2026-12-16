import 'package:material_ui/material_ui.dart';

import '../../core/l10n/shop_strings.dart';
import '../../core/l10n/store_strings.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/widgets/chrome.dart';
import '../../core/widgets/product_card.dart';
import '../../core/widgets/product_shelf.dart';
import '../../core/widgets/ui_kit.dart';
import '../../data/models/catalog_models.dart';
import '../listing/catalog_widgets.dart';
import 'store_feed.dart';

/// Red «غير مدعوم» marker for store sections the server does not send.
class StoreMissingTag extends StatelessWidget {
  const StoreMissingTag({this.label = StoreStrings.unsupported, super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: DooryTypography.cardMeta(
        context,
        color: DooryColors.backendMissing,
      ).copyWith(fontWeight: FontWeight.w600),
    );
  }
}

/// Section title row: title, optional red tag, optional «عرض الكل».
class StoreSectionTitle extends StatelessWidget {
  const StoreSectionTitle({
    required this.title,
    this.missing = false,
    this.onViewAll,
    this.maxLines = 1,
    super.key,
  });

  final String title;
  final bool missing;
  final VoidCallback? onViewAll;

  /// Null lets a long title wrap instead of ending in «…».
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    // Same end inset and «عرض الكل» button as the Home shelf headers
    // (ProductShelf: end 8, ShelfViewAllButton).
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 8, 8),
      child: Row(
        children: [
          Flexible(
            child: Text(
              title,
              maxLines: maxLines,
              overflow: maxLines == null ? null : TextOverflow.ellipsis,
              style: DooryTypography.shelf(context),
            ),
          ),
          if (missing) ...[const SizedBox(width: 8), const StoreMissingTag()],
          const Spacer(),
          if (onViewAll != null) ...[
            const SizedBox(width: 8),
            ShelfViewAllButton(onPressed: onViewAll),
          ],
        ],
      ),
    );
  }
}

/// «الصفحة الرئيسية»: offers carousel, best sellers, exclusive offers,
/// campaigns, then every product of the store in a 2-column grid.
class StoreHomeTab extends StatefulWidget {
  const StoreHomeTab({
    required this.store,
    required this.feed,
    required this.onShopAll,
    super.key,
  });

  final StoreModel store;
  final StoreProductsFeed feed;

  /// Opens the «المنتجات» tab.
  final VoidCallback onShopAll;

  @override
  State<StoreHomeTab> createState() => _StoreHomeTabState();
}

class _StoreHomeTabState extends State<StoreHomeTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final feed = widget.feed;
    return NotificationListener<ScrollNotification>(
      onNotification: (note) {
        if (note.metrics.axis == Axis.vertical &&
            note.metrics.extentAfter < 600) {
          feed.loadMore();
        }
        return false;
      },
      child: ListenableBuilder(
        listenable: feed,
        builder: (context, _) => CustomScrollView(
          key: const PageStorageKey('store-home'),
          slivers: [
            SliverToBoxAdapter(
              child: StoreOffersCarousel(onShopNow: widget.onShopAll),
            ),
            SliverToBoxAdapter(
              child: _BestSellers(
                items: widget.store.products.take(10).toList(),
                onViewAll: widget.onShopAll,
              ),
            ),
            SliverToBoxAdapter(
              child: _ExclusiveOffers(onTap: widget.onShopAll),
            ),
            const SliverToBoxAdapter(child: _Campaigns()),
            SliverToBoxAdapter(
              child: Row(
                key: const ValueKey('store-home-others'),
                children: [
                  const Expanded(
                    child: StoreSectionTitle(
                      key: ValueKey('store-home-others-title'),
                      title: StoreStrings.otherProducts,
                      maxLines: null,
                    ),
                  ),
                  if (feed.sample)
                    const Padding(
                      padding: EdgeInsetsDirectional.only(end: 16),
                      child: DemoLabel(),
                    ),
                ],
              ),
            ),
            if (feed.items.isEmpty && !feed.loading)
              const SliverToBoxAdapter(
                child: EmptyState(
                  icon: Icons.inventory_2_outlined,
                  title: ShopStrings.storeNoProducts,
                ),
              )
            else
              ProductGridSliver(items: feed.items, swipeImages: true),
            if (feed.loadingMore || feed.loading)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsetsDirectional.only(bottom: 24),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Sample promo cards with an `x/5` counter.
///
/// BACKEND: MISSING store banners (GET /banners has no store filter or
/// store placement).
class StoreOffersCarousel extends StatefulWidget {
  const StoreOffersCarousel({required this.onShopNow, super.key});

  final VoidCallback onShopNow;

  @override
  State<StoreOffersCarousel> createState() => _StoreOffersCarouselState();
}

class _StoreOffersCarouselState extends State<StoreOffersCarousel> {
  final _controller = PageController(viewportFraction: 0.92);
  var _index = 0;

  static const _colors = <Color>[
    DooryColors.tileTerracotta,
    DooryColors.tileTeal,
    DooryColors.tileViolet,
    DooryColors.tileRose,
    DooryColors.tileGreen,
  ];
  static const _icons = <IconData>[
    Icons.local_offer_outlined,
    Icons.new_releases_outlined,
    Icons.local_shipping_outlined,
    Icons.shopping_bag_outlined,
    Icons.celebration_outlined,
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const banners = StoreStrings.banners;
    return Padding(
      key: const ValueKey('store-home-banner'),
      padding: const EdgeInsetsDirectional.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsetsDirectional.fromSTEB(16, 0, 16, 6),
            child: StoreMissingTag(label: StoreStrings.sampleUnsupported),
          ),
          SizedBox(
            height: 168,
            child: PageView.builder(
              controller: _controller,
              itemCount: banners.length,
              onPageChanged: (index) => setState(() => _index = index),
              itemBuilder: (context, index) => Padding(
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 4),
                child: _BannerCard(
                  title: banners[index].title,
                  subtitle: banners[index].subtitle,
                  color: _colors[index % _colors.length],
                  icon: _icons[index % _icons.length],
                  counter: StoreStrings.bannerCounter(
                    _index + 1,
                    banners.length,
                  ),
                  onShopNow: widget.onShopNow,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BannerCard extends StatelessWidget {
  const _BannerCard({
    required this.title,
    required this.subtitle,
    required this.color,
    required this.icon,
    required this.counter,
    required this.onShopNow,
  });

  final String title;
  final String subtitle;
  final Color color;
  final IconData icon;
  final String counter;
  final VoidCallback onShopNow;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: ColoredBox(
        color: color,
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 12, 16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: DooryTypography.page(context)
                              .copyWith(color: DooryColors.textOnStrong),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: DooryTypography.label(context)
                              .copyWith(color: DooryColors.textOnStrong),
                        ),
                        const Spacer(),
                        Material(
                          color: DooryColors.surface,
                          shape: const StadiumBorder(),
                          child: InkWell(
                            customBorder: const StadiumBorder(),
                            onTap: onShopNow,
                            child: Padding(
                              padding: const EdgeInsetsDirectional.symmetric(
                                horizontal: 14,
                                vertical: 6,
                              ),
                              child: Text(
                                StoreStrings.shopNow,
                                style: DooryTypography.labelStrong(context),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 104,
                    height: 104,
                    decoration: const BoxDecoration(
                      color: Color(0x33FFFFFF),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, size: 56, color: DooryColors.surface),
                  ),
                ],
              ),
            ),
            PositionedDirectional(
              end: 10,
              bottom: 10,
              child: Container(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 8,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xB3000000),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  counter,
                  textDirection: TextDirection.ltr,
                  style: DooryTypography.cardMeta(
                    context,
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

/// BACKEND: MISSING a best-selling sort (GET /products sorts only newest,
/// price_asc, price_desc): shows the store's newest products, marked red.
class _BestSellers extends StatelessWidget {
  const _BestSellers({required this.items, required this.onViewAll});

  final List<ProductCardModel> items;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    const width = 150.0;
    final viewers = ProductCardMetrics.anyViewers(items);
    final height = ProductCardMetrics.cardHeight(
      width,
      ProductCardMetrics.scaleOf(context),
      showViewers: viewers,
    );
    return Column(
      key: const ValueKey('store-home-best'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StoreSectionTitle(
          title: StoreStrings.bestSellers,
          missing: true,
          onViewAll: onViewAll,
        ),
        SizedBox(
          height: height,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
            itemCount: items.length,
            separatorBuilder: (context, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) => ProductCard(
              product: items[index],
              width: width,
              showViewers: viewers,
            ),
          ),
        ),
      ],
    );
  }
}

/// BACKEND: MISSING store offers / coupons for followers.
class _ExclusiveOffers extends StatelessWidget {
  const _ExclusiveOffers({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('store-home-exclusive'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const StoreSectionTitle(
          title: StoreStrings.exclusiveOffers,
          missing: true,
        ),
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
          child: Material(
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Ink(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [DooryColors.primary, DooryColors.primaryHover],
                  ),
                ),
                padding: const EdgeInsetsDirectional.all(16),
                child: Row(
                  children: [
                    const Icon(
                      Icons.workspace_premium_outlined,
                      size: 40,
                      color: DooryColors.textOnStrong,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            StoreStrings.exclusiveTitle,
                            style: DooryTypography.labelStrong(context)
                                .copyWith(color: DooryColors.textOnStrong),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            StoreStrings.exclusiveBody,
                            style: DooryTypography.label(context)
                                .copyWith(color: DooryColors.textOnStrong),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right,
                      color: DooryColors.textOnStrong,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// BACKEND: MISSING store campaigns (ad campaigns are admin-only, no buyer
/// endpoint per store).
class _Campaigns extends StatelessWidget {
  const _Campaigns();

  static const _tiles = <(Color, IconData)>[
    (DooryColors.shortcutTeal, Icons.local_shipping_outlined),
    (DooryColors.shortcutRose, Icons.percent),
    (DooryColors.shortcutGreen, Icons.redeem_outlined),
    (DooryColors.shortcutCyan, Icons.weekend_outlined),
    (DooryColors.shortcutTerracotta, Icons.card_giftcard_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    const labels = StoreStrings.campaignTiles;
    return Column(
      key: const ValueKey('store-home-campaigns'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const StoreSectionTitle(title: StoreStrings.campaigns, missing: true),
        SizedBox(
          height: 116,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
            itemCount: labels.length,
            separatorBuilder: (context, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final (color, icon) = _tiles[index % _tiles.length];
              return Container(
                width: 96,
                padding: const EdgeInsetsDirectional.all(8),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: const BoxDecoration(
                        color: DooryColors.surface,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, color: DooryColors.primary),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      labels[index],
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: DooryTypography.cardMeta(
                        context,
                        color: DooryColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
