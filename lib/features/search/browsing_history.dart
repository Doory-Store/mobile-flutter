import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/account/account_scope.dart';
import '../../data/favorites/favorites_controller.dart';
import '../../data/models/catalog_models.dart';
import '../account/local_preferences.dart';

/// One browsed product: the card to draw, plus what history needs on top.
///
/// Snapshot v2 adds the category (for the «الفئة» filter), the price at view
/// time (for the price-drop filter), and the view time. The struck price,
/// discount percent, and brand are not on the detail payload: they come from
/// the tapped card when the shopper came from a list, and are left out after a
/// deep link.
// BACKEND: MISSING compare_at_syp / discount_percent / brand on GET /products/{id}
class HistoryEntry {
  const HistoryEntry({
    required this.card,
    this.categoryId,
    this.categoryName,
    this.viewedPriceSyp,
    this.viewedAt,
  });

  final ProductCardModel card;
  final int? categoryId;
  final String? categoryName;

  /// The price when the product page was opened; null for estimates and for
  /// v1 entries. The price-drop filter compares it with the current price.
  final int? viewedPriceSyp;
  final DateTime? viewedAt;

  int get id => card.id;

  factory HistoryEntry.fromDetail(
    ProductDetailModel product, {
    ProductCardModel? tapped,
    DateTime? now,
  }) {
    final from = tapped != null && tapped.id == product.id ? tapped : null;
    return HistoryEntry(
      card: ProductCardModel(
        id: product.id,
        slug: product.slug,
        name: product.name,
        photoUrl: product.photoUrls.isEmpty ? null : product.photoUrls.first,
        galleryUrls: product.photoUrls.length > 1
            ? product.photoUrls
            : const [],
        storeName: product.storeName,
        storeSlug: product.storeSlug,
        available: product.available,
        priceSyp: product.priceSyp,
        priceIsEstimate: product.priceIsEstimate,
        canPurchase: product.canPurchase,
        averageRating: product.averageRating,
        reviewsCount: product.reviewsCount,
        brandName: from?.brandName,
        brandVerified: from?.brandVerified ?? false,
        compareAtSyp: from?.compareAtSyp,
        discountPercent: from?.discountPercent,
      ),
      categoryId: product.categoryId,
      categoryName: product.categoryName,
      viewedPriceSyp: product.priceIsEstimate ? null : product.priceSyp,
      viewedAt: now ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    ...historyCardToJson(card),
    'category_id': categoryId,
    'category_name': categoryName,
    'viewed_price_syp': viewedPriceSyp,
    'viewed_at': viewedAt?.toIso8601String(),
  };

  /// Null when the stored entry is unusable. v1 entries (no category, price,
  /// or time) load with those fields empty.
  static HistoryEntry? fromJson(Map<String, dynamic> json) {
    final card = historyCardFromJson(json);
    if (card == null) return null;
    final viewedAt = json['viewed_at'];
    return HistoryEntry(
      card: card,
      categoryId: (json['category_id'] as num?)?.toInt(),
      categoryName: json['category_name'] as String?,
      viewedPriceSyp: (json['viewed_price_syp'] as num?)?.toInt(),
      viewedAt: viewedAt is String ? DateTime.tryParse(viewedAt) : null,
    );
  }
}

/// Whether product opens are saved. Off stops recording only: what is already
/// saved stays until the shopper deletes it. Kept on the device.
// BACKEND: MISSING server-side on/off for browsing history
class BrowsingHistoryEnabled extends Notifier<bool> {
  static const storageKey = browsingHistoryEnabledKey;

  @override
  bool build() =>
      ref.watch(sharedPreferencesProvider).getBool(storageKey) ?? true;

  Future<void> set(bool value) async {
    state = value;
    await ref.read(sharedPreferencesProvider).setBool(storageKey, value);
  }
}

final browsingHistoryEnabledProvider =
    NotifierProvider<BrowsingHistoryEnabled, bool>(BrowsingHistoryEnabled.new);

/// Products the shopper opened, newest first.
///
/// Guests: kept on this device only, up to [max] entries, saved when a product
/// page opens (unless recording is switched off).
///
/// Signed in (MD-13): the device list is kept per account under
/// [accountKey] (the guest list moves into it at sign-in, like favorites and
/// the cart), and the server's last 8 viewed products are shown first:
/// server items, then device items not already listed, deduplicated by id,
/// each part newest first. The server records the view itself on the
/// authenticated `GET /products/{id}` the product page makes, so no extra
/// view call is sent (no double counts). Nothing of an account is shown to a guest or to another account:
/// the state is rebuilt from [accountUserIdProvider] and late server answers
/// of an old account are dropped.
///
/// BACKEND: AVAILABLE views recorded server-side by the authenticated
/// `GET /products/{id}` (`POST /products/{id}/view` exists but is not used)
/// BACKEND: AVAILABLE recently viewed (max 8, newest first) in
/// `GET /home` → `recommendations.recently_viewed` (also in
/// `GET /products/{id}/recommendations`)
/// BACKEND: MISSING full history list, pagination, and delete/clear of views
/// («حذف» and «حذف الكل» change this device only; deleted server items are
/// hidden per account under [hiddenKey] so they do not come back)
class BrowsingHistory extends Notifier<List<HistoryEntry>> {
  static const max = 30;

