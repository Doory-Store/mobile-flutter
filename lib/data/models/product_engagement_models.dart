import 'buyer_dto.dart';
import 'commerce_models.dart';

/// Product reviews from `GET /products/{id}/reviews`.
///
/// BACKEND: AVAILABLE id, rating, comment, seller_reply, created_at,
/// meta.total. BACKEND: MISSING author name ([Review.authorName] falls back
/// to a generic «متسوّق»).
class ProductReviewPage {
  const ProductReviewPage({required this.items, required this.total});

  factory ProductReviewPage.fromJson(Object? raw) {
    final rows = raw is Map ? raw['data'] : null;
    final items = <Review>[
      if (rows is List)
        for (final row in rows)
          if (row is Map) Review.fromJson(Map<String, dynamic>.from(row)),
    ];
    final meta = raw is Map ? pageMetaFromJson(raw['meta']) : null;
    return ProductReviewPage(items: items, total: meta?.total ?? items.length);
  }

  final List<Review> items;
  final int total;
}

/// One question from `GET /products/{id}/questions`.
class ProductQuestion {
  const ProductQuestion({
    required this.id,
    required this.question,
    this.answer,
    this.author,
    this.createdAt,
  });

  factory ProductQuestion.fromJson(Map<String, dynamic> json) {
    String? text(Object? value) {
      if (value is! String) return null;
      final trimmed = value.trim();
      return trimmed.isEmpty ? null : trimmed;
    }

    // `answer` is the latest seller answer; `answers[]` the full thread.
    var answer = text(json['answer']);
    final answers = json['answers'];
    if (answer == null && answers is List && answers.isNotEmpty) {
      final last = answers.last;
      if (last is Map) answer = text(last['answer']);
    }
    final id = json['id'];
    return ProductQuestion(
      id: id is num ? id.toInt() : int.tryParse('$id') ?? 0,
      question: text(json['question']) ?? '',
      answer: answer,
      author: text(json['author']),
      createdAt: DateTime.tryParse('${json['created_at'] ?? ''}'),
    );
  }

  final int id;
  final String question;
  final String? answer;
  final String? author;
  final DateTime? createdAt;
}

class ProductQuestionPage {
  const ProductQuestionPage({required this.items, required this.total});

  factory ProductQuestionPage.fromJson(Object? raw) {
    final rows = raw is Map ? raw['data'] : null;
    final items = <ProductQuestion>[
      if (rows is List)
        for (final row in rows)
          if (row is Map)
            ProductQuestion.fromJson(Map<String, dynamic>.from(row)),
    ];
    final meta = raw is Map ? pageMetaFromJson(raw['meta']) : null;
    return ProductQuestionPage(
      items: [
        for (final item in items)
          if (item.question.isNotEmpty) item,
      ],
      total: meta?.total ?? items.length,
    );
  }

  final List<ProductQuestion> items;
  final int total;
}

/// Whether the signed-in buyer may review a product, and through which
/// delivered order (the create endpoint is order-based).
// BACKEND: MISSING a per-product eligibility flag (can_review / the buyer's
// delivered order holding the product / already reviewed). Until then the
// product page uses [ReviewEligibility.sample], marked «تجريبي».
class ReviewEligibility {
  const ReviewEligibility({
    required this.eligible,
    this.alreadyReviewed = false,
    this.orderPublicId,
    this.sample = false,
  });

  /// Sample: eligible, with no real order to post through.
  const ReviewEligibility.sample()
    : eligible = true,
      alreadyReviewed = false,
      orderPublicId = null,
      sample = true;

  final bool eligible;
  final bool alreadyReviewed;

  /// The delivered order holding the product (`orders/{public_id}`).
  final String? orderPublicId;
  final bool sample;

  bool get canReview => eligible && !alreadyReviewed;

  /// A real POST is possible only with a real order.
  bool get canSubmit => canReview && orderPublicId != null;
}

/// `POST /orders/{public_id}/product-reviews` body limits (OrderController
/// validation: rating 1–5 required, comment nullable string max 1000).
abstract final class ReviewLimits {
  static const minRating = 1;
  static const maxRating = 5;
  static const commentMax = 1000;
}

/// `POST /products/{id}/questions` limits (ProductQuestionController: the
/// only field is `question`, required string, max 500).
abstract final class QuestionLimits {
  static const questionMax = 500;
}

/// The 201 body of a posted question. New questions are `pending` until
/// moderated; only `published` ones appear in the public list.
class SubmittedQuestion {
  const SubmittedQuestion({required this.id, required this.status});

  factory SubmittedQuestion.fromJson(Object? raw) {
    final map = raw is Map ? raw : const {};
    final id = map['id'];
    final status = map['status'];
    return SubmittedQuestion(
      id: id is int ? id : int.tryParse('$id') ?? 0,
      status: status is String && status.isNotEmpty ? status : 'pending',
    );
  }

  final int id;
  final String status;

  bool get pending => status != 'published';
}
