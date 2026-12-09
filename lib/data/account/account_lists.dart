import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/account/local_preferences.dart';
import '../favorites/favorites_controller.dart';
import '../models/catalog_models.dart';
import 'account_api.dart';
import 'account_scope.dart';

/// Flags of one server product watch.
class WatchFlags {
  const WatchFlags({required this.priceDrop, required this.backInStock});

  final bool priceDrop;
  final bool backInStock;

  bool get any => priceDrop || backInStock;

  @override
  bool operator ==(Object other) =>
      other is WatchFlags &&
      other.priceDrop == priceDrop &&
      other.backInStock == backInStock;

  @override
  int get hashCode => Object.hash(priceDrop, backInStock);
}

/// The signed-in buyer's watches and followed stores, in memory only.
class AccountLists {
  const AccountLists({
    this.watches = const {},
    this.followedSlugs = const [],
    this.loaded = false,
  });

  /// Product id → flags, oldest first (the ids sets keep insertion order).
  final Map<int, WatchFlags> watches;

  /// Followed store slugs, oldest first.
  final List<String> followedSlugs;
  final bool loaded;

  Set<String> idsFor(String key) {
    return switch (key) {
      priceWatchesKey => {
        for (final e in watches.entries)
          if (e.value.priceDrop) '${e.key}',
      },
      stockWatchesKey => {
        for (final e in watches.entries)
          if (e.value.backInStock) '${e.key}',
      },
      followedStoresKey => followedSlugs.toSet(),
      _ => const <String>{},
    };
  }

  AccountLists copyWith({
    Map<int, WatchFlags>? watches,
    List<String>? followedSlugs,
    bool? loaded,
  }) {
    return AccountLists(
      watches: watches ?? this.watches,
      followedSlugs: followedSlugs ?? this.followedSlugs,
      loaded: loaded ?? this.loaded,
    );
  }
}

/// The id sets that live on the server once signed in.
const accountBackedKeys = {priceWatchesKey, stockWatchesKey, followedStoresKey};

/// Watches (`/product-watches`) and follows (`/stores/{slug}/follow`) of
/// the signed-in buyer. Empty (and unused) for a guest, whose sets stay in
/// [LocalIdSet]'s device store.
///
/// On entering a signed-in scope the guest sets are merged: the server
/// lists are read first, then each guest watch is sent with the union of
/// its flags, and each guest-followed store slug is followed (both POSTs
/// answer 200 for an existing row, so a repeat makes no duplicate). Merged
/// ids leave the guest store; failed ones stay for the next sign-in.
/// Stores saved by numeric id only cannot be followed (the route needs the
/// slug) and stay in the guest store.
///
/// BACKEND: AVAILABLE GET/POST /product-watches, DELETE
/// /product-watches/{product_id}, GET /followed-stores,
/// POST/DELETE /stores/{slug}/follow.
/// BACKEND: MISSING PATCH /product-watches/{product_id} (POST keeps an
/// existing watch unchanged), so one flag off is DELETE + POST of the other
/// flag. The re-created watch restarts its price baseline.
class AccountListsController extends Notifier<AccountLists> {
  int _generation = 0;

  AccountApi get _api => ref.read(accountApiProvider);

  @override
  AccountLists build() {
    final userId = ref.watch(accountUserIdProvider);
    final generation = ++_generation;
    _serverWatches = {};
    _serverSlugs = {};
    _queue = Future.value();
    if (userId != null) {
      Future.microtask(() => _serial(() => _syncAccount(generation)));
    }
    return const AccountLists();
  }

  bool _live(int generation) => generation == _generation;

  void _notify(Object error) => postAccountNotice(ref, error);

  static String _guestKey(String key) => LocalIdSet.storageKeyFor(key);

  static Set<String> _readGuest(SharedPreferences prefs, String key) =>
      prefs.getStringList(_guestKey(key))?.toSet() ?? <String>{};

