import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/date_format.dart';
import '../../core/l10n/doory_strings.dart';
import '../../core/l10n/store_strings.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/widgets/chrome.dart';
import '../../core/widgets/ui_kit.dart';
import '../../data/models/catalog_models.dart';
import '../../data/models/store_review_models.dart';
import '../../data/repositories/providers.dart';
import '../../data/repositories/repo_result.dart';
import 'store_home_tab.dart';
import 'store_screen.dart';

/// First page of a store's reviews.
///
/// BACKEND: AVAILABLE GET /stores/{slug}/reviews (rating, comment, seller
/// reply, date; paginated).
final storeReviewPageProvider = FutureProvider.autoDispose
    .family<RepoResult<StoreReviewPage>, String>((ref, slug) {
      final cancel = CancelToken();
      ref.onDispose(cancel.cancel);
      return ref
          .watch(storeRepositoryProvider)
          .reviews(slug, cancelToken: cancel);
    });

/// How many reviews the tab shows before «عرض الكل».
const storeReviewsPreview = 5;

/// «التعليقات» tab: rating summary, photo strip, the first reviews and
/// «عرض الكل».
class StoreReviewsTab extends ConsumerWidget {
  const StoreReviewsTab({required this.store, super.key});

  final StoreModel store;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(storeReviewPageProvider(store.slug));
    return async.when(
      loading: () => const ListSkeleton(height: 96),
      error: (error, stack) =>
          const StatusMessage(title: DooryStrings.unavailable),
      data: (result) {
        final page = _pageOf(result);
        if (page == null) {
          return StatusMessage(
            title: result is RepoRejected<StoreReviewPage>
                ? result.message
                : DooryStrings.unavailable,
            actionLabel: DooryStrings.retry,
            onAction: () => ref.invalidate(storeReviewPageProvider(store.slug)),
          );
        }
        final reviews = page.items;
        return ListView(
          key: const PageStorageKey('store-reviews'),
          padding: const EdgeInsetsDirectional.only(top: 12, bottom: 24),
          children: [
            StoreRatingSummary(
              average: store.averageRating ?? _average(reviews),
              count: store.reviewsCount ?? page.meta.total,
              sample: page.sample,
            ),
            const StorePhotoStrip(),
            if (reviews.isEmpty)
              const EmptyState(
                icon: Icons.rate_review_outlined,
                title: StoreStrings.noReviews,
              )
            else ...[
              for (final review in reviews.take(storeReviewsPreview))
                StoreReviewCard(review: review),
              Padding(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: OutlinedButton(
                  key: const ValueKey('store-reviews-all'),
                  onPressed: () => pushStoreReviews(context, store.slug),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: DooryColors.primary,
                    side: const BorderSide(color: DooryColors.primary),
                    minimumSize: const Size.fromHeight(44),
                  ),
                  child: const Text(DooryStrings.viewAll),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

StoreReviewPage? _pageOf(RepoResult<StoreReviewPage> result) {
  return switch (result) {
    RepoOk<StoreReviewPage>(:final data) => data,
    RepoUnavailable<StoreReviewPage>(:final sample) => sample,
    RepoNotFound<StoreReviewPage>() => const StoreReviewPage(
      items: [],
      meta: PageInfo(page: 1, perPage: 20, total: 0, lastPage: 1),
    ),
    RepoRejected<StoreReviewPage>() => null,
  };
}

double? _average(List<StoreReview> reviews) {
  if (reviews.isEmpty) return null;
  return reviews.fold<int>(0, (sum, r) => sum + r.rating) / reviews.length;
}

/// White card: rating + stars (start side) and ⓘ «سياسة التعليقات» (end).
///
/// BACKEND: AVAILABLE average_rating and reviews_count on GET /stores/{slug}.
class StoreRatingSummary extends StatelessWidget {
  const StoreRatingSummary({
    required this.average,
    required this.count,
    this.sample = false,
    super.key,
  });

  final double? average;
  final int count;
  final bool sample;

  @override
  Widget build(BuildContext context) {
    final value = average;
    return Container(
      key: const ValueKey('store-rating-summary'),
      margin: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 12),
      padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 8, 12),
      decoration: BoxDecoration(
        color: DooryColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: DooryColors.border),
      ),
      child: Row(
        children: [
          Text(
            value == null ? '–' : value.toStringAsFixed(1),
            style: DooryTypography.page(context),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              StarsRow(rating: (value ?? 0).round(), size: 16),
              Text(
                StoreStrings.reviewsCount(count),
                style: DooryTypography.cardMeta(context),
              ),
            ],
          ),
          if (sample) ...[const SizedBox(width: 8), const DemoLabel()],
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  showDragHandle: true,
                  builder: (context) => Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      16,
                      0,
                      16,
                      24,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          StoreStrings.reviewPolicy,
                          style: DooryTypography.section(context),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          StoreStrings.reviewPolicyBody,
                          style: DooryTypography.body(context),
                        ),
                      ],
                    ),
                  ),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: DooryColors.textSecondary,
                ),
                icon: const Icon(Icons.info_outline, size: 16),
                label: const Text(
                  StoreStrings.reviewPolicy,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// «تعليقات مع صور»: square thumbnails.
///
/// BACKEND: MISSING review photos on store reviews: grey samples, red tag.
class StorePhotoStrip extends StatelessWidget {
  const StorePhotoStrip({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('store-review-photos'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 8),
          child: Row(
            children: [
              Text(
                StoreStrings.photoReviews,
                style: DooryTypography.labelStrong(context),
              ),
              const SizedBox(width: 8),
              const Flexible(
                child: StoreMissingTag(label: StoreStrings.sampleUnsupported),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 72,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
            itemCount: 6,
            separatorBuilder: (context, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) => Container(
              width: 72,
              decoration: BoxDecoration(
                color: DooryColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: DooryColors.border),
              ),
              child: const Icon(
                Icons.photo_outlined,
                color: DooryColors.textMuted,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}

/// One review, Trendyol layout.
///
/// BACKEND: AVAILABLE rating, comment, seller reply, date. Only buyers with
/// an order can review a store, so «مشتري هذا المنتج» holds.
/// BACKEND: MISSING product thumb/brand/name, author name (masked anyway)
/// and the helpful count: red.
class StoreReviewCard extends StatelessWidget {
  const StoreReviewCard({required this.review, super.key});

  final StoreReview review;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 12),
      padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 4, 8),
      decoration: BoxDecoration(
        color: DooryColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: DooryColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: DooryColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Icon(
                  Icons.image_outlined,
                  size: 20,
                  color: DooryColors.textMuted,
                ),
              ),
              const SizedBox(width: 8),
              // BACKEND: MISSING the reviewed product (thumb, brand, name).
              const Expanded(
                child: StoreMissingTag(label: StoreStrings.productMissing),
              ),
              PopupMenuButton<int>(
                tooltip: StoreStrings.reportReview,
                icon: const Icon(Icons.more_vert, size: 20),
                onSelected: (_) => showNotWired(
                  context,
                  feature: StoreStrings.reportReviewFeature,
                ),
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: 0,
                    child: Text(StoreStrings.reportReview),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              StarsRow(rating: review.rating, size: 14),
              const SizedBox(width: 8),
              const Icon(
                Icons.verified_outlined,
                size: 14,
                color: DooryColors.success,
              ),
              const SizedBox(width: 2),
              Text(
                StoreStrings.buyer,
                style: DooryTypography.cardMeta(
                  context,
                  color: DooryColors.success,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            [
              StoreStrings.maskedName,
              if (review.createdAt != null) formatDate(review.createdAt),
            ].join(' | '),
            style: DooryTypography.cardMeta(context),
          ),
          if (review.comment != null) ...[
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: Text(
                review.comment!,
                style: DooryTypography.body(context),
              ),
            ),
          ],
          if (review.sellerReply != null) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              margin: const EdgeInsetsDirectional.only(end: 8),
              padding: const EdgeInsetsDirectional.all(8),
              decoration: BoxDecoration(
                color: DooryColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '${StoreStrings.sellerReply}: ${review.sellerReply}',
                style: DooryTypography.label(context),
              ),
            ),
          ],
          const SizedBox(height: 4),
          const Row(
            children: [
              Spacer(),
              Icon(
                Icons.thumb_up_outlined,
                size: 14,
                color: DooryColors.backendMissing,
              ),
              SizedBox(width: 4),
              StoreMissingTag(label: StoreStrings.helpfulMissing),
              SizedBox(width: 8),
            ],
          ),
        ],
      ),
    );
  }
}

/// «تعليقات المنتج»: the store's full review list with star filter chips.
///
/// BACKEND: MISSING a rating filter and per-star counts on
/// GET /stores/{slug}/reviews: the chips filter and count the reviews
/// loaded so far (all pages load as the list scrolls).
class StoreReviewsScreen extends ConsumerStatefulWidget {
  const StoreReviewsScreen({required this.slug, super.key});

  final String slug;

  @override
  ConsumerState<StoreReviewsScreen> createState() => _StoreReviewsScreenState();
}

class _StoreReviewsScreenState extends ConsumerState<StoreReviewsScreen> {
  final _cancel = CancelToken();
  final _reviews = <StoreReview>[];
  var _page = 0;
  var _lastPage = 1;
  int? _total;
  var _loading = false;
  var _sample = false;
  String? _error;
  int? _stars;

  @override
  void initState() {
    super.initState();
    _loadMore();
  }

  @override
  void dispose() {
    _cancel.cancel();
    super.dispose();
  }

  bool get _complete => _page >= _lastPage;

  Future<void> _loadMore() async {
    if (_loading || (_page > 0 && _complete)) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final result = await ref
        .read(storeRepositoryProvider)
        .reviews(widget.slug, page: _page + 1, cancelToken: _cancel);
    if (!mounted) return;
    setState(() {
      _loading = false;
      final page = _pageOf(result);
      if (page == null || (result is RepoUnavailable && page.items.isEmpty)) {
        _error = result is RepoRejected<StoreReviewPage>
            ? result.message
            : DooryStrings.unavailable;
        return;
      }
      _reviews.addAll(page.items);
      _page = page.meta.page;
      _lastPage = page.meta.lastPage;
      _total = page.meta.total;
      _sample = _sample || page.sample;
    });
  }

  int _count(int stars) => _reviews.where((r) => r.rating == stars).length;

  @override
  Widget build(BuildContext context) {
    final storeResult = ref.watch(storeProvider(widget.slug)).valueOrNull;
    final store = switch (storeResult) {
      RepoOk<StoreModel>(:final data) => data,
      RepoUnavailable<StoreModel>(:final sample) => sample,
      _ => null,
    };
    final filtered = [
      for (final review in _reviews)
        if (_stars == null || review.rating == _stars) review,
    ];
    return Scaffold(
      appBar: AppBar(title: const Text(StoreStrings.productReviewsTitle)),
      body: NotificationListener<ScrollNotification>(
        onNotification: (note) {
          if (note.metrics.extentAfter < 600) _loadMore();
          return false;
        },
        child: ListView(
          padding: const EdgeInsetsDirectional.only(top: 12, bottom: 24),
          children: [
            StoreRatingSummary(
              average: store?.averageRating ?? _average(_reviews),
              count: store?.reviewsCount ?? _total ?? _reviews.length,
              sample: _sample,
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 8),
              child: Text(
                StoreStrings.filterByStars,
                style: DooryTypography.labelStrong(context),
              ),
            ),
            SingleChildScrollView(
              key: const ValueKey('store-star-filter'),
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
              child: Row(
                children: [
                  _StarChip(
                    label: StoreStrings.allStars,
                    selected: _stars == null,
                    onTap: () => setState(() => _stars = null),
                  ),
                  for (var s = 5; s >= 1; s--)
                    _StarChip(
                      key: ValueKey('store-star-$s'),
                      label: StoreStrings.starChip(s, _count(s)),
                      selected: _stars == s,
                      onTap: () => setState(() => _stars = s),
                    ),
                ],
              ),
            ),
            if (!_complete)
              const Padding(
                padding: EdgeInsetsDirectional.fromSTEB(16, 4, 16, 0),
                child: StoreMissingTag(label: StoreStrings.countsPartial),
              ),
            const SizedBox(height: 12),
            const StorePhotoStrip(),
            if (_error != null && _reviews.isEmpty)
              StatusMessage(
                title: _error!,
                actionLabel: DooryStrings.retry,
                onAction: _loadMore,
              )
            else if (_reviews.isEmpty && !_loading)
              const EmptyState(
                icon: Icons.rate_review_outlined,
                title: StoreStrings.noReviews,
              )
            else if (filtered.isEmpty && !_loading)
              Padding(
                padding: const EdgeInsetsDirectional.symmetric(vertical: 32),
                child: Center(
                  child: Text(
                    StoreStrings.noReviewsForFilter,
                    style: DooryTypography.label(context),
                  ),
                ),
              )
            else
              for (final review in filtered) StoreReviewCard(review: review),
            if (_loading)
              const Padding(
                padding: EdgeInsetsDirectional.all(16),
                child: Center(child: CircularProgressIndicator()),
              ),
          ],
        ),
      ),
    );
  }
}

class _StarChip extends StatelessWidget {
  const _StarChip({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: selected
              ? DooryColors.primary
              : DooryColors.textPrimary,
          backgroundColor: selected
              ? DooryColors.primarySubtle
              : DooryColors.surface,
          side: BorderSide(
            color: selected ? DooryColors.primary : DooryColors.border,
          ),
          shape: const StadiumBorder(),
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 12),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: Text(label),
      ),
    );
  }
}
