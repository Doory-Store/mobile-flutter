// Repository contracts for the commerce domains.
//
// Every domain has one interface, a Mock implementation fed by
// `MockFixtures`, and a Live implementation that names the buyer endpoint it
// will call. Screens depend on the interface through the providers in
// `commerce_providers.dart`, so wiring a domain means switching its provider
// from Mock to Live.

import '../../models/catalog_models.dart';
import '../../models/commerce_models.dart';

/// A request the server would refuse (wrong code, invalid coupon, closed
/// area). [message] is shopper-facing MSA.
class DomainRejection implements Exception {
  const DomainRejection(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Thrown by Live repositories whose endpoint is not wired yet.
class NotWiredException implements Exception {
  const NotWiredException(this.endpoint);

  final String endpoint;

  @override
  String toString() => 'Not wired: $endpoint';
}

/// Lines and coupons as the cart holds them.
class CartSnapshot {
  const CartSnapshot({
    this.lines = const [],
    this.coupons = const [],
    this.groups = const [],
    this.publicId,
    this.recreated = false,
  });

  final List<CartLine> lines;
  final List<AppliedCoupon> coupons;

  /// Server `store_groups` with real per-store fees; empty for the device
  /// cart (fees computed from the fixture).
  final List<CartStoreGroup> groups;

  /// The server cart id (null for the device cart).
  final String? publicId;

  /// The cart id had expired and a new cart was made («حدّثنا سلتك»).
  final bool recreated;
}

/// What the PDP sends when adding to the cart.
class CartLineDraft {
  const CartLineDraft({
    required this.product,
    required this.quantity,
    this.optionId,
    this.optionLabel,
    this.storeId,
  });

  final ProductCardModel product;
  final int quantity;
  final int? optionId;
  final String? optionLabel;
  final int? storeId;
}

/// `/carts` and `/carts/{public_id}/*`.
abstract interface class CartRepository {
  bool get isSample;
  int get deliveryFeePerStoreSyp;

  /// The server cart id once opened (null for the device cart).
  String? get publicId;
  Future<CartSnapshot> load();
  Future<CartSnapshot> addLine(CartLineDraft draft);
  Future<CartSnapshot> updateQuantity(int lineId, int quantity);
  Future<CartSnapshot> removeLine(int lineId);
  Future<CartSnapshot> applyCoupon(String code);
  Future<CartSnapshot> removeCoupon(String code);
  Future<CartSnapshot> clear();
}

/// Buyer auth and account: `/auth/*`, `/me`, `/me/credentials`,
/// `/me/sessions`, `/me/phone-change/*`, `/me/data-requests`,
/// `/referrals/me`.
///
/// Phones are E.164 (`+9639XXXXXXXX`). Failures are `ApiException`s (422
/// `fieldErrors`, 429 `retryAfter`, 401) or, in the sample, [DomainRejection].
abstract interface class AuthRepository {
  bool get isSample;

  /// `POST /auth/otp {phone, purpose}` → 202 `{expires_in}`. [purpose] is
  /// `login` or `checkout` (guest checkout, Decision 1).
  Future<OtpChallenge> requestOtp(String phone, {String purpose = 'login'});

  /// `POST /auth/otp/verify {phone, code, purpose, referral_code?}`.
  Future<BuyerSession> verifyOtp(
    String phone,
    String code, {
    String? referralCode,
    String purpose = 'login',
  });

  /// `POST /auth/login {phone, password}`.
  Future<BuyerSession> loginWithPassword(String phone, String password);

  /// `GET /me` with the Bearer token.
  Future<BuyerUser> me();

  /// `PATCH /me {name}`.
  Future<BuyerUser> updateName(String name);

  /// `POST /auth/logout` → 204 (deletes the current token only).
  Future<void> logout();

  /// `POST /auth/social/{provider} {id_token}`; same answer as verify
  /// (`user.phone` may be null). Only `google` is used by the app.
  Future<BuyerSession> socialLogin(String provider, String idToken);

  /// `PATCH /me/credentials {email?, password?}` (password 8–128; the server
  /// asks for no current password). Returns the `GET /me` object.
  Future<BuyerUser> updateCredentials({String? email, String? password});

  /// `GET /me/sessions`.
  Future<List<BuyerSessionInfo>> sessions();

  /// `DELETE /me/sessions/{tokenId}` → 204.
  Future<void> revokeSession(int tokenId);

  /// `POST /me/phone-change/request-old` → 202 `{expires_in}` (code to the
  /// current phone, purpose `phone_change_old`).
  Future<OtpChallenge> requestPhoneChangeOld(String currentPhone);

  /// `POST /me/phone-change/request-new {phone}` → 202 `{expires_in}`.
  Future<OtpChallenge> requestPhoneChangeNew(String newPhone);

  /// `POST /me/phone-change/complete {new_phone, old_code, new_code}` →
  /// `{phone}`.
  Future<String> completePhoneChange(
    String newPhone,
    String oldCode,
    String newCode,
  );

  /// `GET /referrals/me`.
  Future<ReferralInfo> referral();

  /// Whether the server takes an account-deletion request. When false the
  /// app shows «غير مدعوم».
  bool get supportsAccountDeletion;

  /// `POST /me/data-requests {type: deletion}` → 202. The server marks the
  /// buyer `deletion_scheduled` (financial records are kept).
  Future<void> requestAccountDeletion();
}

/// `/addresses`, `/neighborhoods`.
abstract interface class AddressRepository {
  bool get isSample;
  Future<List<BuyerAddress>> list();
  Future<List<Neighborhood>> neighborhoods({int cityId = 1});
  Future<List<BuyerAddress>> save(BuyerAddress address);
  Future<List<BuyerAddress>> delete(int id);
  Future<List<BuyerAddress>> setDefault(int id);
}

/// What the checkout screen collects.
class CheckoutDraft {
  const CheckoutDraft({
    required this.method,
    required this.paymentMethod,
    this.addressId,
    this.pickupPointId,
    this.slotId,
    this.notes,
  });

  final DeliveryMethod method;
  final String paymentMethod;
  final int? addressId;
  final int? pickupPointId;
  final String? slotId;
  final String? notes;
}

/// `/payment-guide`, `/delivery/slots`, `/pickup-points`, `/checkouts`.
abstract interface class CheckoutRepository {
  bool get isSample;
  Future<List<PaymentMethodGuide>> paymentGuide();
  Future<List<DeliverySlot>> deliverySlots({int? neighborhoodId});
  Future<List<PickupPoint>> pickupPoints({int cityId = 1});
  Map<String, String> get receivingAccounts;

  /// The sample builds a labelled preview from the cart; nothing reaches a
  /// store. Live builds never call it.
  Future<CheckoutResult> previewCheckout(CheckoutDraft draft, CartSummary cart);

  /// `POST /checkouts` + `Idempotency-Key`. Auth required.
  Future<CheckoutResult> placeOrder({
    required String cartPublicId,
    required int addressId,
    required DeliveryMethod method,
    required String idempotencyKey,
    int? deliverySlotId,
    int? pickupPointId,
  });

  /// `POST /checkouts/{public_id}/payment` + its own `Idempotency-Key`.
  /// COD has no reference; wallets need one (entered on the success page).
  Future<void> pay({
    required String checkoutPublicId,
    required String method,
    required int amountSyp,
    required String idempotencyKey,
    String? reference,
    String? payerAccount,
    String? reportedPaidAt,
  });
}

/// `/orders`, `/orders/{public_id}`, `/orders/{public_id}/reorder`.
abstract interface class OrderRepository {
  bool get isSample;
  Future<List<OrderListItem>> list();
  Future<OrderDetail?> detail(String publicId);
}

/// `/notifications`, `/me/notification-preferences`.
abstract interface class NotificationRepository {
  bool get isSample;
  Future<List<AppNotification>> list();
  Future<List<AppNotification>> markRead(int id);
  Future<List<AppNotification>> markAllRead();
  Future<NotificationPreferences> preferences();
  Future<NotificationPreferences> updatePreferences(
    NotificationPreferences next,
  );
}

/// Reviews, help center, and support tickets.
abstract interface class EngagementRepository {
  bool get isSample;
  Future<List<Review>> productReviews(int productId);
  Future<List<Review>> storeReviews(String slug);
  Future<List<HelpArticle>> helpArticles();
  Future<List<SupportTicket>> tickets();
  String get supportPhone;
  String get supportWhatsapp;
}
