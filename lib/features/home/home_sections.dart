import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format/price_format.dart';
import '../../core/l10n/doory_strings.dart';
import '../../core/l10n/home_strings.dart';
import '../../core/routing/home_collection.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/widgets/chrome.dart';
import '../../core/widgets/safe_network_image.dart';
import '../../core/widgets/ui_kit.dart';
import '../../data/models/catalog_models.dart';
import '../../data/repositories/providers.dart';
import '../listing/catalog_widgets.dart';
import 'home_providers.dart';
import 'home_widgets.dart';

/// §4 «عروض اليوم»: peach container, countdown pill, product rail.
///
/// Real `flash_sale_products` (countdown to `flash_sales[0].ends_at`) when
/// the server has any; otherwise discounted products as a red sample with a
/// countdown to local midnight.
// BACKEND: AVAILABLE `home.flash_sales` / `home.flash_sale_products`, EMPTY
// on live (9 Dec 2026) → sample (`homeDealsSampleProvider`, MISSING card
// payload per flash item).
class HomeDealsSection extends ConsumerWidget {
  const HomeDealsSection({required this.content, super.key});

  final HomeContent content;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final real = content.flashSaleProducts;
    if (real.isNotEmpty) {
      return _DealsBox(
        products: real,
        sample: false,
        endsAt: content.flashSaleEndsAt,
        onExpired: () => ref.invalidate(homeProvider),
      );
    }
    final sample = ref.watch(homeDealsSampleProvider);
    return sample.when(
      loading: () => const _DealsSkeleton(),
      error: (error, stack) => const SizedBox.shrink(),
      data: (items) => items.isEmpty
          ? const SizedBox.shrink()
          : _DealsBox(products: items, sample: true),
    );
  }
}

class _DealsBox extends StatelessWidget {
  const _DealsBox({
    required this.products,
    required this.sample,
    this.endsAt,
    this.onExpired,
  });

  final List<ProductCardModel> products;
  final bool sample;
  final DateTime? endsAt;
  final VoidCallback? onExpired;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 16),
      child: HomeTintedBox(
        top: DooryColors.homeDealsTop,
        bottom: DooryColors.homeDealsBottom,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HomeSectionHeader(
              title: HomeStrings.dealsTitle,
              sample: sample,
              trailing: sample || endsAt != null
                  ? CountdownPill(endsAt: endsAt, onExpired: onExpired)
                  : null,
            ),
            const SizedBox(height: 8),
            HomeTintedRail(products: products),
          ],
        ),
      ),
    );
  }
}

class _DealsSkeleton extends StatelessWidget {
  const _DealsSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsetsDirectional.only(top: 16),
      child: HomeTintedBox(
        top: DooryColors.homeDealsTop,
        bottom: DooryColors.homeDealsBottom,
        child: Padding(
          padding: EdgeInsetsDirectional.symmetric(horizontal: 12),
          child: Row(
            children: [
              SkeletonBox(width: 120, height: 18),
              Spacer(),
              SkeletonBox(width: 96, height: 28, radius: 14),
            ],
          ),
        ),
      ),
    );
  }
}

/// White `HH:MM:SS` pill. A null [endsAt] is the sample: it counts down to
/// the next local midnight and starts again. Ticks only while the tab shows.
class CountdownPill extends StatefulWidget {
  const CountdownPill({this.endsAt, this.onExpired, super.key});

  final DateTime? endsAt;
  final VoidCallback? onExpired;

  @override
  State<CountdownPill> createState() => _CountdownPillState();
}

class _CountdownPillState extends State<CountdownPill> {
  late final _left = ValueNotifier<Duration>(_remaining());
  Timer? _timer;
  var _expiredFired = false;

