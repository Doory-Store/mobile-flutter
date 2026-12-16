import 'package:dio/dio.dart';

import '../../core/config/app_config.dart';
import '../../core/network/api_transport.dart';
import '../demo/demo_data.dart';
import '../models/buyer_dto.dart';
import '../models/catalog_models.dart';
import '../models/home_models.dart';
import '../models/product_query.dart';
import 'repo_result.dart';

class CatalogRepository {
  CatalogRepository(this._transport, this._config);

  final ApiTransport _transport;
  final AppConfig _config;

  Future<RepoResult<List<CategoryNode>>> categories({
    CancelToken? cancelToken,
  }) {
    return runRequest<List<CategoryNode>>(
      hasBaseUrl: _config.hasBaseUrl,
      demo: () => DemoData.categories,
      request: () async {
        final raw = await _transport.get(
          '/categories',
          cancelToken: cancelToken,
        );
        return buildCategoryTree(
          decodeCategoryList(raw),
          storageBase: storageBaseFor(_config.baseUrl),
        );
      },
    );
  }

  Future<RepoResult<ProductPage>> products(
    ProductsQuery query, {
    String? categorySlug,
    CancelToken? cancelToken,
  }) {
    final params = query.toQuery(search: false);
    if (params == null) {
      return Future.value(const RepoRejected('invalid price range'));
    }
    return runRequest<ProductPage>(
      hasBaseUrl: _config.hasBaseUrl,
      demo: () => DemoData.listingFor(categorySlug),
      request: () async {
        final raw = await _transport.get(
          '/products',
          query: params,
          cancelToken: cancelToken,
        );
        if (raw is! Map) throw const FormatException('products');
        final dto = ProductPageDto.fromJson(Map<String, dynamic>.from(raw));
        final items = mapCards(dto.data);
        return ProductPage(
          items: items,
          meta: mapMeta(
            dto.meta,
            fallbackPage: query.page,
            fallbackPerPage: query.perPage,
            itemCount: items.length,
          ),
          filterOptions: parseFilterOptions(raw['filter_options']),
        );
      },
    );
  }

  /// `GET /brands?page=&per_page=` → `{catalog_brand_filter, data[], meta}`.
  // BACKEND: AVAILABLE (live 9 Dec 2026: 11 brands).
  Future<RepoResult<BrandPage>> brands({
    int page = 1,
    int perPage = 24,
    CancelToken? cancelToken,
  }) {
    return runRequest<BrandPage>(
      hasBaseUrl: _config.hasBaseUrl,
      request: () async {
        final raw = await _transport.get(
          '/brands',
          query: {'page': page < 1 ? 1 : page, 'per_page': perPage},
          cancelToken: cancelToken,
        );
        if (raw is! Map) throw const FormatException('brands');
        final items = parseBrands(
          raw['data'],
          storageBase: storageBaseFor(_config.baseUrl),
        );
        final meta = raw['meta'];
        return BrandPage(
          items: items,
          meta: mapMeta(
            meta is Map
                ? PageMetaDto.fromJson(Map<String, dynamic>.from(meta))
                : null,
            fallbackPage: page,
            fallbackPerPage: perPage,
            itemCount: items.length,
          ),
        );
      },
    );
  }
}
