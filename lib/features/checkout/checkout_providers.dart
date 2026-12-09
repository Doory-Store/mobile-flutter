import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/favorites/favorites_controller.dart';
import '../../data/models/commerce_models.dart';
import '../../data/repositories/commerce/commerce_providers.dart';
import '../../data/repositories/providers.dart';

/// Payment method chosen at checkout, read by the success page.
final lastPaymentMethodProvider = StateProvider<String?>((ref) => null);

/// `GET /delivery/slots?neighborhood_id=` (public).
// BACKEND: AVAILABLE GET /delivery/slots (id, label, available, capacity).
final checkoutSlotsProvider = FutureProvider.autoDispose
    .family<List<DeliverySlot>, int?>(
      (ref, neighborhoodId) => ref
          .watch(checkoutRepositoryProvider)
          .deliverySlots(neighborhoodId: neighborhoodId),
    );

/// `GET /pickup-points?city_id=1` (public). Empty hides the tile.
// BACKEND: AVAILABLE GET /pickup-points (one [TEST-GAP] row live now).
final checkoutPickupPointsProvider =
    FutureProvider.autoDispose<List<PickupPoint>>(
      (ref) => ref.watch(checkoutRepositoryProvider).pickupPoints(),
    );

class CmsPage {
  const CmsPage({required this.title, required this.body});

  final String title;
  final String body;
}

/// `GET /pages/{slug}` (terms, privacy). Public.
// BACKEND: AVAILABLE /pages/terms, /pages/privacy. MISSING /pages/returns.
final cmsPageProvider = FutureProvider.autoDispose.family<CmsPage, String>((
  ref,
  slug,
) async {
  if (!ref.watch(appConfigProvider).hasBaseUrl) {
    throw StateError('no API');
  }
  final raw = await ref.watch(apiTransportProvider).get('/pages/$slug');
  final body = raw is Map && raw['data'] is Map ? raw['data'] as Map : raw;
  if (body is! Map) throw const FormatException('page');
  final text = '${body['body'] ?? ''}'
      .replaceAll(RegExp(r'<br\s*/?>|</p>|</li>|</h\d>'), '\n')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
  return CmsPage(title: '${body['title'] ?? ''}', body: text);
});

/// The guest's delivery form, kept on the device so leaving checkout keeps
/// it (`doory.checkout.guest.v1`).
class GuestCheckoutDraft {
  const GuestCheckoutDraft({
    this.name = '',
    this.phone = '',
    this.neighborhoodId,
    this.landmark = '',
    this.label = '',
    this.mark = '',
  });

  static const storageKey = 'doory.checkout.guest.v1';

  final String name;
  final String phone;
  final int? neighborhoodId;
  final String landmark;
  final String label;

  /// «علامة مميزة», device only (BACKEND: MISSING, MD-25).
  final String mark;

  Map<String, Object?> toJson() => {
    'name': name,
    'phone': phone,
    'neighborhood_id': neighborhoodId,
    'landmark': landmark,
    'label': label,
    'mark': mark,
  };

  static GuestCheckoutDraft read(Ref ref) =>
      _decode(ref.read(sharedPreferencesProvider).getString(storageKey));

  static GuestCheckoutDraft _decode(String? raw) {
    try {
      final json = raw == null ? null : jsonDecode(raw);
      if (json is! Map) return const GuestCheckoutDraft();
      return GuestCheckoutDraft(
        name: '${json['name'] ?? ''}',
        phone: '${json['phone'] ?? ''}',
        neighborhoodId: json['neighborhood_id'] is int
            ? json['neighborhood_id'] as int
            : null,
        landmark: '${json['landmark'] ?? ''}',
        label: '${json['label'] ?? ''}',
        mark: '${json['mark'] ?? ''}',
      );
    } catch (_) {
      return const GuestCheckoutDraft();
    }
  }
}

final guestCheckoutDraftProvider = Provider<GuestCheckoutDraftStore>(
  GuestCheckoutDraftStore.new,
);

class GuestCheckoutDraftStore {
  GuestCheckoutDraftStore(this._ref);

  final Ref _ref;

  GuestCheckoutDraft read() => GuestCheckoutDraft.read(_ref);

  Future<void> save(GuestCheckoutDraft draft) => _ref
      .read(sharedPreferencesProvider)
      .setString(GuestCheckoutDraft.storageKey, jsonEncode(draft.toJson()));

  Future<void> clear() => _ref
      .read(sharedPreferencesProvider)
      .remove(GuestCheckoutDraft.storageKey);
}
