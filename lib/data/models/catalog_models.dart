import 'buyer_dto.dart';
import 'home_models.dart';

class ProductCardModel {
  const ProductCardModel({
    required this.id,
    required this.slug,
    required this.name,
    this.photoUrl,
    this.storeName,
    this.storeSlug,
    this.available = true,
    this.priceSyp,
    this.priceIsEstimate = false,
    this.canPurchase = true,
    this.averageRating,
    this.reviewsCount = 0,
    this.brandName,
    this.brandVerified = false,
    this.compareAtSyp,
    this.discountPercent,
    this.badgeLabels = const [],
    this.viewers,
    this.favoritesCount,
    this.galleryUrls = const [],
    this.sample = false,
  });

  final int id;
  final String slug;
  final String name;
  final String? photoUrl;

  /// Every photo of the product, when known. Card payloads carry only
  /// `photo`; the list is filled from the detail's `photos` (product page
  /// heart, history, Favorites rows).
  // BACKEND: MISSING `photos[]` on card payloads (GET /products, /home,
  // /stores/{slug}, /favorites); only GET /products/{id} returns `photos`.
  final List<String> galleryUrls;
  final String? storeName;
  final String? storeSlug;
  final bool available;
  final int? priceSyp;
  final bool priceIsEstimate;
  final bool canPurchase;
  final double? averageRating;
  final int reviewsCount;

  /// `brand_name` / `brand_verified` from the card payload.
  final String? brandName;
  final bool brandVerified;

  /// `compare_at_syp` / `discount_percent`: a genuine struck price, if any.
  final int? compareAtSyp;
  final int? discountPercent;

  /// `badges[].label`, for example «منتج محلي».
  final List<String> badgeLabels;

  /// `viewer_activity`: how many people looked at it recently.
  final ViewerActivity? viewers;

  /// How many buyers favourited it. Null means the server has no count
  /// (show a red sample); 0 hides the line.
  // BACKEND: MISSING `favorites_count` on GET /products, /home, /search.
  final int? favoritesCount;
  final bool sample;

  String get ref => slug.isEmpty ? '$id' : slug;

  /// Photos for an in-card gallery: the full list, else the card photo.
  List<String> get imageUrls {
    if (galleryUrls.isNotEmpty) return galleryUrls;
    final photo = photoUrl;
    return photo == null ? const [] : [photo];
  }

  /// The bold lead-in on the card: brand first, store as a fallback.
  String? get sellerLabel => brandName ?? storeName;

  /// A struck compare-at price shows only when it is real and higher.
  bool get hasDiscount {
    final price = priceSyp;
    final compare = compareAtSyp;
    return price != null &&
        compare != null &&
        compare > price &&
        (discountPercent ?? 0) > 0;
  }
}

/// Unique viewers over the last [windowHours] hours.
class ViewerActivity {
  const ViewerActivity({required this.count, required this.windowHours});

  final int count;
  final int windowHours;
}

class ProductOptionModel {
  const ProductOptionModel({
    required this.id,
    required this.label,
    required this.available,
    required this.lowStock,
    this.priceSyp,
    this.compareAtSyp,
    this.discountPercent,
  });

  final int id;
  final String label;
  final bool available;
  final bool lowStock;

  /// `options[].price_syp` / `compare_at_syp` / `discount_percent` on
  /// GET /products/{id}. BACKEND: AVAILABLE
  final int? priceSyp;
  final int? compareAtSyp;
  final int? discountPercent;
}

/// One `buyer_attributes[]` row on GET /products/{id}: «الحجم: 750 مل».
class ProductAttribute {
  const ProductAttribute({required this.label, required this.value});

  final String label;
  final String value;
}

/// `campaign_badge {title, detail, code}` on GET /products/{id}.
// BACKEND: AVAILABLE campaign_badge; MISSING its end time (`ends_at`).
class ProductCampaign {
  const ProductCampaign({required this.title, this.detail, this.code});

  final String title;
  final String? detail;
  final String? code;
}