  /// Most hidden server ids kept per account.
  static const maxHidden = 200;

  /// Snapshot v2 (category, price at view time, view time). Guest list.
  static String get storageKey => 'doory.mock.$browsingHistoryKey.v2';

  /// v1 lists are read once when v2 is absent, then replaced by v2.
  static String get legacyStorageKey => 'doory.mock.$browsingHistoryKey.v1';

  /// The device list of a signed-in buyer.
  static String accountKey(int userId) =>
      'doory.$browsingHistoryKey.v2.u$userId';

  /// Server items this account deleted on this device.
  static String hiddenKey(int userId) =>
      'doory.$browsingHistoryKey.hidden.u$userId';

  int? _userId;
  int _generation = 0;
  List<HistoryEntry> _local = const [];
  List<ProductCardModel> _server = const [];
  Set<int> _hidden = const {};

  @override
  List<HistoryEntry> build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final userId = ref.watch(accountUserIdProvider);
    final generation = ++_generation;
    _userId = userId;
    _server = const [];
    if (userId == null) {
      _hidden = const {};
      _local = _decode(
        prefs.getString(storageKey) ?? prefs.getString(legacyStorageKey),
      );
      return _local;
    }
    _hidden = {
      for (final id in prefs.getStringList(hiddenKey(userId)) ?? const [])
        ?int.tryParse(id),
    };
    _local = _adoptGuest(prefs, userId);
    Future.microtask(() => _loadServer(userId, generation));
    return _compose();
  }

