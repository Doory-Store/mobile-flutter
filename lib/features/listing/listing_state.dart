import '../../data/models/catalog_models.dart';
import '../../data/models/product_query.dart';

enum ListingFailure { none, unavailable, rejected, notFound }

/// One picked brand of the «الماركة» filter (MD-64): [slug] is sent in
/// `filters.brands`; [name] is only the summary under the filter row.
class FilterBrand {
  const FilterBrand({required this.slug, required this.name});

  final String slug;
  final String name;

  @override
  bool operator ==(Object other) => other is FilterBrand && other.slug == slug;

  @override
  int get hashCode => slug.hashCode;
}

/// One picked feature (spec) value of a server `filter_options` group
/// (MD-64): sent as the pair `[label, value]` in `filters.features`.
class FilterFeature {
  const FilterFeature(this.label, this.value);

  final String label;
  final String value;

  @override
  bool operator ==(Object other) =>
      other is FilterFeature && other.label == label && other.value == value;

  @override
  int get hashCode => Object.hash(label, value);
}

/// Draft / applied listing filters. MD-64: [brands] (multi-select, up to
/// 20) and [features] (multi-select, up to 24 pairs) are sent together as
/// `filters={"brands":[slug,...],"features":[[label,value],...]}`.
class ListingFilters {
  const ListingFilters({
    this.categoryId,
    this.minPrice,
    this.maxPrice,
    this.brands = const [],
    this.features = const [],
  });

  static const empty = ListingFilters();

  /// The category id `GET /products` is sent (`category=`). Null = the page's
  /// own category.
  final int? categoryId;
  final int? minPrice;
  final int? maxPrice;
  final List<FilterBrand> brands;
  final List<FilterFeature> features;

  bool get hasPrice => minPrice != null || maxPrice != null;

  /// The ticked values of one feature label.
  List<String> featureValues(String label) => [
    for (final feature in features)
      if (feature.label == label) feature.value,
  ];

  /// The pairs for `filters.features`.
  List<List<String>> get featurePairs => [
    for (final feature in features) [feature.label, feature.value],
  ];

  bool get hasBrands => brands.isNotEmpty;

  /// The slugs for `filters.brands`.
  List<String> get brandSlugs => [for (final brand in brands) brand.slug];

  /// «الشام، نور» under the «الماركة» row (null with no brand).
  String? get brandSummary =>
      brands.isEmpty ? null : brands.map((brand) => brand.name).join('، ');

  int activeCount({int? rootCategoryId}) {
    var n = 0;
    if (hasPrice) n++;
    if (categoryId != null && categoryId != rootCategoryId) n++;
    // The brand group counts once, however many brands are ticked.
    if (brands.isNotEmpty) n++;
    // Each feature label with a ticked value counts once.
    n += {for (final feature in features) feature.label}.length;
    return n;
  }

  ListingFilters copyWith({
    int? categoryId,
    int? minPrice,
    int? maxPrice,
    List<FilterBrand>? brands,
    List<FilterFeature>? features,
    bool clearCategory = false,
    bool clearPrice = false,
    bool clearBrand = false,
    bool clearFeatures = false,
  }) {
    return ListingFilters(
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      minPrice: clearPrice ? null : (minPrice ?? this.minPrice),
      maxPrice: clearPrice ? null : (maxPrice ?? this.maxPrice),
      brands: clearBrand ? const [] : (brands ?? this.brands),
      features: clearFeatures ? const [] : (features ?? this.features),
    );
  }
}

class ListingState {
  const ListingState({
    required this.slug,
    this.categoryName,
    this.children = const [],
    this.items = const [],
    this.page = 1,
    this.lastPage = 1,
    this.total = 0,
    this.loading = true,
    this.loadingMore = false,
    this.sample = false,
    this.failure = ListingFailure.none,
    this.message,
    this.sort = ProductSort.newest,
    this.minPrice,
    this.maxPrice,
    this.filters = ListingFilters.empty,
    this.rootCategoryId,
    this.priceRangeError = false,
    this.filterOptions = const [],
  });

  factory ListingState.initial(String slug) => ListingState(slug: slug);

  final String slug;
  final String? categoryName;
  final List<CategoryNode> children;
  final List<ProductCardModel> items;
  final int page;
  final int lastPage;
  final int total;
  final bool loading;
  final bool loadingMore;
  final bool sample;
  final ListingFailure failure;
  final String? message;
  final ProductSort sort;
  final int? minPrice;
  final int? maxPrice;
  final ListingFilters filters;
  final int? rootCategoryId;
  final bool priceRangeError;

  /// MD-64: the server's `filter_options` for this listing (feature groups
  /// before feature selection), from the first page.
  final List<FilterOptionGroup> filterOptions;

  int get activeFilterCount =>
      filters.activeCount(rootCategoryId: rootCategoryId);

  bool get hasActiveFilters => activeFilterCount > 0;

  bool get isEmptyResult =>
      !loading && failure == ListingFailure.none && items.isEmpty;

