import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/doory_strings.dart';
import '../../core/l10n/pdp_strings.dart';
import '../../core/l10n/shop_strings.dart';
import '../../core/l10n/store_strings.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_tokens.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/widgets/chrome.dart';
import '../../core/widgets/rating_stars.dart';
import '../../core/widgets/ui_kit.dart';
import '../../core/widgets/verified_seller_badge.dart';
import '../../data/account/account_scope.dart';
import '../../data/mock/mock_fixtures.dart';
import '../../data/models/catalog_models.dart';
import '../../data/repositories/providers.dart';
import '../../data/repositories/repo_result.dart';
import '../account/local_preferences.dart';
import '../auth/account_gate.dart';
import 'store_feed.dart';
import 'store_home_tab.dart';
import 'store_products_tab.dart';
import 'store_reviews.dart';

/// Store profile, Trendyol-style: the store card (Follow on the name line,
/// in-store search, share) and the tabs «الصفحة الرئيسية» / «المنتجات» /
/// «التعليقات». Store, products and reviews come from the live API; pieces
/// the server does not send are red samples (see each section).
class StoreScreen extends ConsumerWidget {
  const StoreScreen({required this.slug, super.key});

  final String slug;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(storeProvider(slug));
    return Scaffold(
      appBar: AppBar(title: const Text(DooryStrings.viewStore)),
      body: async.when(
        loading: () => const Padding(
          padding: EdgeInsetsDirectional.all(16),
          child: Column(
            children: [
              SkeletonBox(height: 120),
              SizedBox(height: 16),
              SkeletonBox(height: 220),
            ],
          ),
        ),
        error: (error, stack) => StatusMessage(
          title: DooryStrings.unavailable,
          actionLabel: DooryStrings.retry,
          onAction: () => ref.invalidate(storeProvider(slug)),
        ),
        data: (result) {
          if (result case RepoRejected<StoreModel>(:final message)) {
            return StatusMessage(
              title: message,
              actionLabel: DooryStrings.retry,
              onAction: () => ref.invalidate(storeProvider(slug)),
            );
          }
          if (result is RepoNotFound<StoreModel>) {
            return StatusMessage(
              title: DooryStrings.notFoundStore,
              actionLabel: DooryStrings.browseCategories,
              onAction: () => context.go('/categories'),
            );
          }
          final store = switch (result) {
            RepoOk<StoreModel>(:final data) => data,
            RepoUnavailable<StoreModel>(:final sample) => sample,
            _ => null,
          };
          if (store == null) {
            return StatusMessage(
              title: DooryStrings.unavailable,
              actionLabel: DooryStrings.retry,
              onAction: () => ref.invalidate(storeProvider(slug)),
            );
          }
          return _StoreBody(store: store);
        },
      ),
    );
  }
}

class _StoreBody extends ConsumerStatefulWidget {
  const _StoreBody({required this.store});

  final StoreModel store;

  @override
  ConsumerState<_StoreBody> createState() => _StoreBodyState();
}