  DateTime _target() {
    final end = widget.endsAt;
    if (end != null) return end;
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day + 1);
  }

  Duration _remaining() {
    final left = _target().difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (TickerMode.valuesOf(context).enabled) {
      _left.value = _remaining();
      _timer ??= Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  void _tick() {
    if (!mounted) return;
    final left = _remaining();
    _left.value = left;
    if (left == Duration.zero && widget.endsAt != null && !_expiredFired) {
      _expiredFired = true;
      widget.onExpired?.call();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _left.dispose();
    super.dispose();
  }

  static String _two(int value) => value.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Duration>(
      valueListenable: _left,
      builder: (context, left, _) {
        final days = left.inDays;
        final hours = left.inHours % 24;
        final minutes = left.inMinutes % 60;
        final seconds = left.inSeconds % 60;
        return Semantics(
          label: HomeStrings.dealEndsIn(left.inHours, minutes),
          excludeSemantics: true,
          child: Container(
            height: 28,
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: DooryColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: DooryColors.homeDealsPillBorder),
            ),
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.15,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.timer_outlined,
                    size: 16,
                    color: DooryColors.primary,
                  ),
                  const SizedBox(width: 6),
                  if (days > 0) ...[
                    Text(
                      HomeStrings.days(days),
                      style: const TextStyle(
                        fontFamily: DooryTypography.family,
                        fontSize: 13,
                        height: 18 / 13,
                        fontWeight: FontWeight.w600,
                        color: DooryColors.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    '${_two(hours)}:${_two(minutes)}:${_two(seconds)}',
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontFamily: DooryTypography.family,
                      fontSize: 14,
                      height: 20 / 14,
                      fontWeight: FontWeight.w700,
                      color: DooryColors.textPrimary,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// §7 «مجموعات للتصفح»: red sample (no bundles endpoint), category
/// previews; a tap opens the real category listing.
// BACKEND: MISSING `GET /bundles` (see `homeBundlesProvider`).
class HomeBundlesSection extends ConsumerWidget {
  const HomeBundlesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bundles = ref.watch(homeBundlesProvider);
    final width = (MediaQuery.sizeOf(context).width * 0.42)
        .clamp(150.0, 190.0)
        .toDouble();
    final Widget list;
    if (bundles.isLoading && !bundles.hasValue) {
      list = SizedBox(
        height: 235,
        child: ListView(
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 8),
          children: [
            SkeletonBox(width: width, height: 235, radius: 12),
            const SizedBox(width: 8),
            SkeletonBox(width: width, height: 235, radius: 12),
          ],
        ),
      );
    } else {
      final items = bundles.asData?.value ?? const <HomeBundle>[];
      if (items.isEmpty) return const SizedBox.shrink();
      list = SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsetsDirectional.symmetric(horizontal: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              _BundleCard(bundle: items[i], width: width),
            ],
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const HomeSectionHeader(
            title: HomeStrings.bundlesTitle,
            sample: true,
          ),
          const SizedBox(height: 12),
          list,
        ],
      ),
    );
  }
}

class _BundleCard extends StatelessWidget {
  const _BundleCard({required this.bundle, required this.width});

  final HomeBundle bundle;
  final double width;

  @override
  Widget build(BuildContext context) {
    final collage = width - 12;
    final cell = (collage - 4) / 2;
    final photos = bundle.photos;
    Widget tile(int index) {
      if (index >= photos.length) {
        return Container(
          width: cell,
          height: cell,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: DooryColors.primarySubtle,
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Icon(Icons.add, color: DooryColors.primary),
        );
      }
      final url = photos[index];
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: cell,
          height: cell,
          child: ColoredBox(
            color: DooryColors.surfaceSubtle,
            child: url == null
                ? const Icon(Icons.image_outlined, color: DooryColors.textMuted)
                : SafeNetworkImage(
                    imageUrl: url,
                    fit: BoxFit.cover,
                    memCacheWidth: 240,
                    errorWidget: (context, url, error) => const Icon(
                      Icons.image_outlined,
                      color: DooryColors.textMuted,
                    ),
                  ),
          ),
        ),
      );
    }

    final title = HomeStrings.bundleTitle(bundle.name);
    return Semantics(
      button: true,
      label: HomeStrings.bundleSemantics(bundle.name, bundle.count),
      excludeSemantics: true,
      child: Material(
        color: DooryColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: DooryColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => pushCategory(context, bundle.slug),
          child: SizedBox(
            width: width,
            child: Padding(
              padding: const EdgeInsetsDirectional.all(6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [tile(0), const SizedBox(width: 4), tile(1)]),
                  const SizedBox(height: 4),
                  Row(children: [tile(2), const SizedBox(width: 4), tile(3)]),
                  const SizedBox(height: 8),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: DooryTypography.family,
                      fontSize: 14,
                      height: 18 / 14,
                      fontWeight: FontWeight.w600,
                      color: DooryColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    HomeStrings.bundleCount(bundle.count),
                    style: const TextStyle(
                      fontFamily: DooryTypography.family,
                      fontSize: 12,
                      height: 16 / 12,
                      color: DooryColors.textSecondary,
                    ),
                  ),
                  if (bundle.minPrice case final price?) ...[
                    const SizedBox(height: 2),
                    Text(
                      HomeStrings.fromPrice(formatSyp(price)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: DooryTypography.family,
                        fontSize: 14,
                        height: 18 / 14,
                        fontWeight: FontWeight.w600,
                        color: DooryColors.cardPrice,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// §8 «أشياء قد تعجبك»: header, one page in a 2-column grid with «إضافة إلى
/// السلة», then «عرض الكل» to the full listing. Returns slivers for the Home scroll view.
// BACKEND: AVAILABLE `GET /products` (see `HomeFeedController`).
List<Widget> homeFeedSlivers(BuildContext context, WidgetRef ref) {
  final feed = ref.watch(homeFeedProvider);
  final notifier = ref.read(homeFeedProvider.notifier);
  if (feed.loading) {
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(8, 16, 8, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const HomeSectionHeader(
                title: HomeStrings.feedTitle,
                padding: EdgeInsetsDirectional.symmetric(horizontal: 4),
              ),
              const SizedBox(height: 12),
              for (var row = 0; row < 2; row++) ...[
                if (row > 0) const SizedBox(height: 8),
                const Row(
                  children: [
                    Expanded(child: SkeletonBox(height: 280)),
                    SizedBox(width: 8),
                    Expanded(child: SkeletonBox(height: 280)),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    ];
  }
  if (feed.failed && feed.items.isEmpty) {
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsetsDirectional.only(top: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const HomeSectionHeader(title: HomeStrings.feedTitle),
              _FeedRetryRow(
                message: HomeStrings.productsFailed,
                onRetry: notifier.reload,
              ),
            ],
          ),
        ),
      ),
    ];
  }
  if (feed.items.isEmpty) return const [];

  // One page only; the full catalog is one tap away (MD-28).
  final footer = Padding(
    padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
    child: SizedBox(
      height: 44,
      child: DooryOutlineButton(
        label: DooryStrings.viewAll,
        onPressed: () => pushCollection(context, HomeCollection.latest),
      ),
    ),
  );

  return [
    SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(0, 16, 0, 12),
        child: HomeSectionHeader(
          title: HomeStrings.feedTitle,
          sample: feed.sample,
        ),
      ),
    ),
    ProductGridSliver(items: feed.items, showAddToCart: true),
    SliverToBoxAdapter(child: footer),
  ];
}

class _FeedRetryRow extends StatelessWidget {
  const _FeedRetryRow({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(horizontal: 12),
        child: Row(
          children: [
            Expanded(
              child: Text(message, style: DooryTypography.label(context)),
            ),
            TextButton(
              onPressed: onRetry,
              child: const Text(DooryStrings.retry),
            ),
          ],
        ),
      ),
    );
  }
}
