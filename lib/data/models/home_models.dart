import '../../core/network/json_coercion.dart';
import 'buyer_dto.dart';
import 'catalog_models.dart';

/// One `GET /home` → `banners[]` item (same shape as
/// `GET /banners?placement=home_hero` → `items[]`).
class HomeBanner {
  const HomeBanner({
    required this.id,
    required this.imageUrl,
    this.title,
    this.linkUrl,
  });

  final int id;
  final String imageUrl;
  final String? title;
  final String? linkUrl;
}

/// One brand from `GET /home` → `brands[]` or `GET /brands` → `data[]`.
class BrandTile {
  const BrandTile({
    required this.id,
    required this.name,
    this.slug,
    this.logoUrl,
    this.productCount = 0,
  });

  final int id;
  final String name;
  final String? slug;
  final String? logoUrl;
  final int productCount;
}

class BrandPage {
  const BrandPage({required this.items, required this.meta});

  final List<BrandTile> items;
  final PageInfo meta;
}

/// `image_path` is a storage path on the server; a full URL is kept as is.
// BACKEND: MISSING a full image URL on banners (only `image_path`); the
// `/storage/` prefix is an assumption until the first real banner exists.
String? resolveStorageUrl(String? path, {required String storageBase}) {
  final value = path?.trim();
  if (value == null || value.isEmpty) return null;
  if (value.startsWith('http://') || value.startsWith('https://')) {
    return value;
  }
  var clean = value.startsWith('/') ? value.substring(1) : value;
  // `storage/x.webp` is already relative to the site root.
  if (clean.startsWith('storage/')) clean = clean.substring(8);
  final base = storageBase.endsWith('/') ? storageBase : '$storageBase/';
  return '$base$clean';
}

/// `https://host/api/v1` → `https://host/storage/`.
String storageBaseFor(String apiBaseUrl) {
  final uri = Uri.tryParse(apiBaseUrl);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
    return 'https://api.dooryy.elogyc.com/storage/';
  }
  return '${uri.origin}/storage/';
}

List<HomeBanner> parseBanners(Object? raw, {required String storageBase}) {
  if (raw is! List) return const [];
  final out = <HomeBanner>[];
  for (final item in raw) {
    if (item is! Map) continue;
    final id = intOrNull(item['id']);
    final url = resolveStorageUrl(
      stringOrNull(item['image_url']) ?? stringOrNull(item['image_path']),
      storageBase: storageBase,
    );
    if (id == null || url == null) continue;
    out.add(
      HomeBanner(
        id: id,
        imageUrl: url,
        title: stringOrNull(item['title']),
        linkUrl: stringOrNull(item['link_url']),
      ),
    );
  }
  return out;
}

/// [storageBase] turns a bare storage path in `logo_url` into a full URL.
// BACKEND: AVAILABLE `logo_url` on `GET /brands` → `data[]` and `GET /home`
// → `brands[]` (full URL, null when unset; live 9 Dec 2026: 10 of 11 set,
// all answer 404 so the name tile shows).
BrandTile? parseBrand(Object? item, {String? storageBase}) {
  if (item is! Map) return null;
  final id = intOrNull(item['id']);
  final name = stringOrNull(item['name']);
  if (id == null || name == null || name.trim().isEmpty) return null;
  return BrandTile(
    id: id,
    name: name.trim(),
    slug: stringOrNull(item['slug']),
    logoUrl: storageBase == null
        ? stringOrNull(item['logo_url'])
        : resolveStorageUrl(
            stringOrNull(item['logo_url']),
            storageBase: storageBase,
          ),
    productCount: intOrNull(item['product_count']) ?? 0,
  );
}

/// Brands in the curated `cms_sections[key=brands_row].payload.brand_ids`
/// order first, then the rest in API order.
List<BrandTile> parseBrands(
  Object? raw, {
  List<int> order = const [],
  String? storageBase,
}) {
  if (raw is! List) return const [];
  final brands = [
    for (final item in raw)
      if (parseBrand(item, storageBase: storageBase) case final brand?) brand,
  ];
  if (order.isEmpty) return brands;
  final byId = {for (final brand in brands) brand.id: brand};
  final out = <BrandTile>[];
  for (final id in order) {
    final brand = byId.remove(id);
    if (brand != null) out.add(brand);
  }
  for (final brand in brands) {
    if (byId.containsKey(brand.id)) out.add(brand);
  }
  return out;
}

List<int> brandsRowOrder(Object? cmsSections) {
  if (cmsSections is! List) return const [];
  for (final section in cmsSections) {
    if (section is! Map || section['key'] != 'brands_row') continue;
    final payload = section['payload'];
    if (payload is! Map) return const [];
    final ids = payload['brand_ids'];
    if (ids is! List) return const [];
    return [
      for (final id in ids)
        if (intOrNull(id) case final value?) value,
    ];
  }
  return const [];
}

/// `flash_sales[0].ends_at`, local time.
DateTime? firstFlashSaleEnd(Object? flashSales) {
  if (flashSales is! List || flashSales.isEmpty) return null;
  final first = flashSales.first;
  if (first is! Map) return null;
  final raw = stringOrNull(first['ends_at']);
  if (raw == null) return null;
  return DateTime.tryParse(raw)?.toLocal();
}

/// Adds the parts of `GET /home` the freezed [HomeDto] does not parse.
HomeContent withHomeExtras(
  HomeContent base,
  Map<String, dynamic> raw, {
  required String storageBase,
}) {
  return base.copyWith(
    // BACKEND: AVAILABLE `banners[]` (empty on live, 9 Dec 2026).
    banners: parseBanners(raw['banners'], storageBase: storageBase),
    // BACKEND: AVAILABLE `brands[]` + `cms_sections[brands_row]` order.
    brands: parseBrands(
      raw['brands'],
      order: brandsRowOrder(raw['cms_sections']),
      storageBase: storageBase,
    ),
    // BACKEND: AVAILABLE key `flash_sale_products[]` (empty on live; the
    // item shape is unverified, product cards are assumed).
    flashSaleProducts: mapCards(cardsFromJson(raw['flash_sale_products'])),
    flashSaleEndsAt: firstFlashSaleEnd(raw['flash_sales']),
  );
}