class ProductDetailModel {
  const ProductDetailModel({
    required this.id,
    required this.slug,
    required this.name,
    this.description,
    this.storeId,
    this.storeName,
    this.storeSlug,
    this.categoryId,
    this.categoryName,
    this.categorySlug,
    this.photoUrls = const [],
    this.options = const [],
    this.priceSyp,
    this.priceIsEstimate = false,
    this.canPurchase = true,
    this.available = true,
    this.averageRating,
    this.reviewsCount = 0,
    this.viewers,
    this.shareUrl,
    this.storeFollowersCount,
    this.storeVerified,
    this.storeAverageRating,
    this.brandId,
    this.brandName,
    this.brandVerified = false,
    this.compareAtSyp,
    this.discountPercent,
    this.shareText,
    this.attributes = const [],
    this.badgeLabels = const [],
    this.campaign,
    this.sample = false,
  });

  final int id;
  final String slug;
  final String name;
  final String? description;

  /// `store.average_rating` on GET /products/{id} (out of 5).
  // BACKEND: AVAILABLE GET /products/{id} → store.average_rating
  final double? storeAverageRating;

  /// `brand_id` / `brand_name` / `brand_verified`. BACKEND: AVAILABLE
  final int? brandId;
  final String? brandName;
  final bool brandVerified;

  /// `compare_at_syp` / `discount_percent`: a genuine struck price, if any.
  final int? compareAtSyp;
  final int? discountPercent;

  /// `share.share_text`.
  final String? shareText;

  /// `buyer_attributes[]` (the «ميزات المنتج» table).
  final List<ProductAttribute> attributes;

  /// `badges[].label`, for example «منتج محلي».
  final List<String> badgeLabels;

  /// `campaign_badge`, when the product has one.
  final ProductCampaign? campaign;
  final int? storeId;
  final String? storeName;
  final String? storeSlug;

  /// `store.followers_count` on GET /products/{id}.
  // BACKEND: AVAILABLE GET /products/{id} → store.followers_count
  final int? storeFollowersCount;

  /// Verified-seller flag. Always null for now: neither GET /products/{id}
  /// nor GET /stores/{slug} returns one (only `brand_verified`).
  // BACKEND: MISSING store verified flag (e.g. store.is_verified)
  final bool? storeVerified;
  final int? categoryId;
  final String? categoryName;
  final String? categorySlug;
  final List<String> photoUrls;
  final List<ProductOptionModel> options;
  final int? priceSyp;
  final bool priceIsEstimate;
  final bool canPurchase;
  final bool available;
  final double? averageRating;
  final int reviewsCount;

  /// `viewer_activity` on GET /products/{id}.
  final ViewerActivity? viewers;
  final String? shareUrl;
  final bool sample;

  /// The bold lead-in on the title: brand first, store as a fallback.
  String? get sellerLabel => brandName ?? storeName;

  ProductCardModel toCard() {
    return ProductCardModel(
      id: id,
      slug: slug,
      name: name,
      photoUrl: photoUrls.isEmpty ? null : photoUrls.first,
      storeName: storeName,
      storeSlug: storeSlug,
      available: available,
      priceSyp: priceSyp,
      priceIsEstimate: priceIsEstimate,
      canPurchase: canPurchase,
      averageRating: averageRating,
      reviewsCount: reviewsCount,
      viewers: viewers,
      galleryUrls: photoUrls,
      sample: sample,
    );
  }
}

class CategoryNode {
  const CategoryNode({
    required this.id,
    required this.name,
    required this.slug,
    this.imageUrl,
    this.children = const [],
  });

  final int id;
  final String name;
  final String slug;
  final String? imageUrl;
  final List<CategoryNode> children;
}

class PageInfo {
  const PageInfo({
    required this.page,
    required this.perPage,
    required this.total,
    required this.lastPage,
  });

  final int page;
  final int perPage;
  final int total;
  final int lastPage;
}

class ProductPage {
  const ProductPage({
    required this.items,
    required this.meta,
    this.sample = false,
    this.filterOptions = const [],
  });

  final List<ProductCardModel> items;
  final PageInfo meta;
  final bool sample;

