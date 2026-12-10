import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/api_transport.dart';
import '../../core/network/auth_token.dart';
import '../account/account_scope.dart';
import '../models/catalog_models.dart';
import '../models/product_engagement_models.dart';
import 'catalog_repository.dart';
import 'home_repository.dart';
import 'meta_repository.dart';
import 'product_engagement_repository.dart';
import 'product_repository.dart';
import 'repo_result.dart';
import 'search_repository.dart';
import 'store_repository.dart';

final appConfigProvider = Provider<AppConfig>(
  (ref) => AppConfig.fromEnvironment(),
);

/// The buyer token store: Keychain / Keystore only.
final tokenStoreProvider = Provider<TokenStore>(
  (ref) => const SecureTokenStore(),
);

final authTokenHolderProvider = Provider<AuthTokenHolder>((ref) {
  final holder = AuthTokenHolder(ref.watch(tokenStoreProvider));
  ref.onDispose(holder.dispose);
  return holder;
});

final apiTransportProvider = Provider<ApiTransport>((ref) {
  final transport = DioApiTransport(
    ref.watch(appConfigProvider),
    tokens: ref.watch(authTokenHolderProvider),
  );
  ref.onDispose(transport.close);
  return transport;
});

/// POST/PATCH/DELETE for the auth endpoints only. Shares the Dio (and so
/// the Bearer/401 interceptor) with [apiTransportProvider]; when a test
/// swaps that for a GET-only fake, writes fail as offline instead of
/// reaching the network.
final authTransportProvider = Provider<AuthWriteTransport>((ref) {
  final transport = ref.watch(apiTransportProvider);
  if (transport case final AuthWriteTransport writes) return writes;
  return const OfflineAuthTransport();
});

class OfflineAuthTransport implements AuthWriteTransport {
  const OfflineAuthTransport();

  static const _offline = ApiException(ApiFailureKind.network, 'offline');

  @override
  Future<dynamic> post(
    String path, {
    Object? data,
    Map<String, String>? headers,
  }) async => throw _offline;

  @override
  Future<dynamic> patch(
    String path, {
    Object? data,
    Map<String, String>? headers,
  }) async => throw _offline;

  @override
  Future<dynamic> delete(String path, {Map<String, String>? headers}) async =>
      throw _offline;
}

final metaRepositoryProvider = Provider<MetaRepository>((ref) {
  return MetaRepository(
    ref.watch(apiTransportProvider),
    ref.watch(appConfigProvider),
  );
});

final homeRepositoryProvider = Provider<HomeRepository>((ref) {
  return HomeRepository(
    ref.watch(apiTransportProvider),
    ref.watch(appConfigProvider),
  );
});

final catalogRepositoryProvider = Provider<CatalogRepository>((ref) {
  return CatalogRepository(
    ref.watch(apiTransportProvider),
    ref.watch(appConfigProvider),
  );
});

final productRepositoryProvider = Provider<ProductRepository>((ref) {
  return ProductRepository(
    ref.watch(apiTransportProvider),
    ref.watch(appConfigProvider),
  );
});

final searchRepositoryProvider = Provider<SearchRepository>((ref) {
  return SearchRepository(
    ref.watch(apiTransportProvider),
    ref.watch(appConfigProvider),
  );
});

final storeRepositoryProvider = Provider<StoreRepository>((ref) {
  return StoreRepository(
    ref.watch(apiTransportProvider),
    ref.watch(appConfigProvider),
  );
});

/// `GET /home` carries per-buyer parts (`recommendations.recently_viewed`
/// with the Bearer token), so it reloads when the account changes and a
/// guest or account B never sees account A's.
final homeProvider = FutureProvider<RepoResult<HomeContent>>((ref) {
  ref.watch(accountUserIdProvider);
  final cancel = CancelToken();
  ref.onDispose(cancel.cancel);
  return ref.watch(homeRepositoryProvider).fetch(cancelToken: cancel);
});

