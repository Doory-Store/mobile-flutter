// Live implementations of the commerce contracts.
//
// Each method names the buyer endpoint it maps to (see the backend
// `docs/openapi/buyer-v1.yaml`). They throw [NotWiredException] until the
// transport gains authenticated POST/PATCH/DELETE support and the matching
// business rules are approved. Switching a provider in
// `commerce_providers.dart` from Mock to Live is the wiring step.

import '../../../core/network/api_transport.dart';
import '../../account/account_api.dart';
import '../../checkout/neighborhood_centroids.dart';
import '../../models/commerce_models.dart';
import 'commerce_contracts.dart';

Never _todo(String endpoint) => throw NotWiredException(endpoint);

class LiveCartRepository implements CartRepository {
  @override
  bool get isSample => false;
  @override
  int get deliveryFeePerStoreSyp => 0;
  @override
  String? get publicId => null;
  @override
  Future<CartSnapshot> load() async => _todo('GET /carts/{public_id}');
  @override
  Future<CartSnapshot> addLine(CartLineDraft draft) async =>
      _todo('POST /carts/{public_id}/lines');
  @override
  Future<CartSnapshot> updateQuantity(int lineId, int quantity) async =>
      _todo('PATCH /carts/{public_id}/lines/{line}');
  @override
  Future<CartSnapshot> removeLine(int lineId) async =>
      _todo('DELETE /carts/{public_id}/lines/{line}');
  @override
  Future<CartSnapshot> applyCoupon(String code) async =>
      _todo('POST /carts/{public_id}/coupons');
  @override
  Future<CartSnapshot> removeCoupon(String code) async =>
      _todo('DELETE /carts/{public_id}/coupons/{code}');
  @override
  Future<CartSnapshot> clear() async => _todo('POST /carts');
}

/// Buyer auth, wired (the one exception to GET-only). The Bearer header and
/// the 401 handling live in `AuthInterceptor`; nothing here logs.
// BACKEND: AVAILABLE POST /auth/otp, POST /auth/otp/verify, POST /auth/login,
// GET /me, PATCH /me, POST /auth/logout
class LiveAuthRepository implements AuthRepository {
  LiveAuthRepository(this._writes, this._reads);

  final AuthWriteTransport _writes;
  final ApiTransport _reads;

  @override
  bool get isSample => false;

  @override
  Future<OtpChallenge> requestOtp(
    String phone, {
    String purpose = 'login',
  }) async {
    final raw = await _writes.post(
      '/auth/otp',
      data: {'phone': phone, 'purpose': purpose},
    );
    return OtpChallenge.fromJson(phone, _map(raw));
  }

  @override
  Future<BuyerSession> verifyOtp(
    String phone,
    String code, {
    String? referralCode,
    String purpose = 'login',
  }) async {
    final referral = referralCode?.trim();
    final raw = await _writes.post(
      '/auth/otp/verify',
      data: {
        'phone': phone,
        'code': code.trim(),
        'purpose': purpose,
        if (referral != null && referral.isNotEmpty) 'referral_code': referral,
      },
    );
    return _session(raw);
  }

  @override
  Future<BuyerSession> loginWithPassword(String phone, String password) async {
    final raw = await _writes.post(
      '/auth/login',
      data: {'phone': phone, 'password': password},
    );
    return _session(raw);
  }

  @override
  Future<BuyerUser> me() async =>
      BuyerUser.fromJson(_map(await _reads.get('/me')));

  @override
  Future<BuyerUser> updateName(String name) async => BuyerUser.fromJson(
    _map(await _writes.patch('/me', data: {'name': name.trim()})),
  );

  @override
  Future<void> logout() async {
    await _writes.post('/auth/logout');
  }

  @override
  Future<BuyerSession> socialLogin(String provider, String idToken) async {
    if (provider != 'google') {
      throw ArgumentError.value(provider, 'provider', 'only google is wired');
    }
    final raw = await _writes.post(
      '/auth/social/google',
      data: {'id_token': idToken},
    );
    return _session(raw);
  }

  @override
  Future<BuyerUser> updateCredentials({String? email, String? password}) async {
    final raw = await _writes.patch(
      '/me/credentials',
      data: {
        if (email != null) 'email': email.trim(),
        if (password != null) 'password': password,
      },
    );
    return BuyerUser.fromJson(_map(raw));
  }

  @override
  Future<List<BuyerSessionInfo>> sessions() async {
    final raw = _map(await _reads.get('/me/sessions'))['sessions'];
    if (raw is! List) return const [];
    return [
      for (final row in raw)
        if (row is Map)
          BuyerSessionInfo.fromJson(Map<String, dynamic>.from(row)),
    ];
  }

  @override
  Future<void> revokeSession(int tokenId) async {
    await _writes.delete('/me/sessions/$tokenId');
  }