  /// MD-64: `filter_options` (only on requests that send `filters`).
  final List<FilterOptionGroup> filterOptions;
}

/// One server `filter_options` group (MD-64): a feature label and its
/// values, exactly as returned (never hardcoded).
// BACKEND: AVAILABLE `filter_options` on GET /products and GET /search
// when `filters` is sent (`{}` included): «available feature groups before
// feature selection and pagination».
class FilterOptionGroup {
  const FilterOptionGroup({required this.label, required this.values});

  final String label;
  final List<String> values;
}

/// `filter_options: [{label, values: [..]}]`; blank labels or values and
/// repeats are dropped, a group with no value is left out.
List<FilterOptionGroup> parseFilterOptions(Object? raw) {
  if (raw is! List) return const [];
  final out = <FilterOptionGroup>[];
  final seen = <String>{};
  for (final item in raw) {
    if (item is! Map) continue;
    final label = item['label'];
    if (label is! String || label.trim().isEmpty) continue;
    final name = label.trim();
    if (!seen.add(name)) continue;
    final values = <String>[];
    final rawValues = item['values'];
    if (rawValues is List) {
      for (final value in rawValues) {
        final text = value is String ? value.trim() : value?.toString().trim();
        if (text == null || text.isEmpty || values.contains(text)) continue;
        values.add(text);
      }
    }
    if (values.isEmpty) continue;
    out.add(FilterOptionGroup(label: name, values: values));
  }
  return out;
}

class CategoryFacet {
  const CategoryFacet({required this.id, required this.count, this.name});

  final int id;
  final int count;
  final String? name;
}

class SearchPage {
  const SearchPage({
    required this.query,
    required this.items,
    required this.meta,
    required this.degraded,
    required this.categoryFacets,
    this.sample = false,
    this.filterOptions = const [],
  });

  final String query;
  final List<ProductCardModel> items;
  final PageInfo meta;
  final bool degraded;
  final List<CategoryFacet> categoryFacets;
  final bool sample;

  /// MD-64: `filter_options` (only on requests that send `filters`).
  final List<FilterOptionGroup> filterOptions;
}

class StoreModel {
  const StoreModel({
    required this.slug,
    this.id,
    this.name,
    this.description,
    this.areaLabel,
    this.followersCount,
    this.isFollowed,
    this.averageRating,
    this.reviewsCount,
    this.products = const [],
    this.productsMeta,
    this.sample = false,
  });

  final String slug;
  final int? id;
  final String? name;
  final String? description;
  final String? areaLabel;
  final int? followersCount;
  final bool? isFollowed;
  final double? averageRating;
  final int? reviewsCount;
  final List<ProductCardModel> products;

  /// Paging of [products] (`products.meta`); null on samples.
  final PageInfo? productsMeta;
  final bool sample;
}

class HomeContent {
  const HomeContent({
    this.deliveryMessage,
    this.featured = const [],
    this.latest = const [],
    this.recentlyViewed = const [],
    this.banners = const [],
    this.brands = const [],
    this.flashSaleProducts = const [],
    this.flashSaleEndsAt,
    this.sample = false,
  });

  final String? deliveryMessage;
  final List<ProductCardModel> featured;
  final List<ProductCardModel> latest;
  final List<ProductCardModel> recentlyViewed;

  /// `banners[]` (Home promo carousel).
  final List<HomeBanner> banners;

  /// `brands[]` in the curated `brands_row` order.
  final List<BrandTile> brands;

  /// `flash_sale_products[]` and `flash_sales[0].ends_at` («عروض اليوم»).
  final List<ProductCardModel> flashSaleProducts;
  final DateTime? flashSaleEndsAt;
  final bool sample;

  HomeContent copyWith({
    List<HomeBanner>? banners,
    List<BrandTile>? brands,
    List<ProductCardModel>? flashSaleProducts,
    DateTime? flashSaleEndsAt,
  }) {
    return HomeContent(
      deliveryMessage: deliveryMessage,
      featured: featured,
      latest: latest,
      recentlyViewed: recentlyViewed,
      banners: banners ?? this.banners,
      brands: brands ?? this.brands,
      flashSaleProducts: flashSaleProducts ?? this.flashSaleProducts,
      flashSaleEndsAt: flashSaleEndsAt ?? this.flashSaleEndsAt,
      sample: sample,
    );
  }
}

