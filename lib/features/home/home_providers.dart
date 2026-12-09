import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/catalog_models.dart';
import '../../data/models/product_query.dart';
import '../../data/repositories/providers.dart';
import '../../data/repositories/repo_result.dart';

/// «عروض اليوم» sample: real discounted products from `GET /products`,
/// biggest discount first. Used only while `flash_sale_products` is empty.
// BACKEND: MISSING a card payload per flash-sale item (sale price, original
// price, sold %): `flash_sales[].items` carries option ids only and
// `flash_sale_products` is empty on live (9 Dec 2026). No discount filter on
// `/products` either, so the sample filters on the phone.
final homeDealsSampleProvider = FutureProvider<List<ProductCardModel>>((
  ref,
) async {
  final cancel = CancelToken();
  ref.onDispose(cancel.cancel);
  final result = await ref
      .watch(catalogRepositoryProvider)
      .products(const ProductsQuery(perPage: 50), cancelToken: cancel);
  final items = switch (result) {
    RepoOk<ProductPage>(:final data) => data.items,
    _ => const <ProductCardModel>[],
  };
  final discounted = [
    for (final item in items)
      if ((item.discountPercent ?? 0) > 0) item,
  ]..sort((a, b) => (b.discountPercent ?? 0).compareTo(a.discountPercent ?? 0));
  return discounted.take(10).toList(growable: false);
});

/// A «مجموعات للتصفح» card: a category preview built on the phone.
class HomeBundle {
  const HomeBundle({
    required this.categoryId,
    required this.slug,
    required this.name,
    required this.photos,
    required this.count,
    this.minPrice,
  });

  final int categoryId;
  final String slug;
  final String name;
  final List<String?> photos;
  final int count;
  final int? minPrice;
}

/// «مجموعات للتصفح» sample: the first 6 level-2 categories (level 1 when
/// there are none), 4 products each from `GET /products?category=`.
// BACKEND: MISSING bundles: no `/bundles` or `/collections` (404 on live).
// Needed: `GET /bundles` → `{data: [{id, slug, title, image, products[],
// bundle_price_syp, compare_at_syp}]}` and `GET /bundles/{slug}`.
final homeBundlesProvider = FutureProvider<List<HomeBundle>>((ref) async {
  final categories = await ref.watch(categoriesProvider.future);
  final roots = switch (categories) {
    RepoOk<List<CategoryNode>>(:final data) => data,
    _ => const <CategoryNode>[],
  };
  final level2 = [for (final root in roots) ...root.children];
  final picks = (level2.isNotEmpty ? level2 : roots).take(6).toList();
  if (picks.isEmpty) return const [];

  final cancel = CancelToken();
  ref.onDispose(cancel.cancel);
  final repo = ref.read(catalogRepositoryProvider);
  final bundles = <HomeBundle>[];
  // At most 3 requests at once.
  for (var start = 0; start < picks.length; start += 3) {
    final chunk = picks.skip(start).take(3).toList();
    final results = await Future.wait([
      for (final node in chunk)
        repo.products(
          ProductsQuery(categoryId: node.id, perPage: 4),
          categorySlug: node.slug,
          cancelToken: cancel,
        ),
    ]);
    for (var i = 0; i < chunk.length; i++) {
      final result = results[i];
      if (result is! RepoOk<ProductPage>) continue;
      final items = result.data.items;
      if (items.length < 3) continue;
      final prices = [
        for (final item in items)
          if (item.priceSyp case final price?) price,
      ];
      bundles.add(
        HomeBundle(
          categoryId: chunk[i].id,
          slug: chunk[i].slug,
          name: chunk[i].name,
          photos: [for (final item in items.take(4)) item.photoUrl],
          count: result.data.meta.total < items.length
              ? items.length
              : result.data.meta.total,
          minPrice: prices.isEmpty
              ? null
              : prices.reduce((a, b) => a < b ? a : b),
        ),
      );
    }
  }
  return bundles.length >= 2 ? bundles : const [];
});

class HomeFeedState {
  const HomeFeedState({
    this.items = const [],
    this.loading = true,
    this.failed = false,
    this.sample = false,
  });

  final List<ProductCardModel> items;
  final bool loading;
  final bool failed;
  final bool sample;
}

/// «أشياء قد تعجبك»: one page of `GET /products` newest first, from page 2
/// (page 1 is «وصل حديثًا»), without ids already shown above. Nothing is
/// appended while scrolling (MD-28); a «عرض الكل» button under the grid
/// opens the full listing, so «فئات شائعة» below stays reachable.
// BACKEND: AVAILABLE `GET /products` (page, per_page, meta.last_page).
// BACKEND: MISSING a personalised feed (`sort=recommended` or `GET /feed`).
class HomeFeedController extends Notifier<HomeFeedState> {
  static const perPage = 24;

  CancelToken? _cancel;
  var _generation = 0;

  @override
  HomeFeedState build() {
    ref.onDispose(() => _cancel?.cancel());
    Future<void>.microtask(reload);
    return const HomeFeedState();
  }

  Set<int> _shownIds() {
    final home = switch (ref.read(homeProvider).asData?.value) {
      RepoOk<HomeContent>(:final data) => data,
      RepoUnavailable<HomeContent>(:final sample) => sample,
      _ => null,
    };
    final deals = ref.read(homeDealsSampleProvider).asData?.value;
    return {
      ...?home?.featured.map((item) => item.id),
      ...?home?.latest.map((item) => item.id),
      ...?home?.flashSaleProducts.map((item) => item.id),
      ...?deals?.map((item) => item.id),
    };
  }

  Future<RepoResult<ProductPage>> _page(int page, CancelToken cancel) {
    return ref
        .read(catalogRepositoryProvider)
        .products(
          ProductsQuery(page: page, perPage: perPage),
          cancelToken: cancel,
        );
  }

  Future<void> reload() async {
    final generation = ++_generation;
    _cancel?.cancel();
    final cancel = CancelToken();
    _cancel = cancel;
    state = const HomeFeedState();

    var result = await _page(2, cancel);
    if (generation != _generation) return;
    if (result case RepoOk<ProductPage>(:final data)
        when data.meta.lastPage < 2) {
      // The whole catalog fits on page 1: use it, deduped.
      result = await _page(1, cancel);
      if (generation != _generation) return;
    }
    switch (result) {
      case RepoOk<ProductPage>(:final data):
        final seen = _shownIds();
        state = HomeFeedState(
          items: [
            for (final item in data.items)
              if (seen.add(item.id)) item,
          ],
          loading: false,
        );
      case RepoUnavailable<ProductPage>(:final sample):
        state = HomeFeedState(
          items: sample?.items ?? const [],
          loading: false,
          failed: sample == null,
          sample: sample != null,
        );
      case RepoRejected<ProductPage>():
        state = const HomeFeedState(loading: false, failed: true);
      case RepoNotFound<ProductPage>():
        state = const HomeFeedState(loading: false);
    }
  }
}

final homeFeedProvider = NotifierProvider<HomeFeedController, HomeFeedState>(
  HomeFeedController.new,
);
