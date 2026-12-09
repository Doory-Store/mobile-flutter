import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../account/account_cart_repository.dart';
import '../../account/account_scope.dart';
import '../../favorites/favorites_controller.dart';
import '../../models/catalog_models.dart';
import '../providers.dart';
import '../repo_result.dart';
import 'commerce_contracts.dart';
import 'live_repositories.dart';
import 'mock_repositories.dart';

// One provider per commerce domain. Each returns the Mock implementation
// today; wiring a domain means returning its Live counterpart from
// `live_repositories.dart` here. Screens and controllers read only these
// providers, so nothing else changes when a domain goes live.

/// With an API, a guest's cart is a public server cart (MD-22 Decision 2)
/// and a signed-in buyer's is the account's server cart; signing in
/// attaches the guest cart. Builds with no API keep the device cart.
// BACKEND: AVAILABLE POST /carts and /carts/{id}/* without auth for carts
// with no user.
final cartRepositoryProvider = Provider<CartRepository>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  final guest = MockCartRepository(prefs);
  final userId = ref.watch(accountUserIdProvider);
  if (userId == null) {
    if (!ref.watch(appConfigProvider).hasBaseUrl) return guest;
    return AccountCartRepository.guest(
      api: ref.watch(accountApiProvider),
      prefs: prefs,
      device: MockCartRepository(prefs, simulateLatency: false),
      resolveOption: ref.watch(cartOptionResolverProvider),
    );
  }
  return AccountCartRepository(
    userId: userId,
    api: ref.watch(accountApiProvider),
    prefs: prefs,
    guest: guest,
    local: MockCartRepository(
      prefs,
      simulateLatency: false,
      key: AccountCartRepository.localKey(userId),
    ),
    resolveOption: ref.watch(cartOptionResolverProvider),
  );
});

/// Finds the option for a cart draft that has none, from the public
/// `GET /products/{id}`: the option with the same label, else the only one.
// BACKEND: AVAILABLE GET /products/{id} → options[] (every live product
// has at least one; single-option products have one «قطعة» option).
final cartOptionResolverProvider = Provider<OptionResolver>((ref) {
  final products = ref.watch(productRepositoryProvider);
  return (productId, label) async {
    final result = await products.fetch(productId);
    if (result is! RepoOk<ProductDetailModel>) return null;
    final options = result.data.options;
    if (label != null) {
      for (final option in options) {
        if (option.label == label) return option.id;
      }
    }
    return options.length == 1 ? options.single.id : null;
  };
});

/// Live whenever a base URL is configured (auth is wired); the sample only
/// for builds with no API.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  if (!ref.watch(appConfigProvider).hasBaseUrl) return MockAuthRepository();
  return LiveAuthRepository(
    ref.watch(authTransportProvider),
    ref.watch(apiTransportProvider),
  );
});

/// Live with an API (signed-in `/addresses`, public `/neighborhoods`).
final addressRepositoryProvider = Provider<AddressRepository>((ref) {
  if (!ref.watch(appConfigProvider).hasBaseUrl) return MockAddressRepository();
  return LiveAddressRepository(
    ref.watch(accountApiProvider),
    ref.watch(apiTransportProvider),
  );
});

/// Live with an API: real orders via `POST /checkouts` (MD-22).
final checkoutRepositoryProvider = Provider<CheckoutRepository>((ref) {
  if (!ref.watch(appConfigProvider).hasBaseUrl) {
    return MockCheckoutRepository();
  }
  return LiveCheckoutRepository(
    ref.watch(accountApiProvider),
    ref.watch(apiTransportProvider),
  );
});

final orderRepositoryProvider = Provider<OrderRepository>(
  (ref) => MockOrderRepository(),
);

/// Signed in: the account's notifications; a guest keeps the sample.
final notificationRepositoryProvider = Provider<NotificationRepository>((ref) {
  if (ref.watch(accountUserIdProvider) == null) {
    return MockNotificationRepository();
  }
  return LiveNotificationRepository(
    ref.watch(accountApiProvider),
    MockNotificationRepository(),
  );
});

final engagementRepositoryProvider = Provider<EngagementRepository>(
  (ref) => MockEngagementRepository(),
);
