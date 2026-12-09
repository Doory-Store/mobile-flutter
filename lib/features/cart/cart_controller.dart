import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/shop_strings.dart';
import '../../data/account/account_cart_repository.dart';
import '../../data/account/account_scope.dart';
import '../../data/models/catalog_models.dart';
import '../../data/models/commerce_models.dart';
import '../../data/repositories/commerce/commerce_contracts.dart';
import '../../data/repositories/commerce/commerce_providers.dart';
import '../../data/repositories/commerce/mock_repositories.dart';

class CartState {
  const CartState({
    this.snapshot = const CartSnapshot(),
    this.summary = CartSummary.empty,
    this.loading = true,
    this.busyLineIds = const {},
    this.sample = true,
    this.loadError = false,
    this.refreshed = false,
  });

  final CartSnapshot snapshot;
  final CartSummary summary;
  final bool loading;
  final Set<int> busyLineIds;
  final bool sample;

  /// The first load failed (the cart screen offers «إعادة المحاولة»).
  final bool loadError;

  /// The saved cart had expired and a new one was made («حدّثنا سلتك»).
  final bool refreshed;

  /// The server cart id (null for the device cart).
  String? get publicId => snapshot.publicId;

  CartState copyWith({
    CartSnapshot? snapshot,
    CartSummary? summary,
    bool? loading,
    Set<int>? busyLineIds,
    bool? loadError,
    bool? refreshed,
  }) {
    return CartState(
      snapshot: snapshot ?? this.snapshot,
      summary: summary ?? this.summary,
      loading: loading ?? this.loading,
      busyLineIds: busyLineIds ?? this.busyLineIds,
      sample: sample,
      loadError: loadError ?? this.loadError,
      refreshed: refreshed ?? this.refreshed,
    );
  }
}

/// Cart state for the whole app. Totals always come from [CartCalculator].
///
/// The repository follows the account ([cartRepositoryProvider]): signing
/// in or out rebuilds this controller, so one account's cart is never shown
/// to another or to a guest. Server failures keep the last cart on screen
/// and raise an [AccountNotice]; 422 coupon errors come back as text.
// BACKEND: AVAILABLE /carts/{public_id}/* (signed in, AccountCartRepository);
// guest with an API: the public server cart (MD-22); no API: device cart.
class CartController extends Notifier<CartState> {
  CartRepository get _repo => _owner;
  late CartRepository _owner;

  @override
  CartState build() {
    final repo = ref.watch(cartRepositoryProvider);
    _owner = repo;
    Future.microtask(_load);
    return CartState(sample: repo.isSample);
  }

  /// False when the account changed while a call was in flight.
  bool _current(CartRepository repo) => identical(repo, _owner);

  Future<void> _load() async {
    final repo = _owner;
    try {
      final snapshot = await repo.load();
      if (_current(repo)) _apply(snapshot);
    } catch (_) {
      // A failed load keeps the empty cart quietly (no toast at start-up);
      // the next action or visit loads again.
      if (_current(repo)) {
        state = state.copyWith(loading: false, loadError: true);
      }
    }
  }

  /// Loads the cart again (after a failed load, or after sign-in at
  /// checkout attached the guest cart). False on failure.
  Future<bool> reload() async {
    final repo = _owner;
    state = state.copyWith(loading: state.snapshot.lines.isEmpty);
    try {
      final snapshot = await repo.load();
      if (_current(repo)) _apply(snapshot);
      return true;
    } catch (_) {
      if (_current(repo)) {
        state = state.copyWith(loading: false, loadError: true);
      }
      return false;
    }
  }

  void clearRefreshed() => state = state.copyWith(refreshed: false);

  /// After an order: the converted server cart is dropped and the cart is
  /// read again (fresh, empty unless lines were parked).
  Future<void> afterCheckout() async {
    final repo = _owner;
    if (repo is AccountCartRepository) await repo.forgetConverted();
    if (repo is MockCartRepository) await repo.clear();
    await reload();
  }

  /// Runs [op]; on failure keeps the cart as it was (busy flags cleared)
  /// and reports it. Returns false on failure.
  Future<bool> _guard(Future<CartSnapshot> Function(CartRepository) op) async {
    final repo = _owner;
    try {
      final snapshot = await op(repo);
      if (_current(repo)) _apply(snapshot);
      return true;
    } on DomainRejection {
      if (_current(repo)) state = state.copyWith(busyLineIds: const {});
      rethrow;
    } catch (error) {
      if (!_current(repo)) return false;
      state = state.copyWith(busyLineIds: const {});
      postAccountNotice(ref, error);
      return false;
    }
  }

