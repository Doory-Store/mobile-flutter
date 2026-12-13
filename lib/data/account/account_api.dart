import '../../core/network/api_transport.dart';
import '../../core/network/json_coercion.dart';
import '../models/buyer_dto.dart';
import '../models/catalog_models.dart';
import '../models/commerce_models.dart';

/// One `GET /product-watches` row.
class ServerWatch {
  const ServerWatch({
    required this.card,
    required this.priceDrop,
    required this.backInStock,
  });

  final ProductCardModel card;
  final bool priceDrop;
  final bool backInStock;
}

/// One `GET /followed-stores` row (BuyerStoreSummaryResource).
class ServerFollowedStore {
  const ServerFollowedStore({
    required this.id,
    required this.slug,
    required this.name,
  });

  final int id;
  final String slug;
  final String name;
}

/// `GET /search/suggest` (public; `recent` is per signed-in buyer).
class SearchSuggestions {
  const SearchSuggestions({
    this.products = const [],
    this.categories = const [],
    this.stores = const [],
    this.recent = const [],
    this.storeRefs = const [],
  });

  final List<String> products;
  final List<String> categories;
  final List<String> stores;
  final List<String> recent;

  /// MD-54: the same `stores[]` with their slug (`{id, name, slug}`), so a
  /// match can open the store page. Empty when a row has no slug.
  final List<SuggestedStore> storeRefs;
}

/// One `stores[]` row of `GET /search/suggest`.
class SuggestedStore {
  const SuggestedStore({
    required this.id,
    required this.name,
    required this.slug,
  });

  final int? id;
  final String name;
  final String slug;
}

/// `GET /carts/{public_id}` (and every cart write) → `CartSummary`.
class ServerCart {
  const ServerCart({
    required this.publicId,
    required this.lines,
    required this.couponCodes,
    required this.discountTotalSyp,
    required this.deliveryFeePerStoreSyp,
    this.groups = const [],
  });

  final String publicId;
  final List<CartLine> lines;
  final List<String> couponCodes;
  final int discountTotalSyp;
  final int deliveryFeePerStoreSyp;

  /// `store_groups[]` with the real per-store fee and who funds it.
  // BACKEND: AVAILABLE store_groups[].delivery_fee_syp / delivery_funded_by
  final List<CartStoreGroup> groups;

  static ServerCart? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final body = raw['data'] is Map ? raw['data'] as Map : raw;
    final publicId = stringOrNull(body['public_id']);
    if (publicId == null || publicId.isEmpty) return null;
    final lines = <CartLine>[];
    final groups = <CartStoreGroup>[];
    final rawGroups = body['store_groups'];
    if (rawGroups is List) {
      for (final group in rawGroups) {
        if (group is! Map) continue;
        final storeId = intOrNull(group['store_id']) ?? 0;
        final storeName = stringOrNull(group['store_name']) ?? '';
        final groupLines = <CartLine>[];
        final items = group['lines'];
        if (items is List) {
          for (final item in items) {
            if (item is! Map) continue;
            final line = CartLine.fromJson(Map<String, dynamic>.from(item));
            groupLines.add(
              line.storeId == 0
                  ? line.copyWith(storeId: storeId, storeName: storeName)
                  : line,
            );
          }
        }
        lines.addAll(groupLines);
        groups.add(
          CartStoreGroup(
            storeId: storeId,
            storeName: storeName,
            lines: groupLines,
            deliveryFeeSyp: intOrNull(group['delivery_fee_syp']) ?? 0,
            deliveryFundedBy: stringOrNull(group['delivery_funded_by']),
          ),
        );
      }
    }
    final codes = body['coupon_codes'];
    return ServerCart(
      publicId: publicId,
      lines: lines,
      groups: groups,
      couponCodes: [
        if (codes is List)
          for (final code in codes)
            if (stringOrNull(code) case final text?) text,
      ],
      discountTotalSyp: intOrNull(body['discount_total_syp']) ?? 0,
      deliveryFeePerStoreSyp:
          intOrNull(body['delivery_fee_per_store_syp']) ?? 0,
    );
  }
}

/// Account endpoints, mapped from backend routes/api.php (checkout 408f550)
/// and confirmed on the live API with unauthenticated probes (401 = route
/// exists). Reads go through the GET transport (Bearer added by the auth
/// interceptor); writes through [AuthWriteTransport], which refuses
/// anything outside [authWriteAllowlist].
///
/// Lists are paginated `{data, meta:{page, per_page, total, last_page}}`,
/// at most 50 per page; [maxPages] caps a full read at 200 rows.
// BACKEND: AVAILABLE every call in this class.
class AccountApi {
  AccountApi(this._reads, this._writes);

