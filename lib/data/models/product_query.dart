import 'dart:convert';

enum ProductSort {
  newest,
  priceAsc,
  priceDesc;

  String get apiValue => switch (this) {
    ProductSort.newest => 'newest',
    ProductSort.priceAsc => 'price_asc',
    ProductSort.priceDesc => 'price_desc',
  };

  static ProductSort parse(String? raw) {
    switch (raw) {
      case 'price_asc':
        return ProductSort.priceAsc;
      case 'price_desc':
        return ProductSort.priceDesc;
      default:
        return ProductSort.newest;
    }
  }
}

/// Query string for `/products` and `/search`.
///
/// The live API filters `category` by numeric id. An unknown string is ignored
/// and the endpoint returns the unfiltered catalog, so callers resolve a slug
/// to an id before building this query.
class ProductsQuery {
  const ProductsQuery({
    this.categoryId,
    this.store,
    this.brandId,
    this.brandSlugs = const [],
    this.features = const [],
    this.withFilterOptions = false,
    this.sort = ProductSort.newest,
    this.minPriceSyp,
    this.maxPriceSyp,
    this.cityId,
    this.page = 1,
    this.perPage = 24,
    this.q,
  });

  final int? categoryId;
  final String? store;

  /// Brand filter. `/products` reads `brand_id` (live: `brand=` is ignored
  /// and returns the whole catalog); `/search` validates `brand` (integer).
  final int? brandId;

  /// MD-64: brand multi-select, sent on both endpoints as
  /// `filters={"brands":[slug,...]}` (JSON, ≤ 4096 bytes, ≤ 20 active slugs).
  // BACKEND: AVAILABLE `filters` on GET /products and GET /search (live
  // 15 Dec 2026: 2 slugs → the union of both brands; 21 → 422).
  final List<String> brandSlugs;

  /// MD-64: feature pairs `[label, value]` sent in `filters.features`
  /// (≤ 24): values of one label match any, distinct labels must all match.
  final List<List<String>> features;

  /// MD-64: send `filters={}` even with nothing picked, so the response
  /// carries `filter_options`.
  final bool withFilterOptions;
  final ProductSort sort;
  final int? minPriceSyp;
  final int? maxPriceSyp;
  final int? cityId;
  final int page;
  final int perPage;
  final String? q;

  bool get hasInvertedPrices =>
      minPriceSyp != null && maxPriceSyp != null && minPriceSyp! > maxPriceSyp!;

  bool get hasEmptySearch => q == null || q!.trim().isEmpty;

  /// Null means the request must not be sent (inverted prices, or search
  /// without `q`).
  Map<String, dynamic>? toQuery({required bool search}) {
    if (hasInvertedPrices) return null;
    if (search && hasEmptySearch) return null;
    final query = <String, dynamic>{
      'page': page < 1 ? 1 : page,
      'per_page': perPage < 1 ? 24 : perPage,
    };
    if (categoryId != null) query['category'] = categoryId;
    if (store != null && store!.isNotEmpty) query['store'] = store;
    if (brandId != null) query[search ? 'brand' : 'brand_id'] = brandId;
    final filters = encodeProductFilters(
      brands: brandSlugs,
      features: features,
      emptyObject: withFilterOptions,
    );
    if (filters != null) query['filters'] = filters;
    if (sort != ProductSort.newest) query['sort'] = sort.apiValue;
    if (minPriceSyp != null && minPriceSyp! >= 0) {
      query['min_price_syp'] = minPriceSyp;
    }
    if (maxPriceSyp != null && maxPriceSyp! >= 0) {
      query['max_price_syp'] = maxPriceSyp;
    }
    if (cityId != null) query['city_id'] = cityId;
    if (search) query['q'] = q!.trim();
    return query;
  }
}

/// Server caps for the `filters` param (MD-64).
const maxFilterBrands = 20;
const maxFilterFeatures = 24;
const maxFiltersBytes = 4096;

/// The `filters` JSON: `{"brands":[slug,...],"features":[[label,value],...]}`
/// (only the non-empty keys), `{}` with nothing picked when [emptyObject],
/// else null. Blank and repeated entries are dropped; at most
/// [maxFilterBrands] slugs and [maxFilterFeatures] pairs are sent, and never
/// more than [maxFiltersBytes] of UTF-8 (the last features, then the last
/// brands, give way).
String? encodeProductFilters({
  List<String> brands = const [],
  List<List<String>> features = const [],
  bool emptyObject = false,
}) {
  final slugs = <String>[];
  for (final raw in brands) {
    final slug = raw.trim();
    if (slug.isEmpty || slugs.contains(slug)) continue;
    slugs.add(slug);
    if (slugs.length == maxFilterBrands) break;
  }
  final pairs = <List<String>>[];
  final seen = <String>{};
  for (final pair in features) {
    if (pair.length != 2) continue;
    final label = pair[0].trim();
    final value = pair[1].trim();
    if (label.isEmpty || value.isEmpty || !seen.add('$label\u0000$value')) {
      continue;
    }
    pairs.add([label, value]);
    if (pairs.length == maxFilterFeatures) break;
  }
  String encode() => jsonEncode({
    if (slugs.isNotEmpty) 'brands': slugs,
    if (pairs.isNotEmpty) 'features': pairs,
  });
  while (slugs.isNotEmpty || pairs.isNotEmpty) {
    final json = encode();
    if (utf8.encode(json).length <= maxFiltersBytes) return json;
    if (pairs.isNotEmpty) {
      pairs.removeLast();
    } else {
      slugs.removeLast();
    }
  }
  return emptyObject ? '{}' : null;
}

int clampPage(int page, int lastPage) {
  final last = lastPage < 1 ? 1 : lastPage;
  if (page < 1) return 1;
  if (page > last) return last;
  return page;
}
