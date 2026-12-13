import 'dart:async';

import 'package:dio/dio.dart';

import '../../core/config/app_config.dart';
import '../../core/l10n/pdp_strings.dart';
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

  /// Reports product [id] to moderation (the reason is free text on the
  /// backend, max 120). Always completes, within [ReportLimits.timeout], with
  /// a [ReportOutcome]; it never throws (MD-44).
  // BACKEND: AVAILABLE POST /abuse-reports (auth:sanctum, Bearer token, no
  // CSRF) body {subject_type: "product", subject_id: <numeric product id>,
  // reason ≤120, details? ≤2000}; 201 {id, status: "pending", subject_type,
  // subject_id}; 422 when the product does not exist.
  Future<ReportOutcome> reportProduct(
    int id, {
    required String reason,
    String? details,
  }) async {
    if (!_config.hasBaseUrl) {
      return const ReportFailed(PdpStrings.reportNetwork);
    }
    final text = details?.trim();
    try {
      await _writes
          .post(
            '/abuse-reports',
            data: {
              'subject_type': 'product',
              'subject_id': id,
              'reason': reason.trim(),
              if (text != null && text.isNotEmpty) 'details': text,
            },
          )
          .timeout(ReportLimits.timeout);
      return const ReportSent();
    } on TimeoutException {
      return const ReportFailed(PdpStrings.reportTimeout);
    } on ApiCancelled {
      return const ReportFailed(PdpStrings.reportNetwork);
    } on ApiException catch (error) {
      return reportOutcomeFor(error);
    } catch (_) {
      return const ReportFailed(PdpStrings.reportFailed);
    }
  }

  /// Maps a failed report onto what the sheet shows.
  static ReportOutcome reportOutcomeFor(ApiException error) {
    final server = error.message.trim();
    switch (error.kind) {
      case ApiFailureKind.unauthorized:
        return const ReportNeedsLogin();
      case ApiFailureKind.validation:
        if (error.fieldErrors.isNotEmpty) {
          return ReportFailed(error.fieldErrors.values.first);
        }
        return ReportFailed(server.isEmpty ? PdpStrings.reportInvalid : server);
      case ApiFailureKind.forbidden:
        return const ReportFailed(PdpStrings.reportForbidden);
      case ApiFailureKind.notFound:
        return const ReportFailed(PdpStrings.reportNotFound);
      case ApiFailureKind.rateLimited:
        return const ReportFailed(PdpStrings.reportTooMany);
      case ApiFailureKind.network:
        return const ReportFailed(PdpStrings.reportNetwork);
      case ApiFailureKind.server:
        return const ReportFailed(PdpStrings.reportServer);
      case ApiFailureKind.unknown:
        if (error.statusCode == 419) {
          return const ReportFailed(PdpStrings.reportSessionExpired);
        }
        return const ReportFailed(PdpStrings.reportFailed);
    }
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
