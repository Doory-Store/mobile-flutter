import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/doory_strings.dart';
import '../../core/l10n/shop_strings.dart';
import '../../core/l10n/store_strings.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/widgets/chrome.dart';
import '../../core/widgets/ui_kit.dart';
import '../../data/models/catalog_models.dart';
import '../../data/models/product_query.dart';
import '../../data/repositories/providers.dart';
import '../../data/repositories/repo_result.dart';
import '../listing/catalog_widgets.dart';
import '../listing/listing_filter_screen.dart';
import '../listing/listing_state.dart';
import 'store_feed.dart';

/// «المنتجات»: every product of the store (2 columns) under the categories
/// listing's chip bar (same `ListingChipBar`, sort sheet, filter screen and
/// price / category sheets), scoped to `store={id}`, plus the store's
/// shortcut chips and the in-store search results.
///
/// BACKEND: AVAILABLE on GET /products?store={id} (and /search?store=):
/// sort newest / price_asc / price_desc, price range, category (top-level
/// categories; the listing's other sort rows and filter groups stay greyed
/// «غير مدعوم» as on the categories listing); «جديد» is the newest sort.
/// BACKEND: MISSING «العروض الخاطفة» and «الأكثر مبيعاً» per store
/// (flash sales are global; no best-selling sort).
class StoreProductsTab extends ConsumerStatefulWidget {
  const StoreProductsTab({
    required this.feed,
    required this.onClearSearch,
    super.key,
  });

  final StoreProductsFeed feed;
  final VoidCallback onClearSearch;

  @override
  ConsumerState<StoreProductsTab> createState() => _StoreProductsTabState();
}

class _StoreProductsTabState extends ConsumerState<StoreProductsTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  StoreProductsFeed get _feed => widget.feed;

  /// The listing's filters for the current store query.
  ListingFilters get _filters => ListingFilters(
    categoryId: _feed.query.categoryId,
    minPrice: _feed.query.minPrice,
    maxPrice: _feed.query.maxPrice,
    features: _feed.query.features,
  );

  /// Top-level categories: the category filter rows in the store scope.
  List<CategoryNode> get _categories {
    final result = ref.watch(categoriesProvider).valueOrNull;
    return switch (result) {
      RepoOk<List<CategoryNode>>(:final data) => data,
      RepoUnavailable<List<CategoryNode>>(:final sample) => sample ?? const [],
      _ => const [],
    };
  }

  Future<void> _sort() async {
    final picked = await showSortSheet(context, _feed.query.sort);
    if (picked == null || !mounted) return;
    await _feed.setQuery(_feed.query.copyWith(sort: picked));
  }

  Future<void> _apply(ListingFilters? next) async {
    if (next == null || !mounted) return;
    await _feed.setQuery(
      _feed.query.copyWith(
        categoryId: next.categoryId,
        clearCategory: next.categoryId == null,
        minPrice: next.minPrice,
        maxPrice: next.maxPrice,
        clearPrice: !next.hasPrice,
        features: next.features,
      ),
    );
  }

  Future<void> _filter() async {
    final query = _feed.query;
    final next = await ListingFilterScreen.open(
      context,
      initial: _filters,
      sort: query.sort,
      children: _categories,
      storeId: _feed.store.id,
      searchQuery: query.isSearch ? query.q : null,
    );
    await _apply(next);
  }

  Future<void> _price() async {
    final next = await showPriceFilterSheet(context, initial: _filters);
    await _apply(next);
  }

  Future<void> _category() async {
    final next = await showCategoryFilterSheet(
      context,
      initial: _filters,
      children: _categories,
    );
    await _apply(next);
  }

  void _unsupported() => showToast(context, StoreStrings.chipUnsupported);

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return NotificationListener<ScrollNotification>(
      onNotification: (note) {
        if (note.metrics.axis == Axis.vertical &&
            note.metrics.extentAfter < 600) {
          _feed.loadMore();
        }
        return false;
      },
      child: ListenableBuilder(
        listenable: _feed,
        builder: (context, _) {
          final query = _feed.query;
          return CustomScrollView(
            key: const PageStorageKey('store-products'),
            slivers: [
              SliverToBoxAdapter(
                child: ListingChipBar(
                  key: const ValueKey('store-product-chips'),
                  sort: query.sort,
                  filters: _filters,
                  rootCategoryId: null,
                  children: _categories,
                  onSort: _sort,
                  onFilter: _filter,
                  onPrice: _price,
                  onCategory: _category,
                  extraChips: [
                    _Chip(
                      label: StoreStrings.flashDeals,
                      icon: Icons.bolt,
                      missing: true,
                      onTap: _unsupported,
                    ),
                    _Chip(
                      label: StoreStrings.bestSellers,
                      missing: true,
                      onTap: _unsupported,
                    ),
                    _Chip(
                      label: StoreStrings.newest,
                      selected: query.sort == ProductSort.newest,
                      onTap: () => _feed.setQuery(
                        query.copyWith(sort: ProductSort.newest),
                      ),
                    ),
                  ],
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 8)),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 8, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          query.isSearch
                              ? StoreStrings.searchResults(query.q!.trim())
                              : DooryStrings.productCount(
                                  _feed.total ?? _feed.items.length,
                                ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: DooryTypography.labelStrong(context),
                        ),
                      ),
                      if (_feed.sample) const DemoLabel(),
                      if (query.isSearch)
                        IconButton(
                          tooltip: StoreStrings.clearSearch,
                          onPressed: widget.onClearSearch,
                          icon: const Icon(Icons.close, size: 18),
                        ),
                    ],
                  ),
                ),
              ),
              if (_feed.loading)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsetsDirectional.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                )
              else if (_feed.error != null && _feed.items.isEmpty)
                SliverToBoxAdapter(
                  child: StatusMessage(
                    title: _feed.error!.isEmpty
                        ? DooryStrings.unavailable
                        : _feed.error!,
                    actionLabel: DooryStrings.retry,
                    onAction: () => _feed.setQuery(query),
                  ),
                )
              else if (_feed.items.isEmpty)
                SliverToBoxAdapter(
                  child: EmptyState(
                    icon: Icons.inventory_2_outlined,
                    title: !query.isDefault
                        ? StoreStrings.noResults
                        : ShopStrings.storeNoProducts,
                  ),
                )
              else
                ProductGridSliver(items: _feed.items, swipeImages: true),
              if (_feed.loadingMore)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsetsDirectional.only(bottom: 24),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.onTap,
    this.icon,
    this.selected = false,
    this.missing = false,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final bool missing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = missing
        ? DooryColors.backendMissing
        : (selected ? DooryColors.primary : DooryColors.textPrimary);
    return SizedBox(
      height: DooryFilterChip.height,
      child: Material(
        color: selected ? DooryColors.primarySubtle : DooryColors.surface,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? DooryColors.primary : DooryColors.border,
          ),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 12),
            child: SizedBox(
              height: DooryFilterChip.height,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 16, color: color),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    missing ? '$label · ${StoreStrings.unsupported}' : label,
                    style: DooryTypography.label(context)
                        .copyWith(color: color),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