  void _apply(CartSnapshot snapshot, {Set<int>? busy}) {
    state = state.copyWith(
      snapshot: snapshot,
      summary: snapshot.groups.isNotEmpty
          ? CartCalculator.summarizeGroups(
              snapshot.groups,
              coupons: snapshot.coupons,
              deliveryFeePerStoreSyp: _repo.deliveryFeePerStoreSyp,
            )
          : CartCalculator.summarize(
              snapshot.lines,
              deliveryFeePerStoreSyp: _repo.deliveryFeePerStoreSyp,
              coupons: snapshot.coupons,
            ),
      loading: false,
      busyLineIds: busy ?? const {},
      loadError: false,
      refreshed: snapshot.recreated || state.refreshed,
    );
  }

  /// Null when added, otherwise the shopper-facing reason.
  Future<String?> add(CartLineDraft draft) async {
    try {
      final ok = await _guard((repo) => repo.addLine(draft));
      return ok ? null : ShopStrings.cartAddFailed;
    } on DomainRejection catch (error) {
      return error.message;
    }
  }

  Future<void> setQuantity(int lineId, int quantity) async {
    state = state.copyWith(busyLineIds: {...state.busyLineIds, lineId});
    await _guard((repo) => repo.updateQuantity(lineId, quantity));
  }

  /// Removes a line and returns it so the screen can offer «تراجع» (null
  /// when the removal failed).
  Future<CartLine?> remove(int lineId) async {
    final line = state.snapshot.lines
        .where((item) => item.id == lineId)
        .firstOrNull;
    final ok = await _guard((repo) => repo.removeLine(lineId));
    return ok ? line : null;
  }

  Future<void> restore(CartLine line) async {
    await add(
      CartLineDraft(
        product: cardFromLine(line),
        quantity: line.quantity,
        optionId: line.productOptionId,
        optionLabel: line.optionLabel,
        storeId: line.storeId,
      ),
    );
  }

  /// Null on success, otherwise the shopper-facing reason.
  Future<String?> applyCoupon(String code) async {
    try {
      final ok = await _guard((repo) => repo.applyCoupon(code));
      return ok ? null : ShopStrings.couponFailed;
    } on DomainRejection catch (error) {
      return error.message;
    }
  }

  Future<void> removeCoupon(String code) async {
    await _guard((repo) => repo.removeCoupon(code));
  }

  Future<void> clear() async {
    await _guard((repo) => repo.clear());
  }

  /// Adds every line of a past order back to the cart.
  Future<int> reorder(OrderDetail order) async {
    var added = 0;
    final repo = _owner;
    for (final line in order.lines) {
      // A line the server refuses (order lines carry no option id) is
      // skipped.
      try {
        await repo.addLine(
          CartLineDraft(
            product: ProductCardModel(
              id: line.productId ?? line.id,
              slug: '${line.productId ?? line.id}',
              name: line.productName,
              storeName: order.summary.storeName,
              priceSyp: line.unitPriceSyp,
            ),
            quantity: line.quantity,
            optionLabel: line.optionLabel,
            storeId: order.summary.storeName.hashCode.abs(),
          ),
        );
        added += line.quantity;
      } catch (_) {}
    }
    await _guard((repo) => repo.load());
    return added;
  }
}

ProductCardModel cardFromLine(CartLine line) {
  return ProductCardModel(
    id: line.productId,
    slug: line.productRef ?? '${line.productId}',
    name: line.productName,
    brandName: line.brandName,
    photoUrl: line.photoUrl,
    storeName: line.storeName,
    storeSlug: line.storeSlug,
    available: line.available,
    priceSyp: line.priceSyp,
    compareAtSyp: line.compareAtSyp,
    discountPercent: line.discountPercent,
    priceIsEstimate: line.priceIsEstimate,
    canPurchase: line.canPurchase,
  );
}

final cartProvider = NotifierProvider<CartController, CartState>(
  CartController.new,
);

/// Badge count: total quantity across lines.
final cartCountProvider = Provider<int>(
  (ref) => ref.watch(cartProvider.select((state) => state.summary.itemCount)),
);
