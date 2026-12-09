import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/catalog_models.dart';
import '../../data/models/product_query.dart';
import '../../data/repositories/providers.dart';
import '../../data/repositories/repo_result.dart';
import 'cart_controller.dart';

class CartRecommendations {
  const CartRecommendations({
    this.items = const [],
    this.page = 0,
    this.hasMore = true,
    this.loading = false,
  });

  final List<ProductCardModel> items;
  final int page;
  final bool hasMore;
  final bool loading;
}

/// «مقترحات لك»: a red sample from the public `GET /products` (10 a page,
/// up to 40), minus products already in the cart.
// BACKEND: MISSING cart / user recommendations. /products/{id}/recommendations
// exists but is per product; not used silently (Decision 7).
class CartRecommendationsController
    extends AutoDisposeNotifier<CartRecommendations> {
  static const perPage = 10;
  static const cap = 40;

  @override
  CartRecommendations build() {
    Future.microtask(loadMore);
    return const CartRecommendations();
  }

  Future<void> loadMore() async {
    final current = state;
    if (current.loading || !current.hasMore || current.items.length >= cap) {
      return;
    }
    state = CartRecommendations(
      items: current.items,
      page: current.page,
      hasMore: current.hasMore,
      loading: true,
    );
    final next = current.page + 1;
    final result = await ref
        .read(catalogRepositoryProvider)
        .products(ProductsQuery(page: next, perPage: perPage));
    if (result is! RepoOk<ProductPage>) {
      state = CartRecommendations(
        items: current.items,
        page: current.page,
        hasMore: false,
      );
      return;
    }
    final seen = {for (final item in current.items) item.id};
    final items = [
      ...current.items,
      for (final item in result.data.items)
        if (seen.add(item.id)) item,
    ];
    state = CartRecommendations(
      items: items.length > cap ? items.sublist(0, cap) : items,
      page: next,
      hasMore: next < result.data.meta.lastPage && items.length < cap,
    );
  }
}

final cartRecommendationsProvider =
    NotifierProvider.autoDispose<
      CartRecommendationsController,
      CartRecommendations
    >(CartRecommendationsController.new);

/// The sample list without what is already in the cart.
final cartSuggestionsProvider = Provider.autoDispose<List<ProductCardModel>>((
  ref,
) {
  final inCart = {
    for (final line in ref.watch(cartProvider).snapshot.lines) line.productId,
  };
  return [
    for (final item in ref.watch(cartRecommendationsProvider).items)
      if (!inCart.contains(item.id)) item,
  ];
});
