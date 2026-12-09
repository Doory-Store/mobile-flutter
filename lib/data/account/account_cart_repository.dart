import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/network/api_exception.dart';
import '../models/catalog_models.dart';
import '../models/commerce_models.dart';
import '../repositories/commerce/commerce_contracts.dart';
import '../repositories/commerce/mock_repositories.dart';
import 'account_api.dart';
import 'account_scope.dart';

/// The signed-in buyer's server cart.
///
/// A guest keeps the device cart ([MockCartRepository]) and checks out from
/// it as before. Signed in:
///
/// * The cart is found by its `public_id`, kept per account on this device
///   ([idKey]). With none (new device, expired, or converted at checkout),
///   an empty cart is created and attached: `POST /carts/{id}/attach`
///   merges it into the buyer's open cart, if any, and returns that cart's
///   rotated `public_id`. That is how a second device finds the cart.
/// * Entering the signed-in scope with guest lines merges them once: a new
///   guest cart gets the lines (`POST /carts/{id}/lines`, by option id),
///   then it is attached (the server merges it into the open cart). Lines
///   that went in leave the device cart. Lines with no option id are moved
///   into the account's own device list ([localKey]); lines that failed on
///   the network stay in the guest cart for the next try. If the attach
///   fails nothing is removed and the unattached cart is simply abandoned
///   (it expires), so a retry never doubles quantities.
/// * Option ids: the server takes only `product_option_id`. A draft without
///   one is resolved first ([OptionResolver]: `GET /products/{id}` →
///   the option with the same label, else the only option). Every live
///   product has at least one option (single-option products expose one
///   «قطعة» option), so this covers re-orders and card adds.
/// * Anything still without an option id is kept on the device per account
///   ([localKey]) and shown in the SAME cart (negative line ids), so totals,
///   badge and checkout include it.
/// * Server lines carry no photo or slug, so those are kept per account on
///   this device ([extrasKey]) from the add.
///
/// Guest (MD-22, Decision 2): [AccountCartRepository.guest] keeps a public
/// server cart too (`POST /carts` needs no auth), id in [guestIdKey]. The
/// device cart's lines move into it on first use; option-less lines stay on
/// the device. Signing in attaches that guest cart (`POST /carts/{id}/attach`
/// merges it into the buyer's open cart) and forgets the guest id. No
/// `X-Guest-Key` is sent.
///
/// BACKEND: AVAILABLE POST /carts, GET /carts/{public_id},
/// POST /carts/{public_id}/lines, PATCH/DELETE /carts/{public_id}/lines/{line},
/// POST /carts/{public_id}/coupons, DELETE /carts/{public_id}/coupons/{code},
/// POST /carts/{public_id}/attach.
/// BACKEND: MISSING «my open cart» read (GET /carts/me): the attach of an
/// empty cart stands in for it and rotates the id other devices hold.
/// BACKEND: MISSING photo / product slug on cart lines.
/// BACKEND: MISSING cart lines without `product_option_id` (the request
/// requires it; such lines stay on the device per account).
/// Option id for [productId] (matching [label] when several), or null.
typedef OptionResolver = Future<int?> Function(int productId, String? label);

class AccountCartRepository implements CartRepository {
  AccountCartRepository({
    required int this.userId,
    required this.api,
    required this.prefs,
    required this.guest,
    required this.local,
    this.resolveOption,
  });

  /// The guest's public server cart. [device] is the device cart: its lines
  /// with an option move to the server; the rest stay and show in the same
  /// cart.
  AccountCartRepository.guest({
    required this.api,
    required this.prefs,
    required MockCartRepository device,
    this.resolveOption,
  }) : userId = null,
       guest = device,
       local = device;

  /// Null for the guest cart.
  final int? userId;
  final AccountApi api;
  final SharedPreferences prefs;

  /// The device cart, read once for the sign-in merge.
  final MockCartRepository guest;

