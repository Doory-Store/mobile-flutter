import 'package:material_ui/material_ui.dart';

import '../../data/models/catalog_models.dart';
import '../../data/models/product_query.dart';
import '../../data/repositories/catalog_repository.dart';
import '../../data/repositories/repo_result.dart';
import '../../data/repositories/search_repository.dart';
import '../listing/listing_state.dart';

/// What the store's product list shows: sort, price range and an optional
/// in-store search text.
@immutable
class StoreFeedQuery {
  const StoreFeedQuery({
    this.sort = ProductSort.newest,
    this.minPrice,
    this.maxPrice,
    this.categoryId,
    this.q,
    this.features = const [],
  });

  final ProductSort sort;
  final int? minPrice;
  final int? maxPrice;

  /// A top-level category from the listing's filter (`category={id}`).
  final int? categoryId;
  final String? q;

  /// MD-64: feature (spec) picks sent as `filters.features`.
  final List<FilterFeature> features;

  bool get isSearch => q != null && q!.trim().isNotEmpty;
  bool get hasPrice => minPrice != null || maxPrice != null;
  bool get isDefault =>
      sort == ProductSort.newest &&
      !hasPrice &&
      categoryId == null &&
      features.isEmpty &&
      !isSearch;

  StoreFeedQuery copyWith({
    ProductSort? sort,
    int? minPrice,
    int? maxPrice,
    bool clearPrice = false,
    int? categoryId,
    bool clearCategory = false,
    String? q,
    bool clearSearch = false,
    List<FilterFeature>? features,
  }) {
    return StoreFeedQuery(
      sort: sort ?? this.sort,
      minPrice: clearPrice ? null : (minPrice ?? this.minPrice),
      maxPrice: clearPrice ? null : (maxPrice ?? this.maxPrice),
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      q: clearSearch ? null : (q ?? this.q),
      features: features ?? this.features,
    );
  }
}

/// A paginated list of one store's products.
///
/// BACKEND: AVAILABLE GET /products?store={id}&sort&min_price_syp
/// &max_price_syp&category&page (products only, no store view is recorded) and
/// GET /search?q&store={id}&sort&... for the in-store search. Page 1 of the
/// default list comes from GET /stores/{slug} (already loaded).
class StoreProductsFeed extends ChangeNotifier {
  StoreProductsFeed({
    required this.store,
    required this.catalog,
    required this.search,
  }) {
    _seed();
  }

  final StoreModel store;
  final CatalogRepository catalog;
  final SearchRepository search;

  StoreFeedQuery _query = const StoreFeedQuery();
  List<ProductCardModel> _items = const [];
  int _page = 1;
  int _lastPage = 1;
  int? _total;
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;
  bool _sample = false;
  int _generation = 0;
  bool _disposed = false;

  StoreFeedQuery get query => _query;
  List<ProductCardModel> get items => _items;
  int? get total => _total;
  bool get loading => _loading;
  bool get loadingMore => _loadingMore;
  String? get error => _error;
  bool get sample => _sample;
  bool get hasMore => _page < _lastPage;

  int get _perPage => store.productsMeta?.perPage ?? 20;

  void _seed() {
    _items = store.products;
    _page = store.productsMeta?.page ?? 1;
    _lastPage = store.productsMeta?.lastPage ?? 1;
    _total = store.productsMeta?.total ?? store.products.length;
    _sample = store.sample;
    _error = null;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> setQuery(StoreFeedQuery next) async {
    _query = next;
    if (next.isDefault) {
      _generation++;
      _loading = false;
      _loadingMore = false;
      _seed();
      _notify();
      return;
    }
    await _fetch(reset: true);
  }

  Future<void> loadMore() async {
    if (_loading || _loadingMore || !hasMore) return;
    await _fetch(reset: false);
  }

  Future<void> _fetch({required bool reset}) async {
    final generation = ++_generation;
    final page = reset ? 1 : _page + 1;
    if (reset) {
      _loading = true;
      _error = null;
      if (_query.isSearch || !_query.isDefault) _items = const [];
    } else {
      _loadingMore = true;
    }
    _notify();
    final result = await _load(page);
    if (_disposed || generation != _generation) return;
    _loading = false;
    _loadingMore = false;
    switch (result) {
      case RepoOk<ProductPage>(:final data):
        _apply(data, reset: reset);
      case RepoUnavailable<ProductPage>(:final sample, :final message):
        if (sample != null && reset) {
          _apply(sample, reset: true);
          _sample = true;
        } else {
          _error = message ?? '';
        }
      case RepoRejected<ProductPage>(:final message):
        _error = message;
      case RepoNotFound<ProductPage>():
        if (reset) _items = const [];
        _lastPage = _page;
    }
    _notify();
  }

  void _apply(ProductPage data, {required bool reset}) {
    _items = reset ? data.items : [..._items, ...data.items];
    _page = data.meta.page;
    _lastPage = data.meta.lastPage;
    _total = data.meta.total;
    _sample = data.sample;
    _error = null;
  }

  Future<RepoResult<ProductPage>> _load(int page) async {
    final products = ProductsQuery(
      categoryId: _query.categoryId,
      store: store.id?.toString(),
      sort: _query.sort,
      minPriceSyp: _query.minPrice,
      maxPriceSyp: _query.maxPrice,
      features: [
        for (final feature in _query.features) [feature.label, feature.value],
      ],
      page: page,
      perPage: _query.isDefault ? _perPage : 24,
      q: _query.q,
    );
    if (!_query.isSearch) return catalog.products(products);
    final result = await search.search(products);
    return switch (result) {
      RepoOk<SearchPage>(:final data) => RepoOk(
        ProductPage(items: data.items, meta: data.meta),
      ),
      RepoUnavailable<SearchPage>(:final sample, :final message) =>
        RepoUnavailable(
          sample: sample == null
              ? null
              : ProductPage(
                  items: sample.items,
                  meta: sample.meta,
                  sample: true,
                ),
          message: message,
        ),
      RepoRejected<SearchPage>(:final message) => RepoRejected(message),
      RepoNotFound<SearchPage>() => const RepoNotFound(),
    };
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