final categoriesProvider = FutureProvider<RepoResult<List<CategoryNode>>>((
  ref,
) {
  final cancel = CancelToken();
  ref.onDispose(cancel.cancel);
  return ref.watch(catalogRepositoryProvider).categories(cancelToken: cancel);
});

final metaStatusProvider = FutureProvider<ServiceStatus?>((ref) async {
  final cancel = CancelToken();
  ref.onDispose(cancel.cancel);
  final result = await ref
      .watch(metaRepositoryProvider)
      .status(cancelToken: cancel);
  if (result is RepoOk<ServiceStatus>) return result.data;
  return null;
});

final productProvider = FutureProvider.autoDispose
    .family<RepoResult<ProductDetailModel>, int>((ref, id) {
      // Per-buyer fields (is_favorited, recently viewed): reload per account.
      ref.watch(accountUserIdProvider);
      final cancel = CancelToken();
      ref.onDispose(cancel.cancel);
      return ref
          .watch(productRepositoryProvider)
          .fetch(id, cancelToken: cancel);
    });

final storeProvider = FutureProvider.autoDispose
    .family<RepoResult<StoreModel>, String>((ref, slug) {
      // `is_followed` depends on the token: reload per account.
      ref.watch(accountUserIdProvider);
      final cancel = CancelToken();
      ref.onDispose(cancel.cancel);
      return ref
          .watch(storeRepositoryProvider)
          .fetch(slug, cancelToken: cancel);
    });

// ------------------------------------------------- Product page (MD-33)

final productEngagementRepositoryProvider =
    Provider<ProductEngagementRepository>((ref) {
      return ProductEngagementRepository(
        ref.watch(apiTransportProvider),
        ref.watch(appConfigProvider),
        ref.watch(authTransportProvider),
      );
    });

/// `GET /products/{id}/reviews` for the product page.
final productReviewPageProvider = FutureProvider.autoDispose
    .family<RepoResult<ProductReviewPage>, int>((ref, id) {
      final cancel = CancelToken();
      ref.onDispose(cancel.cancel);
      return ref
          .watch(productEngagementRepositoryProvider)
          .reviews(id, cancelToken: cancel);
    });

/// `GET /products/{id}/questions` for the product page.
final productQuestionsProvider = FutureProvider.autoDispose
    .family<RepoResult<ProductQuestionPage>, int>((ref, id) {
      final cancel = CancelToken();
      ref.onDispose(cancel.cancel);
      return ref
          .watch(productEngagementRepositoryProvider)
          .questions(id, cancelToken: cancel);
    });

/// `GET /products/{id}/recommendations` → `similar` («منتجات مشابهة»).
final productSimilarProvider = FutureProvider.autoDispose
    .family<RepoResult<List<ProductCardModel>>, int>((ref, id) {
      final cancel = CancelToken();
      ref.onDispose(cancel.cancel);
      return ref
          .watch(productEngagementRepositoryProvider)
          .similar(id, cancelToken: cancel);
    });

/// The signed-in buyer's review eligibility for a product (MD-35; sample
/// until the backend exposes it).
final productReviewEligibilityProvider = FutureProvider.autoDispose
    .family<RepoResult<ReviewEligibility>, int>((ref, id) {
      return ref
          .watch(productEngagementRepositoryProvider)
          .reviewEligibility(id);
    });

/// `GET /payment-guide` labels (product page payment chips).
final paymentMethodLabelsProvider = FutureProvider<RepoResult<List<String>>>((
  ref,
) {
  final cancel = CancelToken();
  ref.onDispose(cancel.cancel);
  return ref
      .watch(productEngagementRepositoryProvider)
      .paymentMethods(cancelToken: cancel);
});

/// `GET /cities` (product page delivery city picker).
final deliveryCitiesProvider = FutureProvider<RepoResult<List<CityModel>>>((
  ref,
) {
  final cancel = CancelToken();
  ref.onDispose(cancel.cancel);
  return ref.watch(metaRepositoryProvider).cities(cancelToken: cancel);
});