class HealthReport {
  const HealthReport({
    this.status,
    this.requestId,
    this.platformVersion,
    this.checks = const {},
  });

  final String? status;
  final String? requestId;
  final String? platformVersion;
  final Map<String, String> checks;

  bool get ok => status == 'ok';
}

class ServiceStatus {
  const ServiceStatus({
    required this.maintenanceActive,
    this.maintenanceMessageAr,
    this.overall,
  });

  final bool maintenanceActive;
  final String? maintenanceMessageAr;
  final String? overall;
}

class CityModel {
  const CityModel({
    required this.id,
    required this.name,
    this.code,
    this.isActive = false,
    this.status,
    this.label,
  });

  final int id;
  final String name;
  final String? code;
  final bool isActive;
  final String? status;
  final String? label;
}

ProductCardModel? mapCard(ProductCardDto dto, {bool sample = false}) {
  final id = dto.id;
  final name = dto.name;
  if (id == null || name == null || name.isEmpty) return null;
  final slug = dto.slug;
  return ProductCardModel(
    id: id,
    slug: slug == null || slug.isEmpty ? '$id' : slug,
    name: name,
    photoUrl: dto.photo,
    storeName: dto.storeName,
    storeSlug: dto.storeSlug,
    available: dto.available ?? true,
    priceSyp: dto.priceSyp,
    priceIsEstimate: dto.priceIsEstimate ?? false,
    canPurchase: dto.canPurchase ?? true,
    averageRating: dto.averageRating,
    reviewsCount: dto.reviewsCount ?? 0,
    brandName: dto.brandName,
    brandVerified: dto.brandVerified ?? false,
    compareAtSyp: dto.compareAtSyp,
    discountPercent: dto.discountPercent,
    badgeLabels: dto.badges ?? const [],
    viewers: _mapViewers(dto.viewerActivity),
    sample: sample,
  );
}

ViewerActivity? _mapViewers(ViewerActivityDto? dto) {
  final count = dto?.count;
  final hours = dto?.windowHours;
  if (count == null || count <= 0 || hours == null || hours <= 0) return null;
  return ViewerActivity(count: count, windowHours: hours);
}

List<ProductCardModel> mapCards(
  List<ProductCardDto>? cards, {
  bool sample = false,
}) {
  return [
    for (final dto in cards ?? const <ProductCardDto>[])
      if (mapCard(dto, sample: sample) case final card?) card,
  ];
}

PageInfo mapMeta(
  PageMetaDto? meta, {
  required int fallbackPage,
  required int fallbackPerPage,
  required int itemCount,
}) {
  final page = meta?.page ?? fallbackPage;
  final perPage = meta?.perPage ?? fallbackPerPage;
  final total = meta?.total ?? itemCount;
  final last = meta?.lastPage ?? 1;
  return PageInfo(
    page: page < 1 ? 1 : page,
    perPage: perPage < 1 ? fallbackPerPage : perPage,
    total: total < 0 ? 0 : total,
    lastPage: last < 1 ? 1 : last,
  );
}

HomeContent mapHome(HomeDto dto, {bool sample = false}) {
  return HomeContent(
    deliveryMessage: dto.deliveryPromise?.messageAr,
    featured: mapCards(dto.featured, sample: sample),
    latest: mapCards(dto.latest, sample: sample),
    recentlyViewed: mapCards(
      dto.recommendations?.recentlyViewed,
      sample: sample,
    ),
    sample: sample,
  );
}

