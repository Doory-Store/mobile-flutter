import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

/// Saved products, newest first, kept on this device (up to [max]).
///
/// BACKEND: AVAILABLE GET /favorites, POST /favorites {product_id},
/// DELETE /favorites/{product_id} (auth:sanctum; the app sends no token yet,
/// so nothing is synced).
class FavoriteEntriesController extends Notifier<List<FavoriteEntry>> {
  static const storageKey = 'doory.favorites.v2';

  /// v1 lists are read once when v2 is absent, then replaced by v2.
  static const legacyStorageKey = 'doory.favorites.v1';
  static const max = 200;

  @override
  List<FavoriteEntry> build() {
    final prefs = ref.watch(sharedPreferencesProvider);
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

  bool contains(int id) => state.any((item) => item.id == id);

  /// Adds [card] first, or removes it when saved. Returns true when added.
  Future<bool> toggle(
    ProductCardModel card, {
    int? categoryId,
    String? categoryName,
    String? shareUrl,
    DateTime? now,
  }) async {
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
    await _save([entry, ...state].take(max).toList());
    return true;
  }

  Future<void> remove(int id) => _save([
    for (final item in state)
      if (item.id != id) item,
  ]);

  /// Puts a removed [entry] back at [index] («تراجع»).
  Future<void> insertAt(FavoriteEntry entry, int index) {
    if (contains(entry.id)) return Future.value();
    final next = [...state]..insert(index.clamp(0, state.length), entry);
    return _save(next.take(max).toList());
  }

  /// Fills in what a card payload lacks (category, share link).
  Future<void> enrich(
    int id, {
    int? categoryId,
    String? categoryName,
    String? shareUrl,
  }) {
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
    return changed ? _save(next) : Future.value();
  }

  Future<void> clear() => _save(const []);

  Future<void> _save(List<FavoriteEntry> next) async {
    state = next;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString(
      storageKey,
      jsonEncode([for (final item in next) item.toJson()]),
    );
    await prefs.remove(legacyStorageKey);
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