  static List<HistoryEntry> _decode(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final item in decoded)
          if (item is Map)
            ?HistoryEntry.fromJson(Map<String, dynamic>.from(item)),
      ].take(max).toList();
    } on FormatException {
      return const [];
    }
  }

  static String _encode(List<HistoryEntry> items) =>
      jsonEncode([for (final entry in items) entry.toJson()]);

  /// Moves the guest list into the account (newest first, one per product)
  /// and empties the guest store, so the next guest starts clean.
  List<HistoryEntry> _adoptGuest(SharedPreferences prefs, int userId) {
    final account = _decode(prefs.getString(accountKey(userId)));
    final guestRaw =
        prefs.getString(storageKey) ?? prefs.getString(legacyStorageKey);
    final guest = _decode(guestRaw);
    if (guestRaw == null) return account;
    final all = [...guest, ...account];
    final order = {for (var i = 0; i < all.length; i++) all[i]: i};
    all.sort((a, b) {
      final at = a.viewedAt, bt = b.viewedAt;
      if (at != null && bt != null && at != bt) return bt.compareTo(at);
      if (at != bt) return at == null ? 1 : -1;
      return order[a]!.compareTo(order[b]!);
    });
    final seen = <int>{};
    final merged = [
      for (final entry in all)
        if (seen.add(entry.id)) entry,
    ].take(max).toList();
    // The guest copies of this account's views move: a guest after sign-out
    // (or account B) never sees them.
    prefs.setString(accountKey(userId), _encode(merged));
    prefs.remove(storageKey);
    prefs.remove(legacyStorageKey);
    for (final entry in guest) {
      _hidden.remove(entry.id);
    }
    prefs.setStringList(hiddenKey(userId), [for (final id in _hidden) '$id']);
    return merged;
  }

  bool _live(int generation) => generation == _generation;

  Future<void> _loadServer(int userId, int generation) async {
    try {
      final server = await ref.read(accountApiProvider).recentlyViewed();
      if (!_live(generation)) return;
      _server = server.take(8).toList();
      state = _compose();
    } catch (_) {
      // BACKEND: the device list stays on screen; no toast for a read.
    }
  }

  /// Reads the server's recently viewed again (pages call it on open).
  Future<void> refreshServer() async {
    final userId = _userId;
    if (userId == null) return;
    await _loadServer(userId, _generation);
  }

  /// Server items (minus the hidden ones) first, then device items not
  /// already listed. A device copy of a server item keeps its extra fields
  /// (category, price at view time) in the server position.
  List<HistoryEntry> _compose() {
    if (_userId == null) return _local;
    final local = {for (final entry in _local) entry.id: entry};
    final seen = <int>{};
    return [
      for (final card in _server)
        if (!_hidden.contains(card.id) && seen.add(card.id))
          local[card.id] ?? HistoryEntry(card: card),
      for (final entry in _local)
        if (seen.add(entry.id)) entry,
    ];
  }

  /// Puts [entry] first, drops an older copy, and keeps [max]. Does nothing
  /// while recording is off. Signed in, it is also shown first right away,
  /// as the server's list will after the `GET /products/{id}` view.
  Future<void> record(HistoryEntry entry) async {
    if (!ref.read(browsingHistoryEnabledProvider)) return;
    final userId = _userId;
    if (userId != null) {
      _server = [
        entry.card,
        for (final card in _server)
          if (card.id != entry.id) card,
      ].take(8).toList();
      if (_hidden.contains(entry.id)) {
        _hidden = {..._hidden}..remove(entry.id);
        await _saveHidden(userId);
      }
    }
    await _save([
      entry,
      for (final item in _local)
        if (item.id != entry.id) item,
    ]);
  }

  Future<void> remove(int id) async {
    final userId = _userId;
    if (userId != null && _server.any((card) => card.id == id)) {
      _hidden = {..._hidden, id};
      await _saveHidden(userId);
    }
    await _save([
      for (final item in _local)
        if (item.id != id) item,
    ]);
  }

  /// Puts a deleted [entry] back at [index] («تراجع»).
  Future<void> restore(HistoryEntry entry, int index) async {
    if (state.any((item) => item.id == entry.id)) return;
    final userId = _userId;
    if (userId != null && _hidden.contains(entry.id)) {
      _hidden = {..._hidden}..remove(entry.id);
      // Back in its server position (the device copy keeps its fields).
      await _saveHidden(userId);
    }
    final next = [..._local]..insert(index.clamp(0, _local.length), entry);
    await _save(next);
  }

  /// Empties the device list and, signed in, hides the server items too.
  Future<void> clear() async {
    final userId = _userId;
    if (userId != null && _server.isNotEmpty) {
      _hidden = {..._hidden, for (final card in _server) card.id};
      await _saveHidden(userId);
    }
    await _save(const []);
  }

  Future<void> _saveHidden(int userId) async {
    final ids = _hidden.toList();
    final kept = ids.length > maxHidden
        ? ids.sublist(ids.length - maxHidden)
        : ids;
    _hidden = kept.toSet();
    await ref.read(sharedPreferencesProvider).setStringList(hiddenKey(userId), [
      for (final id in kept) '$id',
    ]);
  }

  Future<void> _save(List<HistoryEntry> next) async {
    _local = next.take(max).toList();
    state = _compose();
    final prefs = ref.read(sharedPreferencesProvider);
    final userId = _userId;
    if (userId != null) {
      await prefs.setString(accountKey(userId), _encode(_local));
      return;
    }
    await prefs.setString(storageKey, _encode(_local));
    await prefs.remove(legacyStorageKey);
  }
}

final browsingHistoryProvider =
    NotifierProvider<BrowsingHistory, List<HistoryEntry>>(BrowsingHistory.new);

Map<String, dynamic> historyCardToJson(ProductCardModel card) => {
  'id': card.id,
  'slug': card.slug,
  'name': card.name,
  'photo': card.photoUrl,
  // Kept for the large cards' in-card gallery (BACKEND: MISSING on cards).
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
};

/// Null when the stored entry is unusable, so one bad row never hides the rest.
ProductCardModel? historyCardFromJson(Map<String, dynamic> json) {
  final id = json['id'];
  final name = json['name'];
  if (id is! int || name is! String) return null;
  return ProductCardModel(
    id: id,
    slug: json['slug'] is String ? json['slug'] as String : '',
    name: name,
    photoUrl: json['photo'] as String?,
    galleryUrls: [
      if (json['photos'] case final List<dynamic> photos)
        for (final photo in photos)
          if (photo is String && photo.isNotEmpty) photo,
    ],
    storeName: json['store_name'] as String?,
    storeSlug: json['store_slug'] as String?,
    available: json['available'] as bool? ?? true,
    priceSyp: (json['price_syp'] as num?)?.toInt(),
    priceIsEstimate: json['price_is_estimate'] as bool? ?? false,
    canPurchase: json['can_purchase'] as bool? ?? true,
    averageRating: (json['average_rating'] as num?)?.toDouble(),
    reviewsCount: (json['reviews_count'] as num?)?.toInt() ?? 0,
    brandName: json['brand_name'] as String?,
    brandVerified: json['brand_verified'] as bool? ?? false,
    compareAtSyp: (json['compare_at_syp'] as num?)?.toInt(),
    discountPercent: (json['discount_percent'] as num?)?.toInt(),
  );
}