  /// This account's option-less lines (never the guest cart).
  final MockCartRepository local;

  /// Finds the option id for a draft that has none; null = keep it local.
  final OptionResolver? resolveOption;

  AccountApi get _api => api;
  SharedPreferences get _prefs => prefs;
  MockCartRepository get _guest => guest;

  static String idKey(int userId) => 'doory.cart.public_id.u$userId';
  static String extrasKey(int userId) => 'doory.cart.extras.u$userId';
  static String localKey(int userId) => 'doory.cart.local.u$userId';

  /// The guest server cart's id and line extras.
  static const guestIdKey = 'doory.cart.public_id';
  static const guestExtrasKey = 'doory.cart.extras.guest';

  bool get _isGuest => userId == null;
  String get _idKey => _isGuest ? guestIdKey : idKey(userId!);
  String get _extrasKey => _isGuest ? guestExtrasKey : extrasKey(userId!);

  /// Set when a saved cart id had expired and a new cart was made.
  bool _recreated = false;
  List<CartStoreGroup> _serverGroups = const [];
  CartSnapshot _lastServer = const CartSnapshot();

  String? _publicId;
  int _fee = 0;
  Future<void>? _ready;

  /// How many guest lines the last merge could not move (shown by tests
  /// and the report; the lines stay in the device cart).
  int unmergedGuestLines = 0;

  @override
  bool get isSample => false;

  @override
  int get deliveryFeePerStoreSyp => _fee;

  @override
  String? get publicId => _publicId;

  Future<void> _ensure() => _ready ??= _open().whenComplete(() {
    if (_publicId == null) _ready = null;
  });

  Future<void> _open() async {
    _publicId = _prefs.getString(_idKey);
    if (_isGuest) {
      await _moveDeviceLines();
      return;
    }
    await _attachGuestCart();
    await _mergeGuest();
    if (_publicId != null) return;
    final created = await _api.createCart();
    await _remember(await _api.attachCart(created));
  }

  Future<void> _remember(String publicId) async {
    _publicId = publicId;
    await _prefs.setString(_idKey, publicId);
  }

  /// Signed in: the guest's server cart joins the account's open cart.
  // BACKEND: AVAILABLE POST /carts/{id}/attach (merges quantities into the
  // open cart; old account lines come back with it).
  Future<void> _attachGuestCart() async {
    final guestId = _prefs.getString(guestIdKey);
    if (guestId == null) return;
    try {
      await _remember(await _api.attachCart(guestId));
    } catch (error) {
      if (isSessionGone(error)) rethrow;
      if (!_cartGone(error)) return; // network: try again next open
    }
    await _prefs.remove(guestIdKey);
    final guestExtras = _readExtras(guestExtrasKey);
    _extrasMap.addAll(guestExtras);
    await _saveExtras();
    await _prefs.remove(guestExtrasKey);
  }

  /// Guest: device-cart lines that have an option move to the server cart
  /// (created on the first one).
  Future<void> _moveDeviceLines() async {
    final device = await _guest.load();
    for (final line in device.lines) {
      final option = await _optionFor(
        line.productId,
        line.productOptionId,
        line.optionLabel,
      );
      if (option == null) continue;
      try {
        _publicId ??= await _createGuestCart();
        await _api.addCartLine(
          _publicId!,
          optionId: option,
          quantity: line.quantity,
        );
      } catch (error) {
        if (_cartGone(error)) {
          await _prefs.remove(_idKey);
          _publicId = null;
          _recreated = true;
        }
        continue;
      }
      _rememberExtras(_extrasFromLine(line), line.productId);
      await _guest.removeLine(line.id);
    }
    await _saveExtras();
  }

  Future<String> _createGuestCart() async {
    final id = await _api.createCart();
    await _remember(id);
    return id;
  }

  Future<int?> _optionFor(int productId, int? option, String? label) async {
    if (option != null) return option;
    final resolve = resolveOption;
    if (resolve == null) return null;
    try {
      return await resolve(productId, label);
    } catch (_) {
      return null;
    }
  }

