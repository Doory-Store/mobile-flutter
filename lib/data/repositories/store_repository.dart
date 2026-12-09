import 'package:dio/dio.dart';

import '../../core/config/app_config.dart';
import '../../core/network/api_transport.dart';
import '../demo/demo_data.dart';
import '../models/buyer_dto.dart';
import '../mock/mock_fixtures.dart';
import '../models/catalog_models.dart';
import '../models/store_review_models.dart';
import 'repo_result.dart';

class StoreRepository {
  StoreRepository(this._transport, this._config);

  final ApiTransport _transport;
  final AppConfig _config;

  Future<RepoResult<StoreModel>> fetch(
    String slug, {
    CancelToken? cancelToken,
    bool allowGenericDemo = true,
  }) {
    return runRequest<StoreModel>(
      hasBaseUrl: _config.hasBaseUrl,
      demo: () {
        if (!allowGenericDemo && slug != 'furn-al-yasmin') return null;
        return DemoData.store(slug);
      },
      request: () async {
        final raw = await _transport.get(
          '/stores/$slug',
          cancelToken: cancelToken,
        );
        if (raw is! Map) throw const FormatException('store');
        final store = mapStore(
          StoreDto.fromJson(Map<String, dynamic>.from(raw)),
        );
        if (store == null) throw const FormatException('store');
        return store;
      },
    );
  }

  /// BACKEND: AVAILABLE GET /stores/{slug}/reviews (paginated, newest first;
  /// no rating filter, star counts, photos, product or helpful count).
  Future<RepoResult<StoreReviewPage>> reviews(
    String slug, {
    int page = 1,
    int perPage = 20,
    CancelToken? cancelToken,
  }) {
    return runRequest<StoreReviewPage>(
      hasBaseUrl: _config.hasBaseUrl,
      demo: () => StoreReviewPage(
        items: [
          for (final row in MockFixtures.reviews) StoreReview.fromJson(row),
        ],
        meta: PageInfo(
          page: 1,
          perPage: perPage,
          total: MockFixtures.reviews.length,
          lastPage: 1,
        ),
        sample: true,
      ),
      request: () async {
        final raw = await _transport.get(
          '/stores/$slug/reviews',
          query: {'page': page < 1 ? 1 : page, 'per_page': perPage},
          cancelToken: cancelToken,
        );
        if (raw is! Map) throw const FormatException('store reviews');
        return StoreReviewPage.fromJson(
          Map<String, dynamic>.from(raw),
          page: page,
          perPage: perPage,
        );
      },
    );
  }
}
