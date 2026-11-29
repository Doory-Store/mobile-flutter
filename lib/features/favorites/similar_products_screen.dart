import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/favorites_strings.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/widgets/chrome.dart';
import '../../data/models/catalog_models.dart';
import '../../data/models/product_query.dart';
import '../../data/repositories/providers.dart';
import '../../data/repositories/repo_result.dart';
import '../listing/catalog_widgets.dart';

typedef SimilarKey = ({int productId, int? categoryId});

/// Products like a saved one: the same category, without the product itself.
///
/// BACKEND: AVAILABLE (live only) GET /products/{id}/recommendations → similar,
/// related, also_viewed (the backend checkout on disk returns related /
/// bought_together / recently_viewed). Not wired (no new backend calls): the
/// same-category `GET /products?category_id=` already used by the listing
/// stands in.
final similarProductsProvider = FutureProvider.autoDispose
    .family<List<ProductCardModel>, SimilarKey>((ref, key) async {
      final cancel = CancelToken();
      ref.onDispose(cancel.cancel);
      var categoryId = key.categoryId;
      if (categoryId == null) {
        final detail = await ref
            .watch(productRepositoryProvider)
            .fetch(key.productId, cancelToken: cancel);
        categoryId = switch (detail) {
          RepoOk<ProductDetailModel>(:final data) => data.categoryId,
          RepoUnavailable<ProductDetailModel>(:final sample) =>
            sample?.categoryId,
          _ => null,
        };
      }
      if (categoryId == null) return const [];
      final result = await ref
          .watch(catalogRepositoryProvider)
          .products(
            ProductsQuery(categoryId: categoryId, perPage: 20),
            cancelToken: cancel,
          );
      final items = switch (result) {
        RepoOk<ProductPage>(:final data) => data.items,
        RepoUnavailable<ProductPage>(:final sample) =>
          sample?.items ?? const <ProductCardModel>[],
        _ => const <ProductCardModel>[],
      };
      return [
        for (final item in items)
          if (item.id != key.productId) item,
      ];
    });

/// «منتجات مشابهة» from a Favorites row's 3-dot menu.
class SimilarProductsScreen extends ConsumerWidget {
  const SimilarProductsScreen({
    required this.productId,
    this.name,
    this.categoryId,
    super.key,
  });

  final int productId;
  final String? name;
  final int? categoryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(
      similarProductsProvider((productId: productId, categoryId: categoryId)),
    );
    return Scaffold(
      backgroundColor: DooryColors.surfaceSubtle,
      appBar: AppBar(
        backgroundColor: DooryColors.surface,
        surfaceTintColor: DooryColors.surface,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              FavoritesStrings.menuSimilar,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: DooryColors.textPrimary,
              ),
            ),
            if (name != null && name!.isNotEmpty)
              Text(
                name!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  color: DooryColors.textSecondary,
                ),
              ),
          ],
        ),
      ),
      body: async.when(
        loading: () => GridView.count(
          crossAxisCount: 2,
          padding: const EdgeInsetsDirectional.all(8),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 0.55,
          children: [
            for (var i = 0; i < 4; i++)
              const SkeletonBox(height: double.infinity),
          ],
        ),
        error: (_, _) => const _Empty(),
        data: (items) => items.isEmpty
            ? const _Empty()
            : CustomScrollView(
                slivers: [
                  const SliverToBoxAdapter(child: SizedBox(height: 8)),
                  ProductGridSliver(items: items, swipeImages: true),
                ],
              ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Text(
        FavoritesStrings.similarEmpty,
        key: ValueKey('similar-empty'),
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 14,
          color: DooryColors.textSecondary,
        ),
      ),
    );
  }
}