  Future<void> _mergeGuest() async {
    final guest = await _guest.load();
    if (guest.lines.isEmpty) return;
    final withOption = <(CartLine, int)>[];
    final keepLocal = <CartLine>[];
    for (final line in guest.lines) {
      final option = await _optionFor(
        line.productId,
        line.productOptionId,
        line.optionLabel,
      );
      if (option == null) {
        keepLocal.add(line);
      } else {
        withOption.add((line, option));
      }
    }
    // Option-less lines move into this account's device list.
    for (final line in keepLocal) {
      await local.addLine(_draftFrom(line));
      await _guest.removeLine(line.id);
    }
    unmergedGuestLines = 0;
    if (withOption.isEmpty) return;
    final String temp;
    try {
      temp = await _api.createCart();
    } catch (error) {
      if (isSessionGone(error)) rethrow;
      unmergedGuestLines = withOption.length;
      return;
    }
    final moved = <int>[];
    for (final (line, option) in withOption) {
      try {
        await _api.addCartLine(temp, optionId: option, quantity: line.quantity);
        moved.add(line.id);
        _rememberExtras(_extrasFromLine(line), line.productId);
      } catch (error) {
        if (isSessionGone(error)) rethrow;
      }
    }
    unmergedGuestLines = withOption.length - moved.length;
    if (moved.isEmpty) return;
    try {
      await _remember(await _api.attachCart(temp));
    } catch (error) {
      if (isSessionGone(error)) rethrow;
      unmergedGuestLines = withOption.length;
      return;
    }
    await _saveExtras();
    for (final id in moved) {
      await _guest.removeLine(id);
    }
  }

  static CartLineDraft _draftFrom(CartLine line) => CartLineDraft(
    product: ProductCardModel(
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
    ),
    quantity: line.quantity,
    optionId: line.productOptionId,
    optionLabel: line.optionLabel,
    storeId: line.storeId,
  );

  /// Local lines show with negative ids so they never collide with server
  /// line ids.
  static CartLine _localView(CartLine line) => CartLine(
    id: -line.id,
    productId: line.productId,
    productName: line.productName,
    quantity: line.quantity,
    storeId: line.storeId,
    storeName: line.storeName,
    productRef: line.productRef,
    productOptionId: line.productOptionId,
    optionLabel: line.optionLabel,
    photoUrl: line.photoUrl,
    storeSlug: line.storeSlug,
    priceSyp: line.priceSyp,
    priceIsEstimate: line.priceIsEstimate,
    available: line.available,
    canPurchase: line.canPurchase,
    compareAtSyp: line.compareAtSyp,
    discountPercent: line.discountPercent,
    priceAtAddSyp: line.priceAtAddSyp,
    brandName: line.brandName,
  );

  /// The one cart the shopper sees: server lines + this account's local
  /// lines.
  Future<CartSnapshot> _merged(CartSnapshot server) async {
    final mine = await local.load();
    final lines = [
      ...server.lines,
      for (final line in mine.lines) _localView(line),
    ];
    final recreated = _recreated;
    _recreated = false;
    return CartSnapshot(
      lines: lines,
      coupons: server.coupons,
      publicId: _publicId,
      recreated: recreated || server.recreated,
      groups: CartCalculator.groupLines(
        lines,
        serverGroups: _serverGroups,
        deliveryFeePerStoreSyp: _fee,
      ),
    );
  }

  /// The cart id is gone (expired, converted, or another account's).
  static bool _cartGone(Object error) =>
      error is ApiException &&
      (error.kind == ApiFailureKind.notFound ||
          error.kind == ApiFailureKind.forbidden);