  final ApiTransport _reads;
  final AuthWriteTransport _writes;

  static const perPage = 50;
  static const maxPages = 4;

  Future<List<Map<String, dynamic>>> _allPages(String path) async {
    final out = <Map<String, dynamic>>[];
    for (var page = 1; page <= maxPages; page++) {
      final raw = await _reads.get(
        path,
        query: {'page': page, 'per_page': perPage},
      );
      if (raw is! Map) throw const FormatException('list');
      final data = raw['data'];
      if (data is List) {
        for (final item in data) {
          if (item is Map) out.add(Map<String, dynamic>.from(item));
        }
      }
      final meta = raw['meta'];
      final last = meta is Map ? intOrNull(meta['last_page']) ?? 1 : 1;
      if (page >= last || data is! List || data.isEmpty) break;
    }
    return out;
  }

  // Browsing history --------------------------------------------------------

  // Views are recorded by the server on the authenticated
  // `GET /products/{id}`; `POST /products/{id}/view` is not used (it would
  // count each open twice).

  /// The last 8 distinct products the signed-in buyer viewed, newest first:
  /// `recommendations.recently_viewed` of `GET /home` (the same list is in
  /// `GET /products/{id}/recommendations`). Built from
  /// `buyer_product_views`, visible products only.
  Future<List<ProductCardModel>> recentlyViewed() async {
    final raw = await _reads.get('/home');
    if (raw is! Map) throw const FormatException('home');
    final body = raw['recommendations'] == null && raw['data'] is Map
        ? raw['data'] as Map
        : raw;
    final home = HomeDto.fromJson(Map<String, dynamic>.from(body));
    return mapCards(home.recommendations?.recentlyViewed ?? const []);
  }

  // Favorites ---------------------------------------------------------------

  /// `GET /favorites` (ProductCardResource, newest first).
  Future<List<ProductCardModel>> favorites() async =>
      mapCards(cardsFromJson(await _allPages('/favorites')));

  /// `POST /favorites {product_id}`: 201 new, 200 already saved.
  Future<void> addFavorite(int productId) =>
      _writes.post('/favorites', data: {'product_id': productId});

  /// `DELETE /favorites/{product_id}` → 204 (also when not saved).
  Future<void> removeFavorite(int productId) =>
      _writes.delete('/favorites/$productId');

  // Watches -----------------------------------------------------------------

  /// `GET /product-watches`: cards with `watch_price_drop` and
  /// `watch_back_in_stock`.
  Future<List<ServerWatch>> watches() async {
    final rows = await _allPages('/product-watches');
    final out = <ServerWatch>[];
    for (final row in rows) {
      final card = mapCards(cardsFromJson([row])).firstOrNull;
      if (card == null) continue;
      out.add(
        ServerWatch(
          card: card,
          priceDrop: boolOrNull(row['watch_price_drop']) ?? true,
          backInStock: boolOrNull(row['watch_back_in_stock']) ?? true,
        ),
      );
    }
    return out;
  }

  /// `POST /product-watches {product_id, price_drop, back_in_stock}`.
  /// The server keeps an existing watch as it is (no flag update), so a
  /// flag change is DELETE + POST ([AccountListsController]).
  Future<void> addWatch(
    int productId, {
    required bool priceDrop,
    required bool backInStock,
  }) => _writes.post(
    '/product-watches',
    data: {
      'product_id': productId,
      'price_drop': priceDrop,
      'back_in_stock': backInStock,
    },
  );

  /// `DELETE /product-watches/{product_id}` → 204.
  Future<void> removeWatch(int productId) =>
      _writes.delete('/product-watches/$productId');

  // Followed stores ---------------------------------------------------------

  /// `GET /followed-stores` (BuyerStoreSummaryResource).
  Future<List<ServerFollowedStore>> followedStores() async {
    final rows = await _allPages('/followed-stores');
    return [
      for (final row in rows)
        if (stringOrNull(row['slug']) case final slug? when slug.isNotEmpty)
          ServerFollowedStore(
            id: intOrNull(row['id']) ?? 0,
            slug: slug,
            name: stringOrNull(row['name']) ?? '',
          ),
    ];
  }