  Future<void> _dropFromGuest(
    SharedPreferences prefs,
    String key,
    Set<String> done,
  ) async {
    if (done.isEmpty) return;
    final rest = [
      for (final id in _readGuest(prefs, key))
        if (!done.contains(id)) id,
    ];
    await prefs.setStringList(_guestKey(key), rest);
    // A guest set provider may still be alive with the old list.
    ref.invalidate(localIdSetProvider(key));
  }

  Future<void> _syncAccount(int generation) async {
    final List<ServerWatch> serverWatches;
    final List<ServerFollowedStore> serverStores;
    try {
      serverWatches = await _api.watches();
      serverStores = await _api.followedStores();
    } catch (_) {
      // Leave the guest sets untouched; the next sign-in tries again.
      return;
    }
    if (!_live(generation)) return;
    final watches = <int, WatchFlags>{
      for (final watch in serverWatches.reversed)
        watch.card.id: WatchFlags(
          priceDrop: watch.priceDrop,
          backInStock: watch.backInStock,
        ),
    };
    final slugs = [for (final store in serverStores.reversed) store.slug];
    _serverWatches = {...watches};
    _serverSlugs = slugs.toSet();
    state = AccountLists(watches: watches, followedSlugs: slugs, loaded: true);

    final prefs = ref.read(sharedPreferencesProvider);
    final price = _readGuest(prefs, priceWatchesKey);
    final stock = _readGuest(prefs, stockWatchesKey);
    final donePrice = <String>{};
    final doneStock = <String>{};
    for (final raw in {...price, ...stock}) {
      if (!_live(generation)) return;
      final id = int.tryParse(raw);
      if (id == null) {
        donePrice.add(raw);
        doneStock.add(raw);
        continue;
      }
      final current = state.watches[id];
      final wanted = WatchFlags(
        priceDrop: price.contains(raw) || (current?.priceDrop ?? false),
        backInStock: stock.contains(raw) || (current?.backInStock ?? false),
      );
      try {
        if (current != wanted) {
          if (current != null) {
            await _api.removeWatch(id);
            _serverWatches.remove(id);
          }
          await _api.addWatch(
            id,
            priceDrop: wanted.priceDrop,
            backInStock: wanted.backInStock,
          );
          _serverWatches[id] = wanted;
          if (!_live(generation)) return;
          state = state.copyWith(watches: {...state.watches, id: wanted});
        }
        donePrice.add(raw);
        doneStock.add(raw);
      } catch (error) {
        if (isSessionGone(error)) return;
        if (isPermanentRejection(error)) {
          donePrice.add(raw);
          doneStock.add(raw);
        }
        if (current != null && !_serverWatches.containsKey(id)) {
          // The old watch was deleted but the union could not be saved.
          try {
            await _api.addWatch(
              id,
              priceDrop: current.priceDrop,
              backInStock: current.backInStock,
            );
            _serverWatches[id] = current;
          } catch (_) {
            if (_live(generation)) {
              state = state.copyWith(watches: {...state.watches}..remove(id));
            }
          }
        }
      }
    }
    await _dropFromGuest(prefs, priceWatchesKey, donePrice);
    await _dropFromGuest(prefs, stockWatchesKey, doneStock);

    final doneStores = <String>{};
    for (final key in _readGuest(prefs, followedStoresKey)) {
      if (!_live(generation)) return;
      if (int.tryParse(key) != null) continue; // id only: no slug to follow
      if (state.followedSlugs.contains(key)) {
        doneStores.add(key);
        continue;
      }
      try {
        await _api.follow(key);
        _serverSlugs.add(key);
        doneStores.add(key);
        if (!_live(generation)) return;
        state = state.copyWith(followedSlugs: [...state.followedSlugs, key]);
      } catch (error) {
        if (isSessionGone(error)) return;
        if (isPermanentRejection(error)) doneStores.add(key);
      }
    }
    await _dropFromGuest(prefs, followedStoresKey, doneStores);
  }

