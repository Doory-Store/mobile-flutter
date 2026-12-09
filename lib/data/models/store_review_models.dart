import 'buyer_dto.dart';
import 'catalog_models.dart';

/// `BuyerStoreReview` from `GET /stores/{slug}/reviews`.
///
/// BACKEND: AVAILABLE id, rating, comment, seller_reply, created_at.
/// BACKEND: MISSING author name, product (thumb/brand/name), photos and a
/// helpful count on store reviews.
class StoreReview {
  const StoreReview({
    required this.id,
    required this.rating,
    this.comment,
    this.sellerReply,
    this.createdAt,
  });

  factory StoreReview.fromJson(Map<String, dynamic> json) {
    final rating = json['rating'];
    final parsed = rating is num ? rating.toInt() : int.tryParse('$rating');
    String? text(Object? raw) {
      if (raw is! String) return null;
      final trimmed = raw.trim();
      return trimmed.isEmpty ? null : trimmed;
    }

    final id = json['id'];
    return StoreReview(
      id: id is num ? id.toInt() : int.tryParse('$id') ?? 0,
      rating: (parsed ?? 1).clamp(1, 5),
      comment: text(json['comment']),
      sellerReply: text(json['seller_reply']),
      createdAt: DateTime.tryParse('${json['created_at'] ?? ''}'),
    );
  }

  final int id;
  final int rating;
  final String? comment;
  final String? sellerReply;
  final DateTime? createdAt;
}

class StoreReviewPage {
  const StoreReviewPage({
    required this.items,
    required this.meta,
    this.sample = false,
  });

  factory StoreReviewPage.fromJson(
    Map<String, dynamic> json, {
    required int page,
    required int perPage,
  }) {
    final rows = json['data'];
    final items = <StoreReview>[
      if (rows is List)
        for (final row in rows)
          if (row is Map) StoreReview.fromJson(Map<String, dynamic>.from(row)),
    ];
    return StoreReviewPage(
      items: items,
      meta: mapMeta(
        pageMetaFromJson(json['meta']),
        fallbackPage: page,
        fallbackPerPage: perPage,
        itemCount: items.length,
      ),
    );
  }

  final List<StoreReview> items;
  final PageInfo meta;
  final bool sample;
}