  @override
  Future<OtpChallenge> requestPhoneChangeOld(String currentPhone) async {
    final raw = await _writes.post('/me/phone-change/request-old');
    return OtpChallenge.fromJson(currentPhone, _map(raw));
  }

  @override
  Future<OtpChallenge> requestPhoneChangeNew(String newPhone) async {
    final raw = await _writes.post(
      '/me/phone-change/request-new',
      data: {'phone': newPhone},
    );
    return OtpChallenge.fromJson(newPhone, _map(raw));
  }

  @override
  Future<String> completePhoneChange(
    String newPhone,
    String oldCode,
    String newCode,
  ) async {
    final raw = await _writes.post(
      '/me/phone-change/complete',
      data: {
        'new_phone': newPhone,
        'old_code': oldCode.trim(),
        'new_code': newCode.trim(),
      },
    );
    final phone = _map(raw)['phone'];
    return phone is String && phone.isNotEmpty ? phone : newPhone;
  }

  @override
  Future<ReferralInfo> referral() async =>
      ReferralInfo.fromJson(_map(await _reads.get('/referrals/me')));

  // BACKEND: AVAILABLE POST /me/data-requests {type: deletion} (schedules the
  // deletion). BACKEND: MISSING DELETE /me (immediate delete + token revoke).
  @override
  bool get supportsAccountDeletion => true;

  @override
  Future<void> requestAccountDeletion() async {
    await _writes.post('/me/data-requests', data: {'type': 'deletion'});
  }

  static Map<String, dynamic> _map(Object? raw) =>
      raw is Map ? Map<String, dynamic>.from(raw) : const {};

  static BuyerSession _session(Object? raw) {
    final session = BuyerSession.fromJson(_map(raw));
    if (session.token.isEmpty) {
      throw const FormatException('token missing');
    }
    return session;
  }
}

/// Signed-in addresses and the public neighborhoods / slots / pickup lists.
// BACKEND: AVAILABLE GET/POST/PATCH/DELETE /addresses (auth),
// GET /neighborhoods (public).
class LiveAddressRepository implements AddressRepository {
  LiveAddressRepository(this._api, this._reads);

  final AccountApi _api;
  final ApiTransport _reads;

  @override
  bool get isSample => false;

  @override
  Future<List<BuyerAddress>> list() async {
    final items = await _api.addresses();
    // BACKEND: MISSING default-address flag: the first one is the default.
    return [
      for (var i = 0; i < items.length; i++)
        items[i].copyWith(isDefault: i == 0),
    ];
  }

