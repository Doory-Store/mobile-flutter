import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/doory_strings.dart';
import '../../core/l10n/search_strings.dart';
import '../notifications/notification_bell.dart';
import '../../core/routing/home_collection.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_tokens.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/widgets/chrome.dart';
import '../../core/widgets/ui_kit.dart';
import '../../core/widgets/product_shelf.dart';
import '../../data/models/catalog_models.dart';
import '../../data/repositories/providers.dart';
import '../../data/repositories/repo_result.dart';
import '../shell/tab_signal.dart';
import 'home_banner_carousel.dart';
import 'home_brands.dart';
import 'home_categories.dart';
import 'home_providers.dart';
import 'home_sections.dart';
import 'home_widgets.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(homeProvider);
    ref.invalidate(categoriesProvider);
    ref.invalidate(metaStatusProvider);
    ref.invalidate(homeDealsSampleProvider);
    ref.invalidate(homeBundlesProvider);
    ref.invalidate(homeFeedProvider);
    await ref.read(homeProvider.future);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(tabReselectProvider, (previous, next) {
      if (next.tab != 0 || !_scroll.hasClients) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        _scroll.jumpTo(0);
      } else {
        _scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });

    final home = ref.watch(homeProvider);
    final categories = ref.watch(categoriesProvider);
    final status = ref.watch(metaStatusProvider).asData?.value;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 112,
        actions: [
          // Centre the bell on the search field (not the whole 112 dp bar):
          // a top inset of the wordmark line + the 8 dp gap moves its centre
          // down by half of that, onto the field's centre line.
          Padding(
            padding: EdgeInsetsDirectional.only(
              top: (MediaQuery.textScalerOf(context).scale(24) * 36 / 24 + 8)
                  .clamp(0.0, 64.0)
                  .toDouble(),
            ),
            child: const NotificationBell(),
          ),
        ],
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              DooryStrings.appName,
              style: DooryTypography.wordmark(context),
            ),
            const SizedBox(height: 8),
            DoorySearchField(
              readOnly: true,
              onTap: () => pushSearch(context),
              showCamera: true,
              onCameraTap: () => showNotWired(
                context,
                feature: SearchStrings.visualSearchFeature,
              ),
            ),
          ],
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: home.when(
          loading: () => const _HomeSkeleton(),
          error: (error, stack) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              StatusMessage(
                title: DooryStrings.unavailable,
                actionLabel: DooryStrings.retry,
                onAction: _refresh,
              ),
            ],
          ),
          data: (result) => _HomeBody(
            scroll: _scroll,
            result: result,
            categories: categories,
            maintenance: status,
            onRetry: _refresh,
          ),
        ),
      ),
    );
  }
}

/// Home (MD-27, Trendyol layout). Sections in this order:
/// 1 category strip, 2 promo carousel, 3 «تسوق حسب الماركة», 4 «عروض اليوم»,
/// 5 «مختارات», 6 «وصل حديثًا», 7 «مجموعات للتصفح», 8 «أشياء قد تعجبك»,
/// 9 «فئات شائعة»; then the older Home pieces in their previous order
/// (delivery promise, «شاهدته مؤخرًا», the offline demo mosaic, About,
/// footer). The maintenance and offline notices stay on top.
class _HomeBody extends ConsumerWidget {
  const _HomeBody({
    required this.scroll,
    required this.result,
    required this.categories,
    required this.maintenance,
    required this.onRetry,
  });

  final ScrollController scroll;
  final RepoResult<HomeContent> result;
  final AsyncValue<RepoResult<List<CategoryNode>>> categories;
  final ServiceStatus? maintenance;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final content = switch (result) {
      RepoOk<HomeContent>(:final data) => data,
      RepoUnavailable<HomeContent>(:final sample) => sample,
      _ => null,
    };
    final sample = result is RepoUnavailable<HomeContent> && content != null;
    final failed = content == null;

    Widget box(Widget child) => SliverToBoxAdapter(child: child);

