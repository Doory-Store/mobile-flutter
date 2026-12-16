import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/doory_strings.dart';
import '../../core/routing/home_collection.dart';
import '../../data/demo/demo_data.dart';
import '../../data/models/catalog_models.dart';
import '../../data/models/product_query.dart';
import '../../data/repositories/providers.dart';
import '../../data/repositories/repo_result.dart';
import 'listing_state.dart';

class ListingController extends FamilyNotifier<ListingState, String> {
  CancelToken? _cancel;
  var _generation = 0;
  late String _slug;

  /// A load-more that failed is not retried on every scroll notification;
  /// [rearmLoadMore] (the user scrolled away from the end) lifts the block.
  var _loadMoreBlocked = false;

  @override
  ListingState build(String arg) {
    _slug = arg;
    ref.onDispose(() => _cancel?.cancel());
    Future<void>.microtask(reload);
    return ListingState.initial(arg);
  }

  Future<void> refresh() async {
    ref.invalidate(categoriesProvider);
    await reload();
  }

  Future<void> reload() => _fetch(reset: true);

  void rearmLoadMore() => _loadMoreBlocked = false;

  Future<void> loadMore() async {
    if (_loadMoreBlocked || state.loading || state.loadingMore) return;
    if (state.page >= state.lastPage) return;
    if (state.failure != ListingFailure.none && state.items.isEmpty) return;
    await _fetch(reset: false);
  }

  Future<void> setSort(ProductSort sort) async {
    state = state.copyWith(sort: sort, priceRangeError: false);
    await reload();
  }

  Future<void> applyPrice(int? min, int? max) async {
    if (min != null && max != null && min > max) {
      state = state.copyWith(
        updatePrices: true,
        minPrice: min,
        maxPrice: max,
        filters: state.filters.copyWith(minPrice: min, maxPrice: max),
        priceRangeError: true,
      );
      return;
    }
    state = state.copyWith(
      updatePrices: true,
      minPrice: min,
      maxPrice: max,
      filters: state.filters.copyWith(
        minPrice: min,
        maxPrice: max,
        clearPrice: min == null && max == null,
      ),
      priceRangeError: false,
    );
    await reload();
  }

  Future<void> applyFilters(ListingFilters filters) async {
    if (filters.minPrice != null &&
        filters.maxPrice != null &&
        filters.minPrice! > filters.maxPrice!) {
      state = state.copyWith(
        filters: filters,
        updatePrices: true,
        minPrice: filters.minPrice,
        maxPrice: filters.maxPrice,
        priceRangeError: true,
      );
      return;
    }
    state = state.copyWith(
      filters: filters,
      updatePrices: true,
      minPrice: filters.minPrice,
      maxPrice: filters.maxPrice,
      priceRangeError: false,
    );
    await reload();
  }

  Future<void> clearFilters() => applyFilters(ListingFilters.empty);

