import 'package:dio/dio.dart';

import '../../core/config/app_config.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/api_transport.dart';
import '../models/buyer_dto.dart';
import '../models/catalog_models.dart';
import '../models/product_engagement_models.dart';
import 'repo_result.dart';

/// Product page extras: reviews, questions and the buyer payment methods
/// (public GETs, no token needed), plus the buyer's own review (MD-35),
/// sent through the allow-listed [AuthWriteTransport].
class ProductEngagementRepository {
  ProductEngagementRepository(this._transport, this._config, this._writes);

  final ApiTransport _transport;
  final AppConfig _config;
  final AuthWriteTransport _writes;

  /// Enough for the whole list in the reviews sheet on today's catalogue.
  static const pageSize = 50;

  // BACKEND: AVAILABLE GET /products/{id}/reviews?per_page=
  Future<RepoResult<ProductReviewPage>> reviews(
    int id, {
    CancelToken? cancelToken,
  }) {
    return runRequest<ProductReviewPage>(
      hasBaseUrl: _config.hasBaseUrl,
      request: () async {
        final raw = await _transport.get(
          '/products/$id/reviews',
          query: const {'per_page': pageSize},
          cancelToken: cancelToken,
        );
        if (raw is! Map) throw const FormatException('reviews');
        return ProductReviewPage.fromJson(raw);
      },
    );
  }

  // BACKEND: AVAILABLE GET /products/{id}/questions?per_page=
  Future<RepoResult<ProductQuestionPage>> questions(
    int id, {
    CancelToken? cancelToken,
  }) {
    return runRequest<ProductQuestionPage>(
      hasBaseUrl: _config.hasBaseUrl,
      request: () async {
        final raw = await _transport.get(
          '/products/$id/questions',
          query: const {'per_page': pageSize},
          cancelToken: cancelToken,
        );
        if (raw is! Map) throw const FormatException('questions');
        return ProductQuestionPage.fromJson(raw);
      },
    );
  }

  /// `similar[]` product cards from the product's recommendations.
  // BACKEND: AVAILABLE GET /products/{id}/recommendations → similar
  Future<RepoResult<List<ProductCardModel>>> similar(
    int id, {
    CancelToken? cancelToken,
  }) {
    return runRequest<List<ProductCardModel>>(
      hasBaseUrl: _config.hasBaseUrl,
      request: () async {
        final raw = await _transport.get(
          '/products/$id/recommendations',
          cancelToken: cancelToken,
        );
        if (raw is! Map) throw const FormatException('recommendations');
        return [
          for (final card in mapCards(cardsFromJson(raw['similar'])))
            if (card.id != id) card,
        ];
      },
    );
  }

  /// `methods[].label_ar` from the platform payment guide.
  // BACKEND: AVAILABLE GET /payment-guide (platform-wide, not per product)
  Future<RepoResult<List<String>>> paymentMethods({CancelToken? cancelToken}) {
    return runRequest<List<String>>(
      hasBaseUrl: _config.hasBaseUrl,
      request: () async {
        final raw = await _transport.get(
          '/payment-guide',
          cancelToken: cancelToken,
        );
        final methods = raw is Map ? raw['methods'] : raw;
        if (methods is! List) throw const FormatException('payment-guide');
        return [
          for (final item in methods)
            if (item is Map &&
                item['label_ar'] is String &&
                (item['label_ar'] as String).trim().isNotEmpty)
              (item['label_ar'] as String).trim(),
        ];
      },
    );
  }

  /// Whether the signed-in buyer may review product [id].
  // BACKEND: MISSING (no can_review / purchased flag on GET /products/{id},
  // no reviewable endpoint, reviews carry no author id). Sample until then.
  Future<RepoResult<ReviewEligibility>> reviewEligibility(int id) async =>
      const RepoOk(ReviewEligibility.sample());

  /// Posts the buyer's review of [productId] through its delivered order.
  // BACKEND: AVAILABLE POST /orders/{public_id}/product-reviews (auth:sanctum)
  // body {product_id, rating 1–5, comment ≤1000 nullable}; 422 when the
  // order is not delivered or does not hold the product.
  Future<RepoResult<void>> submitReview({
    required String orderPublicId,
    required int productId,
    required int rating,
    String? comment,
  }) {
    final text = comment?.trim();
    return runRequest<void>(
      hasBaseUrl: _config.hasBaseUrl,
      request: () => _write(
        () => _writes.post(
          '/orders/$orderPublicId/product-reviews',
          data: {
            'product_id': productId,
            'rating': rating,
            if (text != null && text.isNotEmpty) 'comment': text,
          },
        ),
      ),
    );
  }

  /// Posts the signed-in buyer's question about product [id].
  // BACKEND: AVAILABLE POST /products/{id}/questions (auth:sanctum) body
  // {question: required string, max 500}; 201 {id, status: 'pending', question};
  // 422 {errors: {question}} for empty or listing-rule text.
  Future<RepoResult<SubmittedQuestion>> submitQuestion(int id, String text) {
    return runRequest<SubmittedQuestion>(
      hasBaseUrl: _config.hasBaseUrl,
      request: () async {
        final raw = await _write(
          () => _writes.post(
            '/products/$id/questions',
            data: {'question': text.trim()},
          ),
        );
        return SubmittedQuestion.fromJson(raw);
      },
    );
  }

  /// A 422 shows its first field message (e.g. `comment`) when there is one.
  static Future<T> _write<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on ApiException catch (error) {
      if (error.kind == ApiFailureKind.validation &&
          error.fieldErrors.isNotEmpty) {
        throw ApiException(
          ApiFailureKind.validation,
          error.fieldErrors.values.first,
          statusCode: error.statusCode,
          fieldErrors: error.fieldErrors,
        );
      }
      rethrow;
    }
  }
}
