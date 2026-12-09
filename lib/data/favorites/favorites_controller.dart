import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/auth/session_controller.dart';
import '../account/account_api.dart';
import '../account/account_scope.dart';
import '../models/catalog_models.dart';

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw StateError('SharedPreferences must be overridden at startup');
});

/// One saved product: the card to draw plus what the Favorites page needs on
/// top of it.
///
/// Snapshot v2 keeps the price at heart time (for the «منخفض من» strip), the
/// heart time, the category (for the «الفئة» filter), and the share link.
/// The category and link are not on a card payload: the product page passes
/// them, and the Favorites page fills them in later from `GET /products/{id}`.
// BACKEND: MISSING price_at_favorite_syp / favorited_at / category on GET /favorites
class FavoriteEntry {
  const FavoriteEntry({
    required this.card,
    this.favoritedPriceSyp,
    this.favoritedAt,
    this.categoryId,
    this.categoryName,
    this.shareUrl,
  });

  final ProductCardModel card;

  /// The price when the heart was tapped; null for estimates.
  final int? favoritedPriceSyp;
  final DateTime? favoritedAt;
  final int? categoryId;
  final String? categoryName;
  final String? shareUrl;

  int get id => card.id;

  bool get hasCategory =>
      categoryId != null && categoryName != null && categoryName!.isNotEmpty;

  FavoriteEntry copyWith({
    int? categoryId,
    String? categoryName,
    String? shareUrl,
  }) {
    return FavoriteEntry(
      card: card,
      favoritedPriceSyp: favoritedPriceSyp,
      favoritedAt: favoritedAt,
      categoryId: categoryId ?? this.categoryId,
      categoryName: categoryName ?? this.categoryName,
      shareUrl: shareUrl ?? this.shareUrl,
    );
  }

  Map<String, Object?> toJson() => {
    'id': card.id,
    'slug': card.slug,
    'name': card.name,
    'photo': card.photoUrl,
    if (card.galleryUrls.length > 1) 'photos': card.galleryUrls,
    'store_name': card.storeName,
    'store_slug': card.storeSlug,
    'available': card.available,
    'price_syp': card.priceSyp,
    'price_is_estimate': card.priceIsEstimate,
    'can_purchase': card.canPurchase,
    'average_rating': card.averageRating,
    'reviews_count': card.reviewsCount,
    'brand_name': card.brandName,
    'brand_verified': card.brandVerified,
    'compare_at_syp': card.compareAtSyp,
    'discount_percent': card.discountPercent,
    'favorited_price_syp': favoritedPriceSyp,
    'favorited_at': favoritedAt?.toIso8601String(),
    'category_id': categoryId,
    'category_name': categoryName,
    'share_url': shareUrl,
  };

  /// Null when the stored entry is unusable, so one bad row never hides the
  /// rest. [legacy] v1 entries have no heart price: their `price_syp` was
  /// saved at heart time, so it becomes the heart price.
  static FavoriteEntry? fromJson(
    Map<dynamic, dynamic> json, {
    bool legacy = false,
  }) {
    final id = json['id'];
    final name = json['name'];
    if (id is! int || name is! String || name.isEmpty) return null;
    final slug = json['slug'];
    String? text(String key) {
      final value = json[key];
      return value is String && value.isNotEmpty ? value : null;
    }

    int? integer(String key) {
      final value = json[key];
      return value is num ? value.toInt() : null;
    }

    final estimate = json['price_is_estimate'] == true;
    final price = integer('price_syp');
    final card = ProductCardModel(
      id: id,
      slug: slug is String && slug.isNotEmpty ? slug : '$id',
      name: name,
      photoUrl: text('photo'),
      galleryUrls: [
        if (json['photos'] case final List<dynamic> photos)
          for (final photo in photos)
            if (photo is String && photo.isNotEmpty) photo,
      ],
      storeName: text('store_name'),
      storeSlug: text('store_slug'),
      available: json['available'] is bool ? json['available'] as bool : true,
      priceSyp: price,
      priceIsEstimate: estimate,
      canPurchase: json['can_purchase'] is bool
          ? json['can_purchase'] as bool
          : true,
      averageRating: json['average_rating'] is num
          ? (json['average_rating'] as num).toDouble()
          : null,
      reviewsCount: integer('reviews_count') ?? 0,
      brandName: text('brand_name'),
      brandVerified: json['brand_verified'] == true,
      compareAtSyp: integer('compare_at_syp'),
      discountPercent: integer('discount_percent'),
    );
    final at = json['favorited_at'];
    return FavoriteEntry(
      card: card,
      favoritedPriceSyp: legacy
          ? (estimate || price == null || price <= 0 ? null : price)
          : integer('favorited_price_syp'),
      favoritedAt: at is String ? DateTime.tryParse(at) : null,
      categoryId: integer('category_id'),
      categoryName: text('category_name'),
      shareUrl: text('share_url'),
    );
  }
}