class _StoreBodyState extends ConsumerState<_StoreBody>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  late StoreProductsFeed _homeFeed;
  late StoreProductsFeed _productsFeed;
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _createFeeds();
  }

  void _createFeeds() {
    StoreProductsFeed feed() => StoreProductsFeed(
      store: widget.store,
      catalog: ref.read(catalogRepositoryProvider),
      search: ref.read(searchRepositoryProvider),
    );
    _homeFeed = feed();
    _productsFeed = feed();
  }

  @override
  void didUpdateWidget(covariant _StoreBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.store, widget.store)) {
      // Reloaded store (for example another account): start the lists over.
      final query = _productsFeed.query;
      _homeFeed.dispose();
      _productsFeed.dispose();
      _createFeeds();
      if (!query.isDefault) _productsFeed.setQuery(query);
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    _homeFeed.dispose();
    _productsFeed.dispose();
    _search.dispose();
    super.dispose();
  }

  void _openProducts() => _tabs.animateTo(1);

  void _submitSearch(String raw) {
    final q = raw.trim();
    if (q.isEmpty) {
      _clearSearch();
      return;
    }
    if (widget.store.id == null) {
      showToast(context, StoreStrings.searchNeedsId);
      return;
    }
    // BACKEND: AVAILABLE GET /search?q&store={id} (this store's products).
    _productsFeed.setQuery(_productsFeed.query.copyWith(q: q));
    _openProducts();
  }

  void _clearSearch() {
    _search.clear();
    if (_productsFeed.query.isSearch) {
      _productsFeed.setQuery(_productsFeed.query.copyWith(clearSearch: true));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return NestedScrollView(
      headerSliverBuilder: (context, inner) => [
        SliverToBoxAdapter(
          child: _Header(
            store: store,
            search: _search,
            onSearch: _submitSearch,
          ),
        ),
        SliverPersistentHeader(
          pinned: true,
          delegate: _TabsDelegate(
            TabBar(
              key: const ValueKey('store-tabs'),
              controller: _tabs,
              labelColor: DooryColors.primary,
              unselectedLabelColor: DooryColors.textSecondary,
              indicatorColor: DooryColors.primary,
              indicatorSize: TabBarIndicatorSize.tab,
              labelStyle: DooryTypography.labelStrong(context),
              unselectedLabelStyle: DooryTypography.label(context),
              // MD-53: the default 16dp label padding cut «الصفحة الرئيسية»
              // with larger text; give each third its full width.
              labelPadding: EdgeInsets.zero,
              tabs: const [
                // MD-53: «الصفحة الرئيسية» is the right-most tab (RTL). When
                // it is wider than its third it keeps its full width and
                // draws into the free space on its left, never past the
                // right screen edge.
                Tab(
                  child: _StoreTabLabel(
                    StoreStrings.tabHome,
                    alignRightWhenTooWide: true,
                  ),
                ),
                Tab(child: _StoreTabLabel(StoreStrings.tabProducts)),
                Tab(child: _StoreTabLabel(StoreStrings.tabReviews)),
              ],
            ),
          ),
        ),
      ],
      body: TabBarView(
        controller: _tabs,
        children: [
          StoreHomeTab(store: store, feed: _homeFeed, onShopAll: _openProducts),
          StoreProductsTab(feed: _productsFeed, onClearSearch: _clearSearch),
          StoreReviewsTab(store: store),
        ],
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header({
    required this.store,
    required this.search,
    required this.onSearch,
  });

  final StoreModel store;
  final TextEditingController search;
  final ValueChanged<String> onSearch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = DooryTokens.of(context);
    final followed = ref
        .watch(localIdSetProvider(followedStoresKey))
        .contains(store.slug);
    final name = store.name ?? store.slug;
    final space = tokens.space;
    return Container(
      color: tokens.primarySubtle,
      // Same 16dp side gutter as the tabs and the section headers below.
      padding: EdgeInsetsDirectional.fromSTEB(
        space.gutter,
        space.s16,
        space.gutter,
        space.s12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (store.sample) ...[
            const Align(
              alignment: AlignmentDirectional.centerStart,
              child: DemoLabel(),
            ),
            SizedBox(height: space.s8),
          ],
          // Logo · name group · Follow (+ count), centred on one row.
          Row(
            key: const ValueKey('store-header-row'),
            children: [
              CircleAvatar(
                key: const ValueKey('store-logo'),
                radius: 28,
                backgroundColor: DooryColors.primaryStrong,
                child: Text(
                  name.characters.first,
                  style: DooryTypography.page(context)
                      .copyWith(color: DooryColors.textOnStrong),
                ),
              ),
              SizedBox(width: space.s12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // The name ellipsizes first; badge and ⓘ stay visible.
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            key: const ValueKey('store-name'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DooryTypography.shelf(context),
                          ),
                        ),
                        SizedBox(width: space.s4),
                        // BACKEND: MISSING store verified flag (red sample,
                        // same badge as the PDP seller row).
                        const VerifiedSellerBadge(
                          sample: true,
                          iconKey: ValueKey('store-verified'),
                        ),
                        IconButton(
                          key: const ValueKey('store-info'),
                          tooltip: ShopStrings.aboutStore,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints.tightFor(
                            width: 32,
                            height: 32,
                          ),
                          onPressed: () => showStoreInfoSheet(context, store),
                          icon: const Icon(
                            Icons.info_outline,
                            size: 20,
                            color: DooryColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    if (store.areaLabel != null)
                      Text(
                        store.areaLabel!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: DooryTypography.label(context),
                      ),
                    SizedBox(height: space.s4),
                    Wrap(
                      spacing: space.s12,
                      children: [
                        if (store.averageRating != null)
                          Text(
                            '★ ${store.averageRating!.toStringAsFixed(1)}'
                            '${(store.reviewsCount ?? 0) > 0 ? ' (${store.reviewsCount})' : ''}',
                            style: DooryTypography.labelStrong(context),
                          ),
                        Text(
                          ShopStrings.productsCount(store.products.length),
                          style: DooryTypography.label(context),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              SizedBox(width: space.s12),
              // Follow with its count below, like the PDP seller row.
              Column(
                key: const ValueKey('store-follow-group'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  _FollowButton(
                    followed: followed,
                    onPressed: () => _toggle(context, ref),
                  ),
                  if (store.followersCount != null) ...[
                    SizedBox(height: space.s4),
                    Text(
                      PdpStrings.followers(store.followersCount!),
                      key: const ValueKey('store-followers'),
                      style: DooryTypography.cardMeta(
                        context,
                        color: DooryColors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
          SizedBox(height: space.s12),
          // Search · message · share: one 40dp row, centred, 8dp gaps.
          Row(
            children: [
              Expanded(
                child: _StoreSearchField(
                  controller: search,
                  onSubmit: onSearch,
                ),
              ),
              SizedBox(width: space.s8),
              _HeaderAction(
                tooltip: ShopStrings.messageStore,
                icon: Icons.chat_bubble_outline,
                onPressed: () => showNotWired(
                  context,
                  feature: ShopStrings.messageStoreFeature,
                ),
              ),
              SizedBox(width: space.s8),
              _HeaderAction(
                tooltip: DooryStrings.copyLink,
                icon: Icons.share_outlined,
                onPressed: () async {
                  await Clipboard.setData(
                    ClipboardData(
                      text: 'https://doory.elogyc.com/ar/s/${store.slug}',
                    ),
                  );
                  if (context.mounted) {
                    showToast(context, DooryStrings.linkCopied);
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _toggle(BuildContext context, WidgetRef ref) async {
    // BACKEND: AVAILABLE POST/DELETE /stores/{slug}/follow (auth; guests go
    // to login first, then the store is followed).
    final following = ref
        .read(localIdSetProvider(followedStoresKey))
        .contains(store.slug);
    final pending = following ? null : PendingFollow(store.slug);
    if (!requireAccount(context, ref, then: pending)) return;
    final now = await ref
        .read(localIdSetProvider(followedStoresKey).notifier)
        .toggle(store.slug);
    if (!context.mounted) return;
    showToast(
      context,
      now
          ? (ref.read(accountUserIdProvider) != null
                ? ShopStrings.followed
                : ShopStrings.followedLocal)
          : ShopStrings.unfollowed,
    );
  }
}

class _FollowButton extends StatelessWidget {
  const _FollowButton({required this.followed, required this.onPressed});

  final bool followed;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    const padding = EdgeInsetsDirectional.symmetric(horizontal: 16);
    const size = Size(88, 32);
    if (followed) {
      return OutlinedButton.icon(
        key: const ValueKey('store-follow'),
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          padding: padding,
          minimumSize: size,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          foregroundColor: DooryColors.primary,
          side: const BorderSide(color: DooryColors.primary),
          backgroundColor: DooryColors.surface,
        ),
        icon: const Icon(Icons.check, size: 16),
        label: const Text(StoreStrings.following),
      );
    }
    return FilledButton.icon(
      key: const ValueKey('store-follow'),
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        padding: padding,
        minimumSize: size,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        backgroundColor: DooryColors.primary,
        foregroundColor: DooryColors.textOnStrong,
      ),
      icon: const Icon(Icons.add, size: 16),
      label: const Text(StoreStrings.follow),
    );
  }
}

/// Height of the header's search pill and its round action buttons.
const double _headerControlHeight = 40;

/// A white round button beside the search pill (message, share): same
/// height, border and color as the pill.
class _HeaderAction extends StatelessWidget {
  const _HeaderAction({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: _headerControlHeight,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
          backgroundColor: DooryColors.surface,
          foregroundColor: DooryColors.textPrimary,
          side: const BorderSide(color: DooryColors.border),
          shape: const CircleBorder(),
          minimumSize: const Size.square(_headerControlHeight),
          fixedSize: const Size.square(_headerControlHeight),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: Icon(icon, size: 20),
      ),
    );
  }
}

/// Trendyol's in-store search: a white pill with an orange magnifier.
class _StoreSearchField extends StatelessWidget {
  const _StoreSearchField({required this.controller, required this.onSubmit});

  final TextEditingController controller;
  final ValueChanged<String> onSubmit;

  @override
  Widget build(BuildContext context) {
    final pill = OutlineInputBorder(
      borderRadius: BorderRadius.circular(DooryTokens.of(context).radiusSearch),
      borderSide: const BorderSide(color: DooryColors.border),
    );
    return SizedBox(
      height: _headerControlHeight,
      child: TextField(
        key: const ValueKey('store-search'),
        controller: controller,
        textInputAction: TextInputAction.search,
        onSubmitted: onSubmit,
        style: DooryTypography.body(context),
        decoration: InputDecoration(
          hintText: StoreStrings.searchHint,
          hintStyle: DooryTypography.label(context)
              .copyWith(color: DooryColors.textMuted),
          filled: true,
          fillColor: DooryColors.surface,
          isDense: true,
          contentPadding: const EdgeInsetsDirectional.symmetric(
            horizontal: 12,
            vertical: 10,
          ),
          prefixIcon: IconButton(
            tooltip: StoreStrings.searchHint,
            onPressed: () => onSubmit(controller.text),
            icon: const Icon(Icons.search, color: DooryColors.primary),
          ),
          border: pill,
          enabledBorder: pill,
          focusedBorder: pill.copyWith(
            borderSide: const BorderSide(color: DooryColors.primary),
          ),
        ),
      ),
    );
  }
}

class _TabsDelegate extends SliverPersistentHeaderDelegate {
  _TabsDelegate(this.tabBar);

  final TabBar tabBar;

  @override
  double get minExtent => tabBar.preferredSize.height;
  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) {
    return Material(color: DooryColors.surface, child: tabBar);
  }

  @override
  bool shouldRebuild(covariant _TabsDelegate oldDelegate) => false;
}

/// Five rounded stars. An average (double) fills exactly, e.g. 4.7 → 0.7 of
/// the fifth star (MD-65); a review's int rating draws whole stars.
class StarsRow extends StatelessWidget {
  const StarsRow({required this.rating, this.size = 18, super.key});

  final num rating;
  final double size;

  @override
  Widget build(BuildContext context) {
    return RatingStars(
      rating: rating,
      size: size,
      filledColor: DooryColors.rating,
      emptyColor: DooryColors.border,
    );
  }
}

/// The old «عن المتجر» tab, unchanged, in a bottom sheet behind ⓘ.
Future<void> showStoreInfoSheet(BuildContext context, StoreModel store) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.8,
      ),
      child: _AboutStore(store: store),
    ),
  );
}

class _AboutStore extends StatelessWidget {
  const _AboutStore({required this.store});

  final StoreModel store;

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const ValueKey('store-info-sheet'),
      shrinkWrap: true,
      padding: const EdgeInsetsDirectional.only(top: 16, bottom: 24),
      children: [
        SectionCard(
          title: ShopStrings.aboutStore,
          child: Text(
            store.description ?? ShopStrings.noStoreDescription,
            style: DooryTypography.body(context),
          ),
        ),
        SectionCard(
          child: Column(
            children: [
              if (store.areaLabel != null)
                InfoRow(label: DooryStrings.area, value: store.areaLabel!),
              const InfoRow(label: ShopStrings.city, value: 'حمص'),
              const InfoRow(
                label: ShopStrings.delivery,
                value: MockFixtures.deliveryPromise,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
          child: TextButton.icon(
            onPressed: () =>
                showNotWired(context, feature: ShopStrings.reportFeature),
            icon: const Icon(Icons.flag_outlined),
            label: const Text(ShopStrings.reportStore),
          ),
        ),
      ],
    );
  }
}

/// A store tab label drawn at its full width, never faded or scaled down
/// (MD-53). When it is wider than its tab it overflows the tab, centred, or
/// aligned to the tab's right edge when [alignRightWhenTooWide] is set.
class _StoreTabLabel extends StatelessWidget {
  const _StoreTabLabel(this.text, {this.alignRightWhenTooWide = false});

  final String text;
  final bool alignRightWhenTooWide;

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style;
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        final tooWide = painter.width > constraints.maxWidth;
        painter.dispose();
        return OverflowBox(
          minWidth: 0,
          maxWidth: double.infinity,
          alignment: tooWide && alignRightWhenTooWide
              ? Alignment.centerRight
              : Alignment.center,
          child: Text(text, maxLines: 1, softWrap: false),
        );
      },
    );
  }
}