ProductDetailModel? mapDetail(
  ProductDetailDto dto, {
  bool sample = false,
  int? storeFollowersCount,
  Map<dynamic, dynamic>? raw,
}) {
  final id = dto.id;
  final name = dto.name;
  if (id == null || name == null || name.isEmpty) return null;
  final slug = dto.slug;
  final extras = raw ?? const <dynamic, dynamic>{};
  final optionPrices = _optionPricesFromRaw(extras['options']);
  final store = extras['store'];
  return ProductDetailModel(
    id: id,
    slug: slug == null || slug.isEmpty ? '$id' : slug,
    name: name,
    description: dto.description,
    storeId: dto.store?.id,
    storeName: dto.store?.name,
    storeSlug: dto.store?.slug,
    categoryId: dto.category?.id,
    categoryName: dto.category?.name,
    categorySlug: dto.category?.slug,
    photoUrls: dto.photos ?? const [],
    options: [
      for (final option in dto.options ?? const <ProductOptionDto>[])
        if (option.id != null && option.label != null)
          ProductOptionModel(
            id: option.id!,
            label: option.label!,
            available: option.available ?? true,
            lowStock: option.lowStockHint ?? false,
            priceSyp: optionPrices[option.id]?.$1,
            compareAtSyp: optionPrices[option.id]?.$2,
            discountPercent: optionPrices[option.id]?.$3,
          ),
    ],
    priceSyp: dto.priceSyp,
    priceIsEstimate: dto.priceIsEstimate ?? false,
    canPurchase: dto.canPurchase ?? true,
    available: dto.available ?? true,
    averageRating: dto.averageRating,
    reviewsCount: dto.reviewsCount ?? 0,
    viewers: _mapViewers(dto.viewerActivity),
    shareUrl: dto.share?.url,
    storeFollowersCount: storeFollowersCount,
    storeAverageRating: store is Map
        ? _rawDouble(store['average_rating'])
        : null,
    brandId: _rawInt(extras['brand_id']),
    brandName: _rawText(extras['brand_name']),
    brandVerified: extras['brand_verified'] == true,
    compareAtSyp: _rawInt(extras['compare_at_syp']),
    discountPercent: _rawInt(extras['discount_percent']),
    shareText: extras['share'] is Map
        ? _rawText((extras['share'] as Map)['share_text'])
        : null,
    attributes: _attributesFromRaw(extras['buyer_attributes']),
    badgeLabels: _badgeLabelsFromRaw(extras['badges']),
    campaign: _campaignFromRaw(extras['campaign_badge']),
    sample: sample,
  );
}

// Extra GET /products/{id} fields read from the raw body, so the freezed
// DTOs need no regeneration (same approach as [storeFollowersFromRaw]).

int? _rawInt(Object? value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}