  Future<void> _fetch({required bool reset}) async {
    final generation = ++_generation;
    if (reset) _loadMoreBlocked = false;
    _cancel?.cancel();
    final cancel = CancelToken();
    _cancel = cancel;
    final sort = state.sort;
    final minPrice = state.minPrice;
    final maxPrice = state.maxPrice;

    state = state.copyWith(
      loading: reset,
      loadingMore: !reset,
      failure: ListingFailure.none,
      clearMessage: true,
      items: reset ? const [] : null,
      priceRangeError: false,
    );

    // The whole catalog needs no category lookup: `/products` without a
    // `category` filter lists every visible product.
    // A brand listing (`brand:<id>`) is the whole catalog filtered by
    // `brand_id`, with no category lookup either.
    final brandId = brandIdFromListingKey(_slug);
    final wholeCatalog = _slug == allProductsKey || brandId != null;
    CategoryNode? node;
    if (!wholeCatalog) {
      final categories = await ref.read(categoriesProvider.future);
      if (generation != _generation) return;

      final nodes = switch (categories) {
        RepoOk<List<CategoryNode>>(:final data) => data,
        RepoUnavailable<List<CategoryNode>>(:final sample) => sample,
        _ => null,
      };
      node = nodes == null ? null : findCategory(nodes, _slug);
      if (categories is RepoOk<List<CategoryNode>> && node == null) {
        state = state.copyWith(
          loading: false,
          loadingMore: false,
          failure: ListingFailure.notFound,
          items: const [],
        );
        return;
      }
      if (node == null) {
        final demo = DemoData.listingFor(_slug);
        state = state.copyWith(
          loading: false,
          loadingMore: false,
          failure: ListingFailure.unavailable,
          sample: demo != null,
          items: demo?.items ?? const [],
          total: demo?.meta.total ?? 0,
          lastPage: demo?.meta.lastPage ?? 1,
          page: 1,
          message: DooryStrings.resultsMayBeSample,
        );
        return;
      }
    }

    final nextPage = reset ? 1 : state.page + 1;
    if (!reset && nextPage > state.lastPage) {
      state = state.copyWith(loading: false, loadingMore: false);
      return;
    }

    final result = await ref
        .read(catalogRepositoryProvider)
        .products(
          ProductsQuery(
            categoryId: state.filters.categoryId ?? node?.id,
            brandId: brandId,
            brandSlugs: state.filters.brandSlugs,
            features: state.filters.featurePairs,
            // MD-64: page 1 asks for `filter_options` (`filters={}` at least).
            withFilterOptions: reset,
            sort: sort,
            minPriceSyp: state.filters.minPrice ?? minPrice,
            maxPriceSyp: state.filters.maxPrice ?? maxPrice,
            page: clampPage(nextPage, reset ? nextPage : state.lastPage),
            perPage: 24,
          ),
          categorySlug: wholeCatalog ? null : _slug,
          cancelToken: cancel,
        );
    if (generation != _generation) return;

    if (!reset && result is! RepoOk<ProductPage>) {
      // A failed next page keeps the products already shown (no error screen
      // replacing the list) and stops asking until the user scrolls away from
      // the end and back.
      _loadMoreBlocked = true;
      state = state.copyWith(loading: false, loadingMore: false);
      return;
    }

    switch (result) {
      case RepoOk<ProductPage>(:final data):
        final merged = reset ? data.items : _merge(state.items, data.items);
        state = state.copyWith(
          loading: false,
          loadingMore: false,
          items: merged,
          page: data.meta.page,
          lastPage: data.meta.lastPage,
          total: data.meta.total,
          sample: false,
          failure: ListingFailure.none,
          categoryName: node?.name,
          children: node?.children,
          rootCategoryId: node?.id,
          clearMessage: true,
          filterOptions: reset ? data.filterOptions : null,
        );
      case RepoUnavailable<ProductPage>(:final sample, :final message):
        state = state.copyWith(
          loading: false,
          loadingMore: false,
          items: reset ? (sample?.items ?? const []) : state.items,
          page: sample?.meta.page ?? state.page,
          lastPage: sample?.meta.lastPage ?? state.lastPage,
          total: sample?.meta.total ?? state.total,
          sample: sample != null,
          failure: ListingFailure.unavailable,
          message: sample == null
              ? DooryStrings.unavailable
              : DooryStrings.resultsMayBeSample,
          categoryName: node?.name,
          children: node?.children,
          rootCategoryId: node?.id,
        );
        if (message != null && sample == null) {
          state = state.copyWith(message: message);
        }
      case RepoRejected<ProductPage>(:final message):
        state = state.copyWith(
          loading: false,
          loadingMore: false,
          items: const [],
          sample: false,
          failure: ListingFailure.rejected,
          message: message,
          categoryName: node?.name,
          children: node?.children,
          rootCategoryId: node?.id,
        );
      case RepoNotFound<ProductPage>():
        state = state.copyWith(
          loading: false,
          loadingMore: false,
          failure: ListingFailure.notFound,
          items: const [],
          categoryName: node?.name,
        );
    }
  }

  List<ProductCardModel> _merge(
    List<ProductCardModel> current,
    List<ProductCardModel> incoming,
  ) {
    final seen = {for (final item in current) item.id};
    return [
      ...current,
      for (final item in incoming)
        if (seen.add(item.id)) item,
    ];
  }
}

final listingProvider =
    NotifierProvider.family<ListingController, ListingState, String>(
      ListingController.new,
    );