    return CustomScrollView(
      controller: scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        if (maintenance != null && maintenance!.maintenanceActive)
          box(
            MaintenanceBanner(
              message: (maintenance!.maintenanceMessageAr ?? '').isEmpty
                  ? DooryStrings.maintenanceFallback
                  : maintenance!.maintenanceMessageAr!,
            ),
          ),
        if (failed)
          box(
            StatusMessage(
              title: switch (result) {
                RepoRejected<HomeContent>(:final message) => message,
                _ => DooryStrings.unavailable,
              },
              actionLabel: DooryStrings.retry,
              onAction: () => onRetry(),
            ),
          )
        else ...[
          if (sample)
            box(
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const DemoLabel(),
                    const SizedBox(height: 8),
                    Text(
                      DooryStrings.resultsMayBeSample,
                      style: DooryTypography.label(context),
                    ),
                    TextButton(
                      onPressed: () => onRetry(),
                      child: const Text(DooryStrings.retry),
                    ),
                  ],
                ),
              ),
            ),
          // 1
          box(HomeCategoryStrip(categories: categories)),
          // 2
          box(HomeBannerCarousel(banners: content.banners)),
          // 3
          box(HomeBrandsRow(brands: content.brands)),
          // 4
          box(HomeDealsSection(content: content)),
          // 5 BACKEND: AVAILABLE `GET /home` → `featured[]`.
          box(
            HomeProductSection(
              title: DooryStrings.featured,
              products: content.featured,
              onViewAll: () => pushCollection(context, HomeCollection.featured),
            ),
          ),
          // 6 BACKEND: AVAILABLE `GET /home` → `latest[]`.
          box(
            HomeProductSection(
              title: DooryStrings.latest,
              products: content.latest,
              tint: (DooryColors.homeNewTop, DooryColors.homeNewBottom),
              onViewAll: () => pushCollection(context, HomeCollection.latest),
            ),
          ),
          // 7
          box(const HomeBundlesSection()),
          // 8
          ...homeFeedSlivers(context, ref),
          // 9
          box(HomePopularCategories(categories: categories)),
          // Older Home pieces, kept in their previous relative order.
          if (content.deliveryMessage != null)
            box(
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        content.deliveryMessage!,
                        style: DooryTypography.labelStrong(context),
                      ),
                    ),
                    if (sample) const DemoLabel(),
                  ],
                ),
              ),
            ),
          if (content.recentlyViewed.isNotEmpty)
            box(
              ProductShelf(
                title: DooryStrings.recentlyViewed,
                products: content.recentlyViewed,
                sample: sample,
                onViewAll: () => pushHistory(context),
              ),
            ),
          if (sample) box(const _DemoMosaic()),
          box(const _About()),
          box(const _Footer()),
        ],
      ],
    );
  }
}

class _DemoMosaic extends StatelessWidget {
  const _DemoMosaic();

  @override
  Widget build(BuildContext context) {
    final tokens = DooryTokens.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const DemoLabel(),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final ink in tokens.tileInks.take(2))
                Expanded(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: AspectRatio(
                      aspectRatio: 2.4,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: ink,
                          borderRadius: BorderRadius.circular(
                            tokens.radiusCard,
                          ),
                        ),
                        child: const Center(
                          child: Text(
                            DooryStrings.demo,
                            style: TextStyle(
                              color: Colors.white,
                              fontFamily: DooryTypography.family,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _About extends StatelessWidget {
  const _About();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 24, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            DooryStrings.aboutTitle,
            style: DooryTypography.section(context),
          ),
          const SizedBox(height: 8),
          Text(DooryStrings.aboutBody, style: DooryTypography.body(context)),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    final tokens = DooryTokens.of(context);
    return ColoredBox(
      color: tokens.footerBand,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 24),
        child: Text(
          DooryStrings.footer,
          style: DooryTypography.label(context)
              .copyWith(color: tokens.footerBandText),
        ),
      ),
    );
  }
}

class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton();

  @override
  Widget build(BuildContext context) {
    Widget row(int count, double width, double height, double radius) {
      return SizedBox(
        height: height,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 8),
          itemCount: count,
          separatorBuilder: (context, index) => const SizedBox(width: 8),
          itemBuilder: (context, index) =>
              SkeletonBox(width: width, height: height, radius: radius),
        ),
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsetsDirectional.only(top: 12, bottom: 16),
      children: [
        row(6, 74, 64, 8),
        const SizedBox(height: 16),
        const Padding(
          padding: EdgeInsetsDirectional.symmetric(horizontal: 8),
          child: AspectRatio(
            aspectRatio: 1 / 0.26,
            child: SkeletonBox(height: double.infinity),
          ),
        ),
        const SizedBox(height: 16),
        row(4, 88, 64, 12),
        const SizedBox(height: 16),
        row(3, 132, 292, 8),
        const SizedBox(height: 16),
        row(3, 138, 301, 8),
      ],
    );
  }
}