double? _rawDouble(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

String? _rawText(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

Map<int, (int?, int?, int?)> _optionPricesFromRaw(Object? raw) {
  final prices = <int, (int?, int?, int?)>{};
  if (raw is! List) return prices;
  for (final row in raw) {
    if (row is! Map) continue;
    final id = _rawInt(row['id']);
    if (id == null) continue;
    prices[id] = (
      _rawInt(row['price_syp']),
      _rawInt(row['compare_at_syp']),
      _rawInt(row['discount_percent']),
    );
  }
  return prices;
}

List<ProductAttribute> _attributesFromRaw(Object? raw) {
  if (raw is! List) return const [];
  return [
    for (final row in raw)
      if (row is Map &&
          _rawText(row['label']) != null &&
          _rawText(row['value']) != null)
        ProductAttribute(
          label: _rawText(row['label'])!,
          value: _rawText(row['value'])!,
        ),
  ];
}

List<String> _badgeLabelsFromRaw(Object? raw) {
  if (raw is! List) return const [];
  return [
    for (final row in raw)
      if (row is Map && _rawText(row['label']) != null) _rawText(row['label'])!,
  ];
}

ProductCampaign? _campaignFromRaw(Object? raw) {
  if (raw is! Map) return null;
  final title = _rawText(raw['title']);
  if (title == null) return null;
  return ProductCampaign(
    title: title,
    detail: _rawText(raw['detail']),
    code: _rawText(raw['code']),
  );
}

/// `store.followers_count` from a raw GET /products/{id} body (not in
/// [StoreRefDto], so read here without regenerating the DTOs).
int? storeFollowersFromRaw(Map<dynamic, dynamic> raw) {
  final store = raw['store'];
  if (store is! Map) return null;
  final value = store['followers_count'];
  if (value is num) return value < 0 ? null : value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}

/// [storageBase] turns a bare storage path in `image` into a full URL
/// (full URLs are kept as they are).
// BACKEND: AVAILABLE `GET /categories` → `image` (full URL from
// `Storage::disk('public')->url(image_path)`, null when unset; live 9 Dec
// 2026: 13 of 59 set, 11 of those answer 404 so the fallback art shows).
List<CategoryNode> buildCategoryTree(
  List<CategoryDto> flat, {
  String? storageBase,
}) {
  final byId = <int, CategoryDto>{};
  for (final dto in flat) {
    final id = dto.id;
    if (id != null) byId[id] = dto;
  }

  List<CategoryNode> childrenOf(int? parentId) {
    final kids = <CategoryNode>[];
    for (final dto in flat) {
      final id = dto.id;
      final name = dto.name;
      final slug = dto.slug;
      if (id == null ||
          name == null ||
          name.isEmpty ||
          slug == null ||
          slug.isEmpty) {
        continue;
      }
      final parent = dto.parentId;
      final isRoot =
          parentId == null && (parent == null || !byId.containsKey(parent));
      final isChild = parentId != null && parent == parentId;
      if (!isRoot && !isChild) continue;
      kids.add(
        CategoryNode(
          id: id,
          name: name,
          slug: slug,
          imageUrl: storageBase == null
              ? dto.image
              : resolveStorageUrl(dto.image, storageBase: storageBase),
          children: childrenOf(id),
        ),
      );
    }
    return kids;
  }

  return childrenOf(null);
}

CategoryNode? findCategory(List<CategoryNode> nodes, String slug) {
  for (final node in nodes) {
    if (node.slug == slug) return node;
    final child = findCategory(node.children, slug);
    if (child != null) return child;
  }
  return null;
}

CategoryNode? findCategoryById(List<CategoryNode> nodes, int id) {
  for (final node in nodes) {
    if (node.id == id) return node;
    final child = findCategoryById(node.children, id);
    if (child != null) return child;
  }
  return null;
}

int? parseProductRef(String ref) {
  final match = RegExp(r'^(\d+)').firstMatch(ref.trim());
  if (match == null) return null;
  final id = int.tryParse(match.group(1)!);
  if (id == null || id <= 0) return null;
  return id;
}

StoreModel? mapStore(StoreDto dto, {bool sample = false}) {
  final slug = dto.slug;
  if (slug == null || slug.isEmpty) return null;
  final page = dto.products;
  return StoreModel(
    slug: slug,
    id: dto.id,
    name: dto.name,
    description: dto.description,
    areaLabel: dto.areaLabel,
    followersCount: dto.followersCount,
    isFollowed: dto.isFollowed,
    averageRating: dto.averageRating,
    reviewsCount: dto.reviewsCount,
    products: mapCards(page?.data, sample: sample),
    productsMeta: page?.meta == null
        ? null
        : mapMeta(
            page!.meta,
            fallbackPage: 1,
            fallbackPerPage: 20,
            itemCount: page.data?.length ?? 0,
          ),
    sample: sample,
  );
}

HealthReport mapHealth(HealthDto dto) {
  return HealthReport(
    status: dto.status,
    requestId: dto.requestId,
    platformVersion: dto.platform?.version,
    checks: dto.checks ?? const {},
  );
}

ServiceStatus mapStatus(MetaStatusDto dto) {
  return ServiceStatus(
    maintenanceActive: dto.maintenanceActive ?? false,
    maintenanceMessageAr: dto.maintenance?.message?.ar,
    overall: dto.overall,
  );
}

CityModel? mapCity(CityDto dto) {
  final id = dto.id;
  final name = dto.name;
  if (id == null || name == null || name.isEmpty) return null;
  return CityModel(
    id: id,
    name: name,
    code: dto.code,
    isActive: dto.isActive ?? false,
    status: dto.status,
    label: dto.label,
  );
}