/// Where account data stands while a signed-in buyer's lists load.
enum AccountSync { idle, loading, failed }

/// Status of the signed-in favorites load (always idle for a guest).
final favoritesSyncProvider = StateProvider<AccountSync>(
  (ref) => AccountSync.idle,
);

/// Saved products, newest first.
///
/// * Guest: favorites need an account. The list is empty and every write is
///   refused; the hearts send the shopper to login first (`requireAccount`
///   in `features/auth/account_gate.dart`). A device list saved by an older
///   build under [storageKey] is left alone until the next sign-in merges it.
/// * The no-API sample session keeps the device list as before.
/// * Signed in: the server list, in memory only. On entering a signed-in
///   scope (login or restore) the older device list is merged first: one
///   idempotent `POST /favorites` per item (200 = already saved, so no
///   duplicates), merged items leave the guest store, failed ones stay for
///   the next try (dropped only when the server refuses them for good).
///   Then `GET /favorites` replaces the state. Hearts are optimistic and
///   roll back on failure.
///   The heart-time price, date and category are not on the server card, so
///   they are kept per account under [metaKey] (never in the guest store).
///
/// BACKEND: AVAILABLE GET /favorites, POST /favorites {product_id},
/// DELETE /favorites/{product_id} (auth:sanctum).
/// BACKEND: MISSING bulk sync / id-only list (one POST per merged item).
class FavoriteEntriesController extends Notifier<List<FavoriteEntry>> {
  static const storageKey = 'doory.favorites.v2';

  /// v1 lists are read once when v2 is absent, then replaced by v2.
  static const legacyStorageKey = 'doory.favorites.v1';
  static const max = 200;

  static String metaKey(int userId) => 'doory.favorites.meta.u$userId';

  int? _userId;
  int _generation = 0;

  /// A signed-out shopper: nothing is shown and nothing is written.
  bool _guest = false;

  bool get _signedIn => _userId != null;

  AccountApi get _api => ref.read(accountApiProvider);

  @override
  List<FavoriteEntry> build() {
    final userId = ref.watch(accountUserIdProvider);
    final prefs = ref.watch(sharedPreferencesProvider);
    final signedIn = ref.watch(sessionProvider.select((s) => s.signedIn));
    _userId = userId;
    _guest = userId == null && !signedIn;
    final generation = ++_generation;
    if (userId == null) {
      Future.microtask(() {
        if (generation == _generation) _status(AccountSync.idle);
      });
      return _guest ? const [] : readGuest(prefs);
    }
    Future.microtask(() => _syncAccount(userId, generation));
    return const [];
  }