  /// Toggles [id] in the [key] set (one of [accountBackedKeys]); returns
  /// true when it is now on. Optimistic, rolled back on failure.
  Future<bool> toggle(String key, String id) async {
    final on = !state.idsFor(key).contains(id);
    if (key == followedStoresKey) {
      await _setFollow(id, on);
    } else {
      final productId = int.tryParse(id);
      if (productId == null) return false;
      final current =
          state.watches[productId] ??
          const WatchFlags(priceDrop: false, backInStock: false);
      final next = key == priceWatchesKey
          ? WatchFlags(priceDrop: on, backInStock: current.backInStock)
          : WatchFlags(priceDrop: current.priceDrop, backInStock: on);
      await _setWatch(productId, next);
    }
    return state.idsFor(key).contains(id);
  }

  /// What the server is known to hold, so queued writes are computed from
  /// it rather than from the optimistic state.
  Map<int, WatchFlags> _serverWatches = {};
  Set<String> _serverSlugs = {};

  /// One write at a time, in tap order (a quick off/on never races).
  Future<void> _queue = Future.value();

  Future<void> _serial(Future<void> Function() job) {
    final next = _queue.then((_) => job());
    _queue = next.catchError((_) {});
    return next;
  }

  Future<void> _setFollow(String slug, bool on) {
    final generation = _generation;
    final before = state.followedSlugs.where((s) => s != slug).toList();
    state = state.copyWith(followedSlugs: on ? [...before, slug] : before);
    return _serial(() async {
      if (!_live(generation)) return;
      if (_serverSlugs.contains(slug) == on) return;
      try {
        if (on) {
          await _api.follow(slug);
          _serverSlugs.add(slug);
        } else {
          await _api.unfollow(slug);
          _serverSlugs.remove(slug);
        }
      } catch (error) {
        if (!_live(generation)) return;
        final has = _serverSlugs.contains(slug);
        final rest = state.followedSlugs.where((s) => s != slug).toList();
        state = state.copyWith(followedSlugs: has ? [...rest, slug] : rest);
        _notify(error);
      }
    });
  }

  Future<void> _setWatch(int productId, WatchFlags next) {
    final generation = _generation;
    final optimistic = {...state.watches}..remove(productId);
    if (next.any) optimistic[productId] = next;
    state = state.copyWith(watches: optimistic);
    return _serial(() async {
      if (!_live(generation)) return;
      final server = _serverWatches[productId];
      if (server == next || (server == null && !next.any)) return;
      try {
        if (server != null) {
          await _api.removeWatch(productId);
          _serverWatches.remove(productId);
        }
        if (next.any) {
          await _api.addWatch(
            productId,
            priceDrop: next.priceDrop,
            backInStock: next.backInStock,
          );
          _serverWatches[productId] = next;
        }
      } catch (error) {
        if (!_live(generation)) return;
        // The DELETE went through but the new POST failed: put the old
        // watch back so one failed tap does not lose both alerts.
        if (server != null && !_serverWatches.containsKey(productId)) {
          try {
            await _api.addWatch(
              productId,
              priceDrop: server.priceDrop,
              backInStock: server.backInStock,
            );
            _serverWatches[productId] = server;
          } catch (_) {}
        }
        if (!_live(generation)) return;
        final rollback = {...state.watches}..remove(productId);
        final kept = _serverWatches[productId];
        if (kept != null) rollback[productId] = kept;
        state = state.copyWith(watches: rollback);
        _notify(error);
      }
    });
  }
}

final accountListsProvider =
    NotifierProvider<AccountListsController, AccountLists>(
      AccountListsController.new,
    );

/// «المنتجات» of the followed stores for the signed-in buyer: one
/// `GET /followed-stores/products` page (50). Reloads when the follow list
/// changes. Null for a guest (who uses each store's public page instead).
// BACKEND: AVAILABLE GET /followed-stores/products (auth, paginated).
final followedStoreProductsProvider =
    FutureProvider.autoDispose<List<ProductCardModel>?>((ref) async {
      final userId = ref.watch(accountUserIdProvider);
      if (userId == null) return null;
      ref.watch(accountListsProvider.select((s) => s.followedSlugs.length));
      return ref.read(accountApiProvider).followedStoreProducts();
    });