  ListingState copyWith({
    String? categoryName,
    List<CategoryNode>? children,
    List<ProductCardModel>? items,
    int? page,
    int? lastPage,
    int? total,
    bool? loading,
    bool? loadingMore,
    bool? sample,
    ListingFailure? failure,
    String? message,
    bool clearMessage = false,
    ProductSort? sort,
    int? minPrice,
    int? maxPrice,
    bool updatePrices = false,
    ListingFilters? filters,
    int? rootCategoryId,
    bool? priceRangeError,
    List<FilterOptionGroup>? filterOptions,
  }) {
    return ListingState(
      slug: slug,
      categoryName: categoryName ?? this.categoryName,
      children: children ?? this.children,
      items: items ?? this.items,
      page: page ?? this.page,
      lastPage: lastPage ?? this.lastPage,
      total: total ?? this.total,
      loading: loading ?? this.loading,
      loadingMore: loadingMore ?? this.loadingMore,
      sample: sample ?? this.sample,
      failure: failure ?? this.failure,
      message: clearMessage ? message : (message ?? this.message),
      sort: sort ?? this.sort,
      minPrice: updatePrices ? minPrice : (minPrice ?? this.minPrice),
      maxPrice: updatePrices ? maxPrice : (maxPrice ?? this.maxPrice),
      filters: filters ?? this.filters,
      rootCategoryId: rootCategoryId ?? this.rootCategoryId,
      priceRangeError: priceRangeError ?? this.priceRangeError,
      filterOptions: filterOptions ?? this.filterOptions,
    );
  }
}

class SearchState {
  const SearchState({
    required this.query,
    this.items = const [],
    this.facets = const [],
    this.page = 1,
    this.lastPage = 1,
    this.total = 0,
    this.loading = false,
    this.loadingMore = false,
    this.sample = false,
    this.degraded = false,
    this.failure = ListingFailure.none,
    this.message,
    this.sort = ProductSort.newest,
    this.minPrice,
    this.maxPrice,
    this.categoryId,
    this.brands = const [],
    this.features = const [],
    this.filterOptions = const [],
    this.priceRangeError = false,
  });

  factory SearchState.idle() => const SearchState(query: '');

  factory SearchState.loading(String query) =>
      SearchState(query: query, loading: true);

  final String query;
  final List<ProductCardModel> items;
  final List<CategoryFacet> facets;
  final int page;
  final int lastPage;
  final int total;
  final bool loading;
  final bool loadingMore;
  final bool sample;
  final bool degraded;
  final ListingFailure failure;
  final String? message;
  final ProductSort sort;
  final int? minPrice;
  final int? maxPrice;
  final int? categoryId;

  /// MD-64: `GET /search?filters={"brands":[...]}` (was one `brand` id).
  final List<FilterBrand> brands;

  /// MD-64: `filters.features` pairs and the server's `filter_options`.
  final List<FilterFeature> features;
  final List<FilterOptionGroup> filterOptions;
  final bool priceRangeError;

  /// The filter screen's view of the applied filters (price, one category,
  /// brand).
  ListingFilters get filters => ListingFilters(
    categoryId: categoryId,
    minPrice: minPrice,
    maxPrice: maxPrice,
    brands: brands,
    features: features,
  );

  bool get isEmptyQuery => query.trim().isEmpty;

  bool get isEmptyResult =>
      !isEmptyQuery &&
      !loading &&
      failure == ListingFailure.none &&
      items.isEmpty;

  SearchState copyWith({
    List<ProductCardModel>? items,
    List<CategoryFacet>? facets,
    int? page,
    int? lastPage,
    int? total,
    bool? loading,
    bool? loadingMore,
    bool? sample,
    bool? degraded,
    ListingFailure? failure,
    String? message,
    bool clearMessage = false,
    ProductSort? sort,
    int? minPrice,
    int? maxPrice,
    bool updatePrices = false,
    int? categoryId,
    bool updateCategory = false,
    List<FilterBrand>? brands,
    bool updateBrand = false,
    List<FilterFeature>? features,
    List<FilterOptionGroup>? filterOptions,
    bool? priceRangeError,
  }) {
    return SearchState(
      query: query,
      items: items ?? this.items,
      facets: facets ?? this.facets,
      page: page ?? this.page,
      lastPage: lastPage ?? this.lastPage,
      total: total ?? this.total,
      loading: loading ?? this.loading,
      loadingMore: loadingMore ?? this.loadingMore,
      sample: sample ?? this.sample,
      degraded: degraded ?? this.degraded,
      failure: failure ?? this.failure,
      message: clearMessage ? message : (message ?? this.message),
      sort: sort ?? this.sort,
      minPrice: updatePrices ? minPrice : (minPrice ?? this.minPrice),
      maxPrice: updatePrices ? maxPrice : (maxPrice ?? this.maxPrice),
      categoryId: updateCategory ? categoryId : (categoryId ?? this.categoryId),
      brands: updateBrand ? (brands ?? const []) : (brands ?? this.brands),
      features: features ?? this.features,
      filterOptions: filterOptions ?? this.filterOptions,
      priceRangeError: priceRangeError ?? this.priceRangeError,
    );
  }
}