  /// Runs [op] on the server cart. A guest with no server cart yet reads
  /// as the device lines alone unless [create] (a write) is set.
  Future<CartSnapshot> _run(
    Future<ServerCart> Function(String publicId) op, {
    bool create = true,
  }) async {
    await _ensure();
    if (_publicId == null) {
      if (!_isGuest) throw StateError('cart not open');
      if (!create) {
        _serverGroups = const [];
        return _merged(const CartSnapshot());
      }
      await _createGuestCart();
    }
    try {
      return await _merged(_snapshot(await op(_publicId!)));
    } catch (error) {
      if (!_cartGone(error)) rethrow;
      await _prefs.remove(_idKey);
      _publicId = null;
      _ready = null;
      _recreated = true;
      await _ensure();
      if (_isGuest && _publicId == null) {
        if (!create) {
          _serverGroups = const [];
          return _merged(const CartSnapshot());
        }
        await _createGuestCart();
      }
      return await _merged(_snapshot(await op(_publicId!)));
    }
  }

  Map<int, Map<String, String>>? _extras;

  Map<int, Map<String, String>> get _extrasMap =>
      _extras ??= _readExtras(_extrasKey);

  Map<int, Map<String, String>> _readExtras(String key) {
    final out = <int, Map<String, String>>{};
    try {
      final raw = _prefs.getString(key);
      final decoded = raw == null ? null : jsonDecode(raw);
      if (decoded is Map) {
        decoded.forEach((key, value) {
          final id = int.tryParse('$key');
          if (id != null && value is Map) {
            out[id] = {
              for (final e in value.entries)
                if (e.value is String) '${e.key}': e.value as String,
            };
          }
        });
      }
    } catch (_) {}
    return out;
  }

  /// What a server line lacks (photo, slug, brand, compare-at price, the
  /// price when added), kept from the add.
  // BACKEND: MISSING photo, store slug, brand, compare_at, discount and
  // price-at-add on cart lines.
  static Map<String, String> _extrasFromLine(CartLine line) => {
    'photo': ?line.photoUrl,
    'store_slug': ?line.storeSlug,
    'product_ref': ?line.productRef,
    'brand': ?line.brandName,
    if (line.compareAtSyp != null) 'compare_at': '${line.compareAtSyp}',
    if (line.discountPercent != null) 'discount': '${line.discountPercent}',
    if ((line.priceAtAddSyp ?? line.priceSyp) case final price?)
      'price_at_add': '$price',
  };

  static Map<String, String> _extrasFromProduct(ProductCardModel product) => {
    'photo': ?product.photoUrl,
    'store_slug': ?product.storeSlug,
    'product_ref': product.ref,
    'brand': ?product.brandName,
    if (product.compareAtSyp != null) 'compare_at': '${product.compareAtSyp}',
    if (product.discountPercent != null)
      'discount': '${product.discountPercent}',
    if (product.priceSyp != null) 'price_at_add': '${product.priceSyp}',
  };

  void _rememberExtras(Map<String, String> extra, int productId) {
    _extrasMap[productId] = extra;
  }

  Future<void> _saveExtras() async {
    final map = _extrasMap;
    if (map.length > 200) {
      map.remove(map.keys.first);
    }
    await _prefs.setString(
      _extrasKey,
      jsonEncode({for (final e in map.entries) '${e.key}': e.value}),
    );
  }