  @override
  Future<List<Neighborhood>> neighborhoods({int cityId = 1}) async {
    final raw = await _reads.get('/neighborhoods', query: {'city_id': cityId});
    return [
      for (final item in _items(raw))
        if (item is Map) Neighborhood.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  @override
  Future<List<BuyerAddress>> save(BuyerAddress address) async {
    // The point decides the neighborhood on the server; with no map picker
    // the neighborhood's centre is sent.
    final point = NeighborhoodCentroids.of(address.neighborhoodId);
    if (address.id == 0) {
      await _api.createAddress(
        lat: point.lat,
        lng: point.lng,
        landmark: address.landmark,
        label: address.label,
      );
    } else {
      await _api.updateAddress(
        address.id,
        lat: address.neighborhoodId == null ? null : point.lat,
        lng: address.neighborhoodId == null ? null : point.lng,
        landmark: address.landmark,
        label: address.label,
      );
    }
    return list();
  }

  @override
  Future<List<BuyerAddress>> delete(int id) async {
    await _api.deleteAddress(id);
    return list();
  }

  // BACKEND: MISSING a default-address contract: kept on screen only.
  @override
  Future<List<BuyerAddress>> setDefault(int id) async => [
    for (final item in await list()) item.copyWith(isDefault: item.id == id),
  ];
}

List<Object?> _items(Object? raw) => raw is Map && raw['data'] is List
    ? raw['data'] as List
    : raw is List
    ? raw
    : const [];

/// Live checkout (MD-22): real order through `POST /checkouts`.
// BACKEND: AVAILABLE GET /payment-guide, GET /delivery/slots,
// GET /pickup-points (public); POST /checkouts, POST /checkouts/{id}/payment
// (auth, Idempotency-Key).
class LiveCheckoutRepository implements CheckoutRepository {
  LiveCheckoutRepository(this._api, this._reads);

  final AccountApi _api;
  final ApiTransport _reads;
  Map<String, String> _accounts = const {};

  @override
  bool get isSample => false;

  /// Receiving wallet numbers, when `/payment-guide` lists them.
  @override
  Map<String, String> get receivingAccounts => _accounts;

  @override
  Future<List<PaymentMethodGuide>> paymentGuide() async {
    final raw = await _reads.get('/payment-guide');
    final methods = raw is Map && raw['methods'] is List
        ? raw['methods'] as List
        : _items(raw);
    final accounts = <String, String>{};
    for (final item in methods) {
      if (item is! Map) continue;
      final method = item['method']?.toString();
      final account = item['receiving_account'] ?? item['account'];
      if (method != null && account is String && account.isNotEmpty) {
        accounts[method] = account;
      }
    }
    _accounts = accounts;
    return [
      for (final item in methods)
        if (item is Map)
          PaymentMethodGuide.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  @override
  Future<List<DeliverySlot>> deliverySlots({int? neighborhoodId}) async {
    final raw = await _reads.get(
      '/delivery/slots',
      query: {'neighborhood_id': ?neighborhoodId},
    );
    return [
      for (final item in _items(raw))
        if (item is Map) DeliverySlot.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  @override
  Future<List<PickupPoint>> pickupPoints({int cityId = 1}) async {
    final raw = await _reads.get('/pickup-points', query: {'city_id': cityId});
    return [
      for (final item in _items(raw))
        if (item is Map) PickupPoint.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  @override
  Future<CheckoutResult> previewCheckout(
    CheckoutDraft draft,
    CartSummary cart,
  ) async => _todo('preview (live orders use placeOrder)');

  @override
  Future<CheckoutResult> placeOrder({
    required String cartPublicId,
    required int addressId,
    required DeliveryMethod method,
    required String idempotencyKey,
    int? deliverySlotId,
    int? pickupPointId,
  }) => _api.createCheckout(
    cartPublicId: cartPublicId,
    addressId: addressId,
    deliveryMethod: method.apiValue,
    idempotencyKey: idempotencyKey,
    deliverySlotId: deliverySlotId,
    pickupPointId: pickupPointId,
  );

  @override
  Future<void> pay({
    required String checkoutPublicId,
    required String method,
    required int amountSyp,
    required String idempotencyKey,
    String? reference,
    String? payerAccount,
    String? reportedPaidAt,
  }) => _api.payCheckout(
    publicId: checkoutPublicId,
    method: method,
    amountSyp: amountSyp,
    idempotencyKey: idempotencyKey,
    reference: reference,
    payerAccount: payerAccount,
    reportedPaidAt: reportedPaidAt,
  );
}

class LiveOrderRepository implements OrderRepository {
  @override
  bool get isSample => false;
  @override
  Future<List<OrderListItem>> list() async => _todo('GET /orders');
  @override
  Future<OrderDetail?> detail(String publicId) async =>
      _todo('GET /orders/{public_id}');
}

/// The signed-in buyer's notifications.
///
/// BACKEND: AVAILABLE GET /notifications (first page, 50), POST
/// /notifications/{id}/read.
/// BACKEND: MISSING unread-count, read-all and mark-unread endpoints: the
/// badge counts the loaded page, «قراءة الكل» sends one POST per unread.
/// Preferences: BACKEND: AVAILABLE GET/PATCH /me/notification-preferences,
/// not wired yet (out of MD-13): they stay on [preferencesFallback].
class LiveNotificationRepository implements NotificationRepository {
  LiveNotificationRepository(this._api, this.preferencesFallback);

  final AccountApi _api;
  final NotificationRepository preferencesFallback;
  List<AppNotification> _items = const [];

  @override
  bool get isSample => false;

  @override
  Future<List<AppNotification>> list() async =>
      _items = await _api.notifications();

  static AppNotification _read(AppNotification item, DateTime at) {
    if (item.isRead) return item;
    return AppNotification(
      id: item.id,
      eventKey: item.eventKey,
      title: item.title,
      body: item.body,
      readAt: at,
      createdAt: item.createdAt,
      orderPublicId: item.orderPublicId,
    );
  }

  @override
  Future<List<AppNotification>> markRead(int id) async {
    await _api.markNotificationRead(id);
    final now = DateTime.now();
    return _items = [
      for (final item in _items) item.id == id ? _read(item, now) : item,
    ];
  }

  @override
  Future<List<AppNotification>> markAllRead() async {
    for (final item in _items.where((item) => !item.isRead).toList()) {
      await markRead(item.id);
    }
    return _items;
  }

  @override
  Future<NotificationPreferences> preferences() =>
      preferencesFallback.preferences();

  @override
  Future<NotificationPreferences> updatePreferences(
    NotificationPreferences next,
  ) => preferencesFallback.updatePreferences(next);
}

class LiveEngagementRepository implements EngagementRepository {
  @override
  bool get isSample => false;
  @override
  String get supportPhone => '';
  @override
  String get supportWhatsapp => '';
  @override
  Future<List<Review>> productReviews(int productId) async =>
      _todo('GET /products/{id}/reviews');
  @override
  Future<List<Review>> storeReviews(String slug) async =>
      _todo('GET /stores/{slug}/reviews');
  @override
  Future<List<HelpArticle>> helpArticles() async => _todo('GET /help/articles');
  @override
  Future<List<SupportTicket>> tickets() async => _todo('GET /support/tickets');
}
