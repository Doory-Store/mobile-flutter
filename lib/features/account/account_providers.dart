import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/account/account_scope.dart';
import '../../data/models/commerce_models.dart';
import '../../data/repositories/commerce/commerce_providers.dart';

// ---------------------------------------------------------------- Addresses

class AddressesController extends AsyncNotifier<List<BuyerAddress>> {
  /// Live addresses belong to an account: a guest has none (MD-22), and
  /// signing in reads them again.
  @override
  Future<List<BuyerAddress>> build() async {
    final repo = ref.watch(addressRepositoryProvider);
    final userId = ref.watch(accountUserIdProvider);
    if (!repo.isSample && userId == null) return const [];
    return repo.list();
  }

  /// Saves [address] and returns the new list (MD-25 reads the new id).
  Future<List<BuyerAddress>> save(BuyerAddress address) async {
    final next = await ref.read(addressRepositoryProvider).save(address);
    state = AsyncData(next);
    return next;
  }

  Future<void> delete(int id) async {
    final next = await ref.read(addressRepositoryProvider).delete(id);
    state = AsyncData(next);
  }

  Future<void> setDefault(int id) async {
    final next = await ref.read(addressRepositoryProvider).setDefault(id);
    state = AsyncData(next);
  }
}

final addressesProvider =
    AsyncNotifierProvider<AddressesController, List<BuyerAddress>>(
      AddressesController.new,
    );

final neighborhoodsProvider = FutureProvider<List<Neighborhood>>(
  (ref) => ref.watch(addressRepositoryProvider).neighborhoods(),
);

// ------------------------------------------------------------------- Orders

final ordersProvider = FutureProvider.autoDispose<List<OrderListItem>>(
  (ref) => ref.watch(orderRepositoryProvider).list(),
);

final orderDetailProvider = FutureProvider.autoDispose
    .family<OrderDetail?, String>(
      (ref, id) => ref.watch(orderRepositoryProvider).detail(id),
    );

// ------------------------------------------------------------ Notifications

class NotificationsController extends AsyncNotifier<List<AppNotification>> {
  @override
  Future<List<AppNotification>> build() =>
      ref.watch(notificationRepositoryProvider).list();

  /// Optimistic: shows the row read at once, rolls back on failure.
  Future<void> markRead(int id) async {
    final before = state.asData?.value;
    if (before != null) {
      state = AsyncData([
        for (final item in before) item.id == id ? _asRead(item) : item,
      ]);
    }
    final repo = ref.read(notificationRepositoryProvider);
    try {
      state = AsyncData(await repo.markRead(id));
    } catch (error) {
      if (ref.read(notificationRepositoryProvider) != repo) return;
      if (before != null) state = AsyncData(before);
      postAccountNotice(ref, error);
    }
  }

  Future<void> markAllRead() async {
    final before = state.asData?.value;
    if (before != null) state = AsyncData([for (final i in before) _asRead(i)]);
    final repo = ref.read(notificationRepositoryProvider);
    try {
      state = AsyncData(await repo.markAllRead());
    } catch (error) {
      if (ref.read(notificationRepositoryProvider) != repo) return;
      postAccountNotice(ref, error);
      // Some may have gone through: show the server's view.
      try {
        state = AsyncData(await repo.list());
      } catch (_) {
        if (before != null) state = AsyncData(before);
      }
    }
  }

  static AppNotification _asRead(AppNotification item) {
    if (item.isRead) return item;
    return AppNotification(
      id: item.id,
      eventKey: item.eventKey,
      title: item.title,
      body: item.body,
      readAt: DateTime.now(),
      createdAt: item.createdAt,
      orderPublicId: item.orderPublicId,
    );
  }
}

final notificationsProvider =
    AsyncNotifierProvider<NotificationsController, List<AppNotification>>(
      NotificationsController.new,
    );

/// BACKEND: MISSING unread-count endpoint: counted from the loaded page.
final unreadNotificationsProvider = Provider<int>((ref) {
  final items = ref.watch(notificationsProvider).asData?.value ?? const [];
  return items.where((item) => !item.isRead).length;
});

class NotificationPrefsController
    extends AsyncNotifier<NotificationPreferences> {
  @override
  Future<NotificationPreferences> build() =>
      ref.watch(notificationRepositoryProvider).preferences();

  Future<void> save(NotificationPreferences next) async {
    state = AsyncData(next);
    state = AsyncData(
      await ref.read(notificationRepositoryProvider).updatePreferences(next),
    );
  }
}

final notificationPrefsProvider =
    AsyncNotifierProvider<NotificationPrefsController, NotificationPreferences>(
      NotificationPrefsController.new,
    );

// --------------------------------------------------------------- Engagement

final productReviewsProvider = FutureProvider.autoDispose
    .family<List<Review>, int>(
      (ref, id) => ref.watch(engagementRepositoryProvider).productReviews(id),
    );

final storeReviewsProvider = FutureProvider.autoDispose
    .family<List<Review>, String>(
      (ref, slug) => ref.watch(engagementRepositoryProvider).storeReviews(slug),
    );

final helpArticlesProvider = FutureProvider<List<HelpArticle>>(
  (ref) => ref.watch(engagementRepositoryProvider).helpArticles(),
);

final ticketsProvider = FutureProvider.autoDispose<List<SupportTicket>>(
  (ref) => ref.watch(engagementRepositoryProvider).tickets(),
);

// ----------------------------------------------------------------- Checkout

final paymentGuideProvider = FutureProvider<List<PaymentMethodGuide>>(
  (ref) => ref.watch(checkoutRepositoryProvider).paymentGuide(),
);

final deliverySlotsProvider = FutureProvider<List<DeliverySlot>>(
  (ref) => ref.watch(checkoutRepositoryProvider).deliverySlots(),
);

final pickupPointsProvider = FutureProvider<List<PickupPoint>>(
  (ref) => ref.watch(checkoutRepositoryProvider).pickupPoints(),
);

/// The checkout the confirmation screen shows.
final lastCheckoutProvider = StateProvider<CheckoutResult?>((ref) => null);