  /// `GET /followed-stores/products` (first page, 50 cards).
  Future<List<ProductCardModel>> followedStoreProducts() async {
    final raw = await _reads.get(
      '/followed-stores/products',
      query: {'page': 1, 'per_page': perPage},
    );
    if (raw is! Map) throw const FormatException('followed products');
    return mapCards(cardsFromJson(raw['data']));
  }

  /// `POST /stores/{slug}/follow`: 201 new, 200 already followed.
  Future<void> follow(String slug) =>
      _writes.post('/stores/${Uri.encodeComponent(slug)}/follow');

  /// `DELETE /stores/{slug}/follow` → 204.
  Future<void> unfollow(String slug) =>
      _writes.delete('/stores/${Uri.encodeComponent(slug)}/follow');

  // Notifications -----------------------------------------------------------

  /// `GET /notifications` (first page, 50, newest first).
  Future<List<AppNotification>> notifications() async {
    final raw = await _reads.get(
      '/notifications',
      query: {'page': 1, 'per_page': perPage},
    );
    if (raw is! Map) throw const FormatException('notifications');
    final data = raw['data'];
    return [
      if (data is List)
        for (final item in data)
          if (item is Map)
            AppNotification.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  /// `POST /notifications/{id}/read`.
  Future<void> markNotificationRead(int id) =>
      _writes.post('/notifications/$id/read');

  // Search ------------------------------------------------------------------

  /// `GET /search/suggest?q=`. An empty [query] returns only `recent`.
  Future<SearchSuggestions> suggest(String query) async {
    final raw = await _reads.get(
      '/search/suggest',
      query: {if (query.trim().isNotEmpty) 'q': query.trim()},
    );
    if (raw is! Map) throw const FormatException('suggest');
    List<String> names(Object? list, String key) => [
      if (list is List)
        for (final item in list)
          if (item is Map)
            if (stringOrNull(item[key]) case final name? when name.isNotEmpty)
              name,
    ];
    final recent = raw['recent'];
    return SearchSuggestions(
      products: names(raw['products'], 'name_ar'),
      categories: names(raw['categories'], 'name_ar'),
      stores: names(raw['stores'], 'name'),
      storeRefs: [
        if (raw['stores'] case final List list)
          for (final item in list)
            if (item is Map)
              if (stringOrNull(item['name']) case final name?
                  when name.isNotEmpty)
                if (stringOrNull(item['slug']) case final slug?
                    when slug.isNotEmpty)
                  SuggestedStore(
                    id: item['id'] is num ? (item['id'] as num).toInt() : null,
                    name: name,
                    slug: slug,
                  ),
      ],
      recent: [
        if (recent is List)
          for (final item in recent)
            if (stringOrNull(item) case final text? when text.isNotEmpty) text,
      ],
    );
  }

  // Cart --------------------------------------------------------------------

  /// `POST /carts` (public) → `{public_id}`.
  Future<String> createCart() async {
    final raw = await _writes.post('/carts');
    final body = raw is Map && raw['data'] is Map ? raw['data'] : raw;
    final id = body is Map ? stringOrNull(body['public_id']) : null;
    if (id == null || id.isEmpty) throw const FormatException('cart');
    return id;
  }

  /// `POST /carts/{public_id}/attach` (auth): merges the cart into the
  /// buyer's open cart (if any) and returns the rotated `public_id`.
  Future<String> attachCart(String publicId) async {
    final raw = await _writes.post('/carts/$publicId/attach');
    final body = raw is Map && raw['data'] is Map ? raw['data'] : raw;
    final id = body is Map ? stringOrNull(body['public_id']) : null;
    if (id == null || id.isEmpty) throw const FormatException('attach');
    return id;
  }

  Future<ServerCart> _cart(Object? raw, String publicId) async {
    return ServerCart.fromJson(raw) ?? await cart(publicId);
  }

  /// `GET /carts/{public_id}`.
  Future<ServerCart> cart(String publicId) async {
    final cart = ServerCart.fromJson(await _reads.get('/carts/$publicId'));
    if (cart == null) throw const FormatException('cart');
    return cart;
  }

  /// `POST /carts/{public_id}/lines {product_option_id, quantity}`.
  Future<ServerCart> addCartLine(
    String publicId, {
    required int optionId,
    required int quantity,
  }) async => _cart(
    await _writes.post(
      '/carts/$publicId/lines',
      data: {'product_option_id': optionId, 'quantity': quantity},
    ),
    publicId,
  );

  /// `PATCH /carts/{public_id}/lines/{line} {quantity}`.
  Future<ServerCart> setCartLine(
    String publicId,
    int lineId,
    int quantity,
  ) async => _cart(
    await _writes.patch(
      '/carts/$publicId/lines/$lineId',
      data: {'quantity': quantity},
    ),
    publicId,
  );

  /// `DELETE /carts/{public_id}/lines/{line}`.
  Future<ServerCart> removeCartLine(String publicId, int lineId) async =>
      _cart(await _writes.delete('/carts/$publicId/lines/$lineId'), publicId);

  /// `POST /carts/{public_id}/coupons {code}`.
  Future<ServerCart> applyCoupon(String publicId, String code) async => _cart(
    await _writes.post('/carts/$publicId/coupons', data: {'code': code}),
    publicId,
  );

  /// `DELETE /carts/{public_id}/coupons/{code}`.
  Future<ServerCart> removeCoupon(String publicId, String code) async => _cart(
    await _writes.delete(
      '/carts/$publicId/coupons/${Uri.encodeComponent(code)}',
    ),
    publicId,
  );

  // Addresses ---------------------------------------------------------------
  // BACKEND: AVAILABLE GET/POST/PATCH/DELETE /addresses (auth). The server
  // finds the neighborhood from lat/lng; there is no neighborhood_id field.

  static List<Object?> _list(Object? raw) => raw is Map && raw['data'] is List
      ? raw['data'] as List
      : raw is List
      ? raw
      : const [];

  static Map<String, dynamic> _body(Object? raw, String what) {
    final body = raw is Map && raw['data'] is Map ? raw['data'] : raw;
    if (body is! Map) throw FormatException(what);
    return Map<String, dynamic>.from(body);
  }

  /// `GET /addresses`.
  Future<List<BuyerAddress>> addresses() async => [
    for (final item in _list(await _reads.get('/addresses')))
      if (item is Map) BuyerAddress.fromJson(Map<String, dynamic>.from(item)),
  ];

  /// `POST /addresses {lat, lng, landmark?, label?}`.
  Future<BuyerAddress> createAddress({
    required double lat,
    required double lng,
    String? landmark,
    String? label,
  }) async => BuyerAddress.fromJson(
    _body(
      await _writes.post(
        '/addresses',
        data: {
          'lat': lat,
          'lng': lng,
          if (landmark != null && landmark.isNotEmpty) 'landmark': landmark,
          if (label != null && label.isNotEmpty) 'label': label,
        },
      ),
      'address',
    ),
  );

  /// `PATCH /addresses/{id}`.
  Future<BuyerAddress> updateAddress(
    int id, {
    double? lat,
    double? lng,
    String? landmark,
    String? label,
  }) async => BuyerAddress.fromJson(
    _body(
      await _writes.patch(
        '/addresses/$id',
        data: {
          if (lat != null && lng != null) ...{'lat': lat, 'lng': lng},
          'landmark': ?landmark,
          'label': ?label,
        },
      ),
      'address',
    ),
  );

  /// `DELETE /addresses/{id}`.
  Future<void> deleteAddress(int id) => _writes.delete('/addresses/$id');

  // Checkout ----------------------------------------------------------------
  // BACKEND: AVAILABLE POST /checkouts, POST /checkouts/{id}/payment (auth),
  // both with an `Idempotency-Key` (uuid) header.

  /// `POST /checkouts`.
  Future<CheckoutResult> createCheckout({
    required String cartPublicId,
    required int addressId,
    required String deliveryMethod,
    required String idempotencyKey,
    int? deliverySlotId,
    int? pickupPointId,
  }) async => CheckoutResult.fromJson(
    _body(
      await _writes.post(
        '/checkouts',
        data: {
          'cart_public_id': cartPublicId,
          'address_id': addressId,
          'delivery_method': deliveryMethod,
          'delivery_slot_id': ?deliverySlotId,
          'pickup_point_id': ?pickupPointId,
        },
        headers: {'Idempotency-Key': idempotencyKey},
      ),
      'checkout',
    ),
  );

  /// `POST /checkouts/{public_id}/payment`.
  Future<void> payCheckout({
    required String publicId,
    required String method,
    required int amountSyp,
    required String idempotencyKey,
    String? reference,
    String? payerAccount,
    String? reportedPaidAt,
  }) async {
    await _writes.post(
      '/checkouts/$publicId/payment',
      data: {
        'method': method,
        'amount_syp': amountSyp,
        'reference': ?reference,
        'payer_account': ?payerAccount,
        'reported_paid_at': ?reportedPaidAt,
      },
      headers: {'Idempotency-Key': idempotencyKey},
    );
  }
}
