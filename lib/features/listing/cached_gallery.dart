import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/favorites/favorites_controller.dart';
import '../../data/models/catalog_models.dart';
import '../../data/repositories/providers.dart';
import '../../data/repositories/repo_result.dart';
import '../search/browsing_history.dart';

/// Photos of product [id] that are already on the device, for the in-card
/// gallery of large grid cards. Never starts a request; empty when nothing
/// with more than one photo is known (the card then stays static).
///
/// Looked up in order:
/// 1. Favorites (`doory.favorites.v2` → `photos`, saved from the product
///    page heart).
/// 2. Browsing history (`doory.mock.browsing-history.v2` → `photos`, saved
///    when a product page opens).
/// 3. A product detail (`GET /products/{id}`) that is loaded right now —
///    only if its provider already exists, so nothing new is fetched.
// BACKEND: MISSING `photos[]` on card payloads (GET /products, /home,
// /stores/{slug}); this local lookup stands in until the server sends them.
final cachedGalleryProvider = Provider.autoDispose.family<List<String>, int>((
  ref,
  id,
) {
  for (final entry in ref.watch(favoriteEntriesProvider)) {
    if (entry.id == id && entry.card.galleryUrls.length > 1) {
      return entry.card.galleryUrls;
    }
  }
  for (final entry in ref.watch(browsingHistoryProvider)) {
    if (entry.id == id && entry.card.galleryUrls.length > 1) {
      return entry.card.galleryUrls;
    }
  }
  final detail = productProvider(id);
  if (ref.exists(detail)) {
    final result = ref.watch(detail).valueOrNull;
    if (result is RepoOk<ProductDetailModel> &&
        result.data.photoUrls.length > 1) {
      return result.data.photoUrls;
    }
  }
  return const [];
});