  /// The guest store (also read by the sign-in merge).
  static List<FavoriteEntry> readGuest(SharedPreferences prefs) {
    final v2 = prefs.getString(storageKey);
    final legacy = v2 == null;
    final raw = v2 ?? prefs.getString(legacyStorageKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final items = <FavoriteEntry>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        final entry = FavoriteEntry.fromJson(item, legacy: legacy);
        if (entry != null) items.add(entry);
      }
      return items.take(max).toList();
    } catch (_) {
      return const [];
    }
  }

  bool _live(int generation) => generation == _generation;

  void _status(AccountSync next) {
    final notifier = ref.read(favoritesSyncProvider.notifier);
    if (notifier.state != next) notifier.state = next;
  }

  void _notify(Object error) => postAccountNotice(ref, error);

  /// Merge the guest list, then load the server list. Safe to run again:
  /// every step is idempotent.
  Future<void> _syncAccount(int userId, int generation) async {
    if (!_live(generation)) return;
    _status(AccountSync.loading);
    final prefs = ref.read(sharedPreferencesProvider);
    final meta = _readMeta(prefs, userId);
    final guest = readGuest(prefs);
    final done = <int>{};
    // Oldest first, so the server's newest-first order matches the guest's.
    for (final entry in guest.reversed) {
      if (!_live(generation)) return;
      try {
        await _api.addFavorite(entry.id);
        done.add(entry.id);
        meta.putIfAbsent(entry.id, () => entry);
      } catch (error) {
        if (isSessionGone(error)) return;
        if (isPermanentRejection(error)) done.add(entry.id);
      }
    }
    if (done.isNotEmpty) {
      final rest = [
        for (final item in readGuest(prefs))
          if (!done.contains(item.id)) item,
      ];
      await _writeGuest(prefs, rest);
      await _writeMeta(prefs, userId, meta);
    }
    if (!_live(generation)) return;
    await _load(userId, generation, meta);
  }

  Future<void> _load(
    int userId,
    int generation,
    Map<int, FavoriteEntry> meta,
  ) async {
    try {
      final cards = await _api.favorites();
      if (!_live(generation)) return;
      state = [
        for (final card in cards.take(max)) _withMeta(card, meta[card.id]),
      ];
      _status(AccountSync.idle);
    } catch (error) {
      if (!_live(generation)) return;
      _status(AccountSync.failed);
    }
  }

  /// Loads the signed-in list again (the «إعادة المحاولة» action).
  Future<void> refresh() async {
    final userId = _userId;
    if (userId == null) return;
    await _syncAccount(userId, _generation);
  }

  static FavoriteEntry _withMeta(ProductCardModel card, FavoriteEntry? meta) {
    return FavoriteEntry(
      card: card,
      favoritedPriceSyp: meta?.favoritedPriceSyp,
      favoritedAt: meta?.favoritedAt,
      categoryId: meta?.categoryId,
      categoryName: meta?.categoryName,
      shareUrl: meta?.shareUrl,
    );
  }

  bool contains(int id) => state.any((item) => item.id == id);

  /// Adds [card] first, or removes it when saved. Returns true when added.
  Future<bool> toggle(
    ProductCardModel card, {
    int? categoryId,
    String? categoryName,
    String? shareUrl,
    DateTime? now,
  }) async {
    if (_guest) return false;
    if (contains(card.id)) {
      await remove(card.id);
      return false;
    }
    final price = card.priceSyp;
    final entry = FavoriteEntry(
      card: card,
      favoritedPriceSyp: card.priceIsEstimate || price == null || price <= 0
          ? null
          : price,
      favoritedAt: now ?? DateTime.now(),
      categoryId: categoryId,
      categoryName: categoryName,
      shareUrl: shareUrl,
    );
    if (_signedIn) {
      await _addOnServer(entry, 0);
      return true;
    }
    await _save([entry, ...state].take(max).toList());
    return true;
  }

  Future<void> remove(int id) async {
    if (_guest) return;
    if (!_signedIn) {
      return _save([
        for (final item in state)
          if (item.id != id) item,
      ]);
    }
    final index = state.indexWhere((item) => item.id == id);
    if (index < 0) return;
    final removed = state[index];
    final generation = _generation;
    state = [...state]..removeAt(index);
    try {
      await _api.removeFavorite(id);
    } catch (error) {
      if (!_live(generation)) return;
      if (!contains(id)) {
        state = [...state]..insert(index.clamp(0, state.length), removed);
      }
      _notify(error);
    }
  }

  /// Puts a removed [entry] back at [index] («تراجع»).
  Future<void> insertAt(FavoriteEntry entry, int index) {
    if (_guest || contains(entry.id)) return Future.value();
    if (_signedIn) return _addOnServer(entry, index);
    final next = [...state]..insert(index.clamp(0, state.length), entry);
    return _save(next.take(max).toList());
  }

  Future<void> _addOnServer(FavoriteEntry entry, int index) async {
    final userId = _userId!;
    final generation = _generation;
    state = ([
      ...state,
    ]..insert(index.clamp(0, state.length), entry)).take(max).toList();
    try {
      await _api.addFavorite(entry.id);
      if (!_live(generation)) return;
      final prefs = ref.read(sharedPreferencesProvider);
      final meta = _readMeta(prefs, userId)..[entry.id] = entry;
      await _writeMeta(prefs, userId, meta);
    } catch (error) {
      if (!_live(generation)) return;
      state = [
        for (final item in state)
          if (item.id != entry.id) item,
      ];
      _notify(error);
    }
  }

  /// Fills in what a card payload lacks (category, share link).
  Future<void> enrich(
    int id, {
    int? categoryId,
    String? categoryName,
    String? shareUrl,
  }) {
    if (_guest) return Future.value();
    var changed = false;
    final next = <FavoriteEntry>[];
    for (final item in state) {
      if (item.id != id) {
        next.add(item);
        continue;
      }
      final updated = item.copyWith(
        categoryId: categoryId,
        categoryName: categoryName,
        shareUrl: shareUrl,
      );
      changed =
          updated.categoryId != item.categoryId ||
          updated.categoryName != item.categoryName ||
          updated.shareUrl != item.shareUrl;
      next.add(updated);
    }
    if (!changed) return Future.value();
    if (!_signedIn) return _save(next);
    state = next;
    final prefs = ref.read(sharedPreferencesProvider);
    final userId = _userId!;
    final meta = _readMeta(prefs, userId);
    for (final item in next) {
      if (item.id == id) meta[id] = item;
    }
    return _writeMeta(prefs, userId, meta);
  }

  Future<void> clear() async {
    if (_guest) return;
    if (!_signedIn) return _save(const []);
    final generation = _generation;
    final ids = [for (final item in state) item.id];
    state = const [];
    var failed = false;
    for (final id in ids) {
      try {
        await _api.removeFavorite(id);
      } catch (error) {
        if (!failed) _notify(error);
        failed = true;
        if (isSessionGone(error)) return;
      }
    }
    if (failed && _live(generation)) await refresh();
  }

  Future<void> _save(List<FavoriteEntry> next) async {
    state = next;
    await _writeGuest(ref.read(sharedPreferencesProvider), next);
  }

  static Future<void> _writeGuest(
    SharedPreferences prefs,
    List<FavoriteEntry> next,
  ) async {
    await prefs.setString(
      storageKey,
      jsonEncode([for (final item in next) item.toJson()]),
    );
    await prefs.remove(legacyStorageKey);
  }

  static Map<int, FavoriteEntry> _readMeta(
    SharedPreferences prefs,
    int userId,
  ) {
    final raw = prefs.getString(metaKey(userId));
    final out = <int, FavoriteEntry>{};
    if (raw == null || raw.isEmpty) return out;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return out;
      for (final item in decoded) {
        if (item is! Map) continue;
        final entry = FavoriteEntry.fromJson(item);
        if (entry != null) out[entry.id] = entry;
      }
    } catch (_) {}
    return out;
  }

  static Future<void> _writeMeta(
    SharedPreferences prefs,
    int userId,
    Map<int, FavoriteEntry> meta,
  ) async {
    final items = meta.values.toList();
    final kept = items.length > max ? items.sublist(items.length - max) : items;
    await prefs.setString(
      metaKey(userId),
      jsonEncode([for (final item in kept) item.toJson()]),
    );
  }
}

final favoriteEntriesProvider =
    NotifierProvider<FavoriteEntriesController, List<FavoriteEntry>>(
      FavoriteEntriesController.new,
    );

/// The saved cards, for every heart in the app. Backed by
/// [favoriteEntriesProvider].
class FavoritesController extends Notifier<List<ProductCardModel>> {
  static const storageKey = FavoriteEntriesController.storageKey;

  @override
  List<ProductCardModel> build() => [
    for (final entry in ref.watch(favoriteEntriesProvider)) entry.card,
  ];

  bool contains(int id) => state.any((item) => item.id == id);

  Future<void> toggle(
    ProductCardModel product, {
    int? categoryId,
    String? categoryName,
    String? shareUrl,
  }) {
    return ref
        .read(favoriteEntriesProvider.notifier)
        .toggle(
          product,
          categoryId: categoryId,
          categoryName: categoryName,
          shareUrl: shareUrl,
        );
  }
}

final favoritesProvider =
    NotifierProvider<FavoritesController, List<ProductCardModel>>(
      FavoritesController.new,
    );