  CartSnapshot _snapshot(ServerCart cart) {
    _fee = cart.deliveryFeePerStoreSyp;
    if (cart.publicId != _publicId) {
      _publicId = cart.publicId;
      _prefs.setString(_idKey, cart.publicId);
    }
    final extras = _extrasMap;
    CartLine withExtras(CartLine line) {
      final extra = extras[line.productId];
      if (extra == null) return line;
      return CartLine(
        id: line.id,
        productId: line.productId,
        productName: line.productName,
        quantity: line.quantity,
        storeId: line.storeId,
        storeName: line.storeName,
        productRef: line.productRef ?? extra['product_ref'],
        productOptionId: line.productOptionId,
        optionLabel: line.optionLabel,
        photoUrl: line.photoUrl ?? extra['photo'],
        storeSlug: line.storeSlug ?? extra['store_slug'],
        priceSyp: line.priceSyp,
        priceIsEstimate: line.priceIsEstimate,
        available: line.available,
        canPurchase: line.canPurchase,
        brandName: line.brandName ?? extra['brand'],
        compareAtSyp:
            line.compareAtSyp ?? int.tryParse(extra['compare_at'] ?? ''),
        discountPercent:
            line.discountPercent ?? int.tryParse(extra['discount'] ?? ''),
        priceAtAddSyp:
            line.priceAtAddSyp ?? int.tryParse(extra['price_at_add'] ?? ''),
        lineTotalSypOverride: line.lineTotalSypOverride,
      );
    }

    final lines = [for (final line in cart.lines) withExtras(line)];
    _serverGroups = cart.groups;
    return _lastServer = CartSnapshot(
      lines: lines,
      coupons: [
        for (var i = 0; i < cart.couponCodes.length; i++)
          AppliedCoupon(
            code: cart.couponCodes[i],
            discountSyp: i == 0 ? cart.discountTotalSyp : 0,
          ),
      ],
    );
  }

  /// After a successful checkout the server cart is converted: forget its
  /// id quietly so the next read opens a fresh cart (no «حدّثنا سلتك»).
  Future<void> forgetConverted() async {
    await _prefs.remove(_idKey);
    _publicId = null;
    _ready = null;
    _serverGroups = const [];
    _lastServer = const CartSnapshot();
  }

  @override
  Future<CartSnapshot> load() => _run(_api.cart, create: false);

  @override
  Future<CartSnapshot> addLine(CartLineDraft draft) async {
    final product = draft.product;
    final option = await _optionFor(
      product.id,
      draft.optionId,
      draft.optionLabel,
    );
    if (option == null) {
      // BACKEND: MISSING option-less cart lines: kept on the device for
      // this account and shown in the same cart.
      await local.addLine(draft);
      return load();
    }
    _rememberExtras(_extrasFromProduct(product), product.id);
    await _saveExtras();
    try {
      return await _run(
        (id) => _api.addCartLine(
          id,
          optionId: option,
          quantity: draft.quantity.clamp(1, 99),
        ),
      );
    } on ApiException catch (error) {
      // A guest offline keeps the line on the device; it moves to the
      // server cart on the next open.
      if (!_isGuest || error.kind != ApiFailureKind.network) rethrow;
      await local.addLine(draft);
      return _merged(_lastServer);
    }
  }

  @override
  Future<CartSnapshot> updateQuantity(int lineId, int quantity) async {
    if (lineId < 0) {
      await local.updateQuantity(-lineId, quantity);
      return load();
    }
    return _run((id) => _api.setCartLine(id, lineId, quantity.clamp(1, 99)));
  }

  @override
  Future<CartSnapshot> removeLine(int lineId) async {
    if (lineId < 0) {
      await local.removeLine(-lineId);
      return load();
    }
    return _run((id) => _api.removeCartLine(id, lineId));
  }

  @override
  Future<CartSnapshot> applyCoupon(String code) async {
    final normalized = code.trim();
    if (normalized.isEmpty) throw const DomainRejection('أدخل رمز القسيمة.');
    try {
      return await _run((id) => _api.applyCoupon(id, normalized));
    } on ApiException catch (error) {
      if (error.kind == ApiFailureKind.validation) {
        throw DomainRejection(accountErrorMessage(error));
      }
      rethrow;
    }
  }

  @override
  Future<CartSnapshot> removeCoupon(String code) =>
      _run((id) => _api.removeCoupon(id, code));

  @override
  Future<CartSnapshot> clear() async {
    await local.clear();
    var snapshot = await load();
    for (final line in snapshot.lines) {
      snapshot = await removeLine(line.id);
    }
    return snapshot;
  }
}
