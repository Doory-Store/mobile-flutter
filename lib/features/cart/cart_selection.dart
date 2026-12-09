import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/favorites/favorites_controller.dart';
import '../../data/models/commerce_models.dart';
import 'cart_controller.dart';

/// Which cart lines are ticked (MD-22 Decision 3). Kept per line id on the
/// device ([storageKey]); new purchasable lines arrive ticked, lines that
/// were parked for a checkout come back unticked.
// BACKEND: MISSING `selected` on cart lines / `line_ids` on POST /checkouts:
// the selection is local and partial checkout parks the rest.
class CartSelectionController extends Notifier<Set<int>> {
  static const storageKey = 'doory.cart.selection.v1';
  static const seenKey = 'doory.cart.selection.seen.v1';

  late SharedPreferences _prefs;
  Set<int> _seen = {};

  /// `productId:optionId` of lines that must come back unticked.
  final Set<String> _keepUnticked = {};

  static String itemKey(int productId, int? optionId) =>
      '$productId:${optionId ?? ''}';

  @override
  Set<int> build() {
    _prefs = ref.watch(sharedPreferencesProvider);
    _seen = _read(seenKey);
    final initial = _read(storageKey);
    ref.listen<CartState>(
      cartProvider,
      (_, next) => _sync(next),
      fireImmediately: false,
    );
    final cart = ref.read(cartProvider);
    if (!cart.loading) return _reconcile(cart.snapshot.lines, initial);
    return initial;
  }

  Set<int> _read(String key) => {
    for (final value in _prefs.getStringList(key) ?? const <String>[])
      if (int.tryParse(value) case final id?) id,
  };

  void _save() {
    _prefs.setStringList(storageKey, [for (final id in state) '$id']);
    _prefs.setStringList(seenKey, [for (final id in _seen) '$id']);
  }

  void _sync(CartState cart) {
    if (cart.loading) return;
    final next = _reconcile(cart.snapshot.lines, state);
    if (next.length != state.length || !next.containsAll(state)) {
      state = next;
    }
    _save();
  }

  Set<int> _reconcile(List<CartLine> lines, Set<int> current) {
    final ids = {for (final line in lines) line.id};
    final next = {
      for (final id in current)
        if (ids.contains(id)) id,
    };
    for (final line in lines) {
      if (_seen.contains(line.id)) continue;
      _seen.add(line.id);
      final key = itemKey(line.productId, line.productOptionId);
      if (_keepUnticked.remove(key)) continue;
      if (line.purchasable) next.add(line.id);
    }
    // Unavailable lines can never be ticked.
    next.removeWhere(
      (id) => !lines.any((line) => line.id == id && line.purchasable),
    );
    _seen = {
      for (final id in _seen)
        if (ids.contains(id)) id,
    };
    return next;
  }

  void toggle(int lineId) {
    final next = {...state};
    if (!next.remove(lineId)) next.add(lineId);
    state = next;
    _save();
  }

  void setMany(Iterable<int> lineIds, bool selected) {
    final next = {...state};
    if (selected) {
      next.addAll(lineIds);
    } else {
      next.removeAll(lineIds);
    }
    state = next;
    _save();
  }

  /// The next lines added for these items arrive unticked.
  void keepUnticked(Iterable<CartLine> lines) {
    for (final line in lines) {
      _keepUnticked.add(itemKey(line.productId, line.productOptionId));
    }
  }
}

final cartSelectionProvider =
    NotifierProvider<CartSelectionController, Set<int>>(
      CartSelectionController.new,
    );

/// Totals for the ticked lines only: items + each store's fee when one of its
/// lines is ticked − the coupon discount.
final selectedCartSummaryProvider = Provider<CartSummary>((ref) {
  final cart = ref.watch(cartProvider);
  final selected = ref.watch(cartSelectionProvider);
  return CartCalculator.summarizeSelected(
    cart.snapshot.lines,
    selectedIds: selected,
    deliveryFeePerStoreSyp: cart.summary.deliveryFeePerStoreSyp,
    coupons: cart.snapshot.coupons,
    serverGroups: cart.snapshot.groups,
  );
});

/// Some purchasable line is not ticked (the coupon is re-quoted later).
final selectionHasUnselectedProvider = Provider<bool>((ref) {
  final lines = ref.watch(cartProvider.select((s) => s.snapshot.lines));
  final selected = ref.watch(cartSelectionProvider);
  return lines.any((line) => line.purchasable && !selected.contains(line.id));
});

/// Unticked lines leave the server cart for the checkout and wait on the
/// device ([storageKey]); they come back after the order or when the shopper
/// leaves checkout.
class CartParking {
  CartParking(this._ref);

  final Ref _ref;
  static const storageKey = 'doory.cart.parked.v1';

  SharedPreferences get _prefs => _ref.read(sharedPreferencesProvider);

  List<CartLine> get parked {
    try {
      final raw = _prefs.getString(storageKey);
      final decoded = raw == null ? null : jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final item in decoded)
          if (item is Map) CartLine.fromJson(Map<String, dynamic>.from(item)),
      ];
    } catch (_) {
      return const [];
    }
  }

  bool get hasParked => parked.isNotEmpty;

  Future<void> _write(List<CartLine> lines) async {
    if (lines.isEmpty) {
      await _prefs.remove(storageKey);
    } else {
      await _prefs.setString(
        storageKey,
        jsonEncode([for (final line in lines) line.toJson()]),
      );
    }
  }

  /// Parks every unticked line (and unavailable ones). False when a line
  /// could not leave the cart (the parked ones go back).
  Future<bool> parkUnselected() async {
    final selected = _ref.read(cartSelectionProvider);
    final lines = _ref.read(cartProvider).snapshot.lines;
    return park([
      for (final line in lines)
        if (!selected.contains(line.id)) line,
    ]);
  }

  /// Parks [lines] (e.g. lines an attach brought back).
  Future<bool> park(List<CartLine> lines) async {
    if (lines.isEmpty) return true;
    final controller = _ref.read(cartProvider.notifier);
    final done = [...parked];
    for (final line in lines) {
      final removed = await controller.remove(line.id);
      if (removed == null) {
        await _write(done);
        return false;
      }
      done.add(removed);
      await _write(done);
    }
    return true;
  }

  /// Puts parked lines back in the cart, unticked.
  Future<void> restore() async {
    final lines = parked;
    if (lines.isEmpty) return;
    await _prefs.remove(storageKey);
    _ref.read(cartSelectionProvider.notifier).keepUnticked(lines);
    final controller = _ref.read(cartProvider.notifier);
    for (final line in lines) {
      await controller.restore(line);
    }
  }
}

final cartParkingProvider = Provider<CartParking>(CartParking.new);
