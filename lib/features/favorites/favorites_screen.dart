import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/favorites_strings.dart';
import '../../core/l10n/shop_strings.dart';
import '../../core/routing/home_collection.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/widgets/chrome.dart';
import '../../core/widgets/product_card.dart';
import '../../core/widgets/ui_kit.dart';
import '../../data/account/account_lists.dart';
import '../../data/account/account_scope.dart';
import '../../data/favorites/favorites_controller.dart';
import '../../data/models/catalog_models.dart';
import '../../data/repositories/providers.dart';
import '../../data/repositories/repo_result.dart';
import '../account/local_preferences.dart';
import '../auth/session_controller.dart';
import '../listing/catalog_widgets.dart';
import '../search/browsing_history.dart';
import '../search/browsing_history_screen.dart';
import '../search/recommended_shelf.dart';
import '../shell/tab_signal.dart';
import 'alert_row_card.dart';
import 'favorite_row_card.dart';
import 'favorites_filter.dart';
import 'favorites_filter_bar.dart';
import 'favorites_guest_card.dart';
import 'favorites_strip.dart';
import 'followed_store_row.dart';
import 'followed_stores_switch.dart';

export 'favorites_strip.dart' show FavoritesTab;

TextStyle _t(
  double size,
  FontWeight weight, [
  Color color = DooryColors.textPrimary,
]) => TextStyle(
  fontFamily: 'Cairo',
  fontSize: size,
  fontWeight: weight,
  color: color,
);

/// The selected strip tab, kept while the shopper moves around the app.
final favoritesTabProvider = StateProvider<FavoritesTab>(
  (ref) => FavoritesTab.favorites,
);

/// Product ids whose category was already looked up this session.
final _enrichedIdsProvider = Provider<Set<int>>((ref) => <int>{});

/// «المفضلات» (tab 2), after Trendyol: a pinned strip of four tabs
/// (المفضلات، التنبيهات، المتاجر المتابعة، سجل التصفح) over the selected
/// tab's body. Signed-out shoppers with nothing saved see the guest card.
///
/// Everything is local today: favorites, alerts, and follows are kept on the
/// device and nothing is sent (the app has no auth token yet).
class FavoritesScreen extends ConsumerStatefulWidget {
  const FavoritesScreen({this.initialTab, super.key});

  /// The `?tab=` deep-link value (`favorites|alerts|stores|history`).
  final String? initialTab;

  @override
  ConsumerState<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends ConsumerState<FavoritesScreen> {
  final _scroll = ScrollController();
  late FavoritesTab _tab;

  @override
  void initState() {
    super.initState();
    final linked = FavoritesTab.parse(widget.initialTab);
    _tab = linked ?? ref.read(favoritesTabProvider);
    if (linked != null) _remember(linked);
  }

  @override
  void didUpdateWidget(FavoritesScreen old) {
    super.didUpdateWidget(old);
    final linked = FavoritesTab.parse(widget.initialTab);
    if (widget.initialTab != old.initialTab && linked != null) {
      _tab = linked;
      _remember(linked);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _remember(FavoritesTab tab) {
    // A provider cannot change while the tree builds.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(favoritesTabProvider.notifier).state = tab;
    });
  }

  void _select(FavoritesTab tab) {
    setState(() => _tab = tab);
    ref.read(favoritesTabProvider.notifier).state = tab;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(tabReselectProvider, (previous, next) {
      if (next.tab != 2 || !_scroll.hasClients) return;
      _scroll.jumpTo(0);
    });
    final signedIn = ref.watch(sessionProvider.select((s) => s.signedIn));
    final hasFavorites = ref.watch(
      favoriteEntriesProvider.select((items) => items.isNotEmpty),
    );
    final hasAlerts =
        ref.watch(localIdSetProvider(priceWatchesKey)).isNotEmpty ||
        ref.watch(localIdSetProvider(stockWatchesKey)).isNotEmpty;
    final hasStores = ref
        .watch(localIdSetProvider(followedStoresKey))
        .isNotEmpty;
    final hasHistory = ref.watch(
      browsingHistoryProvider.select((items) => items.isNotEmpty),
    );

    if (!signedIn && !hasFavorites && !hasAlerts && !hasStores && !hasHistory) {
      return _GuestLayout(scroll: _scroll);
    }

    final body = switch (_tab) {
      FavoritesTab.favorites => _FavoritesTabBody(scroll: _scroll),
      FavoritesTab.alerts => const _AlertsTabBody(),
      FavoritesTab.stores => const _StoresTabBody(),
      FavoritesTab.history => const BrowsingHistoryBody(showDeleteAllRow: true),
    };
    return Scaffold(
      backgroundColor: DooryColors.surfaceSubtle,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            FavoritesStrip(selected: _tab, onSelected: _select),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 150),
                layoutBuilder: (current, previous) => Stack(
                  fit: StackFit.expand,
                  children: [...previous, ?current],
                ),
                child: KeyedSubtree(
                  key: ValueKey('fav-body-${_tab.key}'),
                  child: body,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// «المفضلات» tab

class _FavoritesTabBody extends ConsumerStatefulWidget {
  const _FavoritesTabBody({required this.scroll});

  final ScrollController scroll;

  @override
  ConsumerState<_FavoritesTabBody> createState() => _FavoritesTabBodyState();
}

class _FavoritesTabBodyState extends ConsumerState<_FavoritesTabBody> {
  FavoritesFilter _filter = const FavoritesFilter();
  final Set<int> _pending = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _enrichMissing());
  }

  /// Saved cards carry no category or share link. Read them once per session
  /// from the public `GET /products/{id}`, four at a time, and save them.
  Future<void> _enrichMissing() async {
    if (!mounted) return;
    final done = ref.read(_enrichedIdsProvider);
    final todo = [
      for (final entry in ref.read(favoriteEntriesProvider))
        if (!entry.hasCategory && !done.contains(entry.id)) entry.id,
    ];
    if (todo.isEmpty) return;
    done.addAll(todo);
    setState(() => _pending.addAll(todo));
    final repo = ref.read(productRepositoryProvider);
    final notifier = ref.read(favoriteEntriesProvider.notifier);
    for (var i = 0; i < todo.length; i += 4) {
      final batch = todo.skip(i).take(4).toList();
      await Future.wait(
        batch.map((id) async {
          final result = await repo.fetch(id);
          final product = switch (result) {
            RepoOk<ProductDetailModel>(:final data) => data,
            _ => null,
          };
          if (product != null) {
            await notifier.enrich(
              id,
              categoryId: product.categoryId,
              categoryName: product.categoryName,
              shareUrl: product.shareUrl,
            );
          }
        }),
      );
      if (!mounted) return;
      setState(() => _pending.removeAll(batch));
    }
  }

  Future<void> _pickPrice(List<FavoriteEntry> entries) async {
    final prices = [
      for (final entry in entries)
        if (favoritePrice(entry, const {}) case final int price) price,
    ]..sort();
    final picked = await showPriceSheet(
      context,
      min: _filter.minPriceSyp,
      max: _filter.maxPriceSyp,
      minHint: prices.isEmpty ? null : prices.first,
      maxHint: prices.isEmpty ? null : prices.last,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _filter = picked.cleared
          ? _filter.copyWith(minPriceSyp: () => null, maxPriceSyp: () => null)
          : _filter.copyWith(
              minPriceSyp: () => picked.min,
              maxPriceSyp: () => picked.max,
            );
    });
  }

  Future<void> _pickSort() async {
    final picked = await showSortSheet(
      context,
      _filter.sort,
      rows: favoritesSortRows,
    );
    if (picked != null && mounted) {
      setState(() => _filter = _filter.copyWith(sort: picked));
    }
  }

  Future<void> _pickCategory(List<FavoriteEntry> entries) async {
    final counts = <int, int>{};
    final names = <int, String>{};
    for (final entry in entries) {
      if (!entry.hasCategory) continue;
      final id = entry.categoryId!;
      counts[id] = (counts[id] ?? 0) + 1;
      names[id] = entry.categoryName!;
    }
    final picked = await showModalBottomSheet<({int? id})>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      backgroundColor: DooryColors.surface,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _RadioRow(
                key: const ValueKey('fav-category-all'),
                label: FavoritesStrings.categoryAll,
                count: entries.length,
                selected: _filter.categoryId == null,
                onTap: () => Navigator.of(sheetContext).pop((id: null)),
              ),
              for (final id in counts.keys)
                _RadioRow(
                  key: ValueKey('fav-category-$id'),
                  label: names[id]!,
                  count: counts[id]!,
                  selected: _filter.categoryId == id,
                  onTap: () => Navigator.of(sheetContext).pop((id: id)),
                ),
              if (_pending.isNotEmpty)
                Padding(
                  padding: const EdgeInsetsDirectional.all(16),
                  child: Text(
                    FavoritesStrings.categoryLoading,
                    style: _t(12, FontWeight.w400, DooryColors.textMuted),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && mounted) {
      setState(() => _filter = _filter.copyWith(categoryId: () => picked.id));
    }
  }

  void _delete(FavoriteEntry entry, List<FavoriteEntry> entries) {
    final index = entries.indexWhere((item) => item.id == entry.id);
    final notifier = ref.read(favoriteEntriesProvider.notifier);
    notifier.remove(entry.id);
    showToast(
      context,
      ShopStrings.removedFromFavorites,
      actionLabel: ShopStrings.undo,
      onAction: () => notifier.insertAt(entry, index),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Signed in, the list arrives after the first frame: enrich it then.
    ref.listen(favoriteEntriesProvider, (previous, next) {
      if (previous?.length == next.length) return;
      WidgetsBinding.instance.addPostFrameCallback((_) => _enrichMissing());
    });
    final entries = ref.watch(favoriteEntriesProvider);
    String? categoryName;
    if (_filter.categoryId != null) {
      for (final entry in entries) {
        if (entry.categoryId == _filter.categoryId) {
          categoryName = entry.categoryName;
        }
      }
    }
    // A category whose products are all gone resets itself.
    final filter = categoryName == null && _filter.categoryId != null
        ? _filter.copyWith(categoryId: () => null)
        : _filter;
    final visible = applyFavoritesFilter(entries, filter);
    final sync = ref.watch(favoritesSyncProvider);

    return CustomScrollView(
      controller: widget.scroll,
      slivers: [
        if (entries.isEmpty && sync == AccountSync.loading)
          const SliverToBoxAdapter(
            key: ValueKey('fav-account-loading'),
            child: Padding(
              padding: EdgeInsetsDirectional.all(8),
              child: SkeletonBox(height: 120),
            ),
          )
        else if (entries.isEmpty && sync == AccountSync.failed)
          SliverToBoxAdapter(
            child: _RetryBlock(
              key: const ValueKey('fav-account-failed'),
              onRetry: () =>
                  ref.read(favoriteEntriesProvider.notifier).refresh(),
            ),
          )
        else if (entries.isEmpty)
          const SliverToBoxAdapter(
            child: _EmptyBlock(
              icon: Icons.favorite,
              title: FavoritesStrings.emptyTitle,
              body: FavoritesStrings.emptyBody,
            ),
          )
        else ...[
          SliverToBoxAdapter(
            child: FavoritesFilterBar(
              query: filter.query,
              onQuery: (value) =>
                  setState(() => _filter = _filter.copyWith(query: value)),
              priceLabel: filter.hasPrice
                  ? FavoritesStrings.priceRange(
                      filter.minPriceSyp,
                      filter.maxPriceSyp,
                    )
                  : null,
              categoryLabel: categoryName,
              sort: filter.sort,
              onPrice: () => _pickPrice(entries),
              onCategory: () => _pickCategory(entries),
              onSort: _pickSort,
            ),
          ),
          if (visible.isEmpty)
            SliverToBoxAdapter(
              child: _FilteredEmpty(
                onClear: () =>
                    setState(() => _filter = const FavoritesFilter()),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsetsDirectional.all(8),
              sliver: SliverList.separated(
                itemCount: visible.length,
                separatorBuilder: (context, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final entry = visible[index];
                  return FavoriteRowCard(
                    key: ValueKey('fav-row-${entry.id}'),
                    entry: entry,
                    onDelete: () => _delete(entry, entries),
                  );
                },
              ),
            ),
        ],
        ..._forYouSlivers(
          context,
          ref,
          exclude: {for (final entry in entries) entry.id},
        ),
      ],
    );
  }
}

/// «مقترحات لك» at the end of the «المفضلات» tab and the guest page.
// BACKEND: MISSING personalised «مقترحات لك» feed (red «غير مدعوم»; sample =
// GET /products?per_page=10, products already saved are left out)
List<Widget> _forYouSlivers(
  BuildContext context,
  WidgetRef ref, {
  Set<int> exclude = const {},
}) {
  final items = [
    for (final item
        in ref.watch(recommendedProvider).valueOrNull ??
            const <ProductCardModel>[])
      if (!exclude.contains(item.id)) item,
  ];
  if (items.isEmpty) return const [];
  return [
    SliverToBoxAdapter(
      child: Padding(
        // The link's end lines up with the grid's end edge (8 dp, left in
        // RTL); the title keeps the 16 dp start inset.
        padding: const EdgeInsetsDirectional.fromSTEB(
          16,
          24,
          ProductCardMetrics.gap,
          12,
        ),
        child: Row(
          key: const ValueKey('fav-for-you'),
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      FavoritesStrings.forYou,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _t(16, FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 6),
                  const UnsupportedTag(
                    key: ValueKey('fav-for-you-unsupported'),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ViewAllLink(
              key: const ValueKey('fav-for-you-view-all'),
              onTap: () => pushCollection(context, HomeCollection.recommended),
            ),
          ],
        ),
      ),
    ),
    // Same card as the Home shelves, plus the red purchased-by sample line.
    ProductGridSliver(items: items, showPurchasedBy: true, swipeImages: true),
  ];
}

class _EmptyBlock extends StatelessWidget {
  const _EmptyBlock({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: DooryColors.surface,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 24, 16, 24),
        child: Row(
          children: [
            Container(
              width: 63,
              height: 63,
              decoration: const BoxDecoration(
                color: DooryColors.surface,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(color: DooryColors.shadowCard, blurRadius: 4),
                ],
              ),
              child: Icon(icon, size: 32, color: DooryColors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: _t(16, FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(
                    body,
                    maxLines: 3,
                    style: _t(14, FontWeight.w400, DooryColors.textSecondary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilteredEmpty extends StatelessWidget {
  const _FilteredEmpty({required this.onClear});

  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(vertical: 32),
      child: Column(
        children: [
          Text(
            FavoritesStrings.filteredEmpty,
            style: _t(14, FontWeight.w400, DooryColors.textSecondary),
          ),
          TextButton(
            key: const ValueKey('fav-clear-filter'),
            onPressed: onClear,
            child: Text(
              FavoritesStrings.clearFilter,
              style: _t(14, FontWeight.w700, DooryColors.primary),
            ),
          ),
        ],
      ),
    );
  }
}

class _RadioRow extends StatelessWidget {
  const _RadioRow({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 48,
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                size: 22,
                color: selected
                    ? DooryColors.primary
                    : DooryColors.borderControl,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _t(16, selected ? FontWeight.w700 : FontWeight.w400),
                ),
              ),
              Text(
                '($count)',
                style: _t(14, FontWeight.w400, DooryColors.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// White card with the red «غير مدعوم» note on the alerts and stores tabs.
/// The signed-in list could not be loaded.
class _RetryBlock extends StatelessWidget {
  const _RetryBlock({required this.onRetry, super.key});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.all(24),
      child: Column(
        children: [
          Text(
            FavoritesStrings.accountLoadFailed,
            textAlign: TextAlign.center,
            style: _t(14, FontWeight.w600, DooryColors.textSecondary),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: onRetry,
            child: const Text(FavoritesStrings.retry),
          ),
        ],
      ),
    );
  }
}

class _NoteCard extends StatelessWidget {
  const _NoteCard({required this.text, super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsetsDirectional.fromSTEB(8, 8, 8, 0),
      padding: const EdgeInsetsDirectional.all(12),
      decoration: BoxDecoration(
        color: DooryColors.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.info_outline,
            size: 16,
            color: DooryColors.backendMissing,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              maxLines: 3,
              style: _t(11, FontWeight.w600, DooryColors.backendMissing),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// «التنبيهات» tab

class _AlertsTabBody extends ConsumerWidget {
  const _AlertsTabBody();

  Future<void> _set(WidgetRef ref, String key, String id, bool on) async {
    final notifier = ref.read(localIdSetProvider(key).notifier);
    if (notifier.contains(id) != on) await notifier.toggle(id);
  }

  void _remove(
    BuildContext context,
    WidgetRef ref,
    String id, {
    required bool price,
    required bool stock,
    required String message,
  }) {
    if (price) _set(ref, priceWatchesKey, id, false);
    if (stock) _set(ref, stockWatchesKey, id, false);
    showToast(
      context,
      message,
      actionLabel: ShopStrings.undo,
      onAction: () {
        if (price) _set(ref, priceWatchesKey, id, true);
        if (stock) _set(ref, stockWatchesKey, id, true);
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final priceIds = ref.watch(localIdSetProvider(priceWatchesKey));
    final stockIds = ref.watch(localIdSetProvider(stockWatchesKey));
    // Signed in, alerts are the account's (GET /product-watches): no
    // «on this device» note.
    final account = ref.watch(accountUserIdProvider) != null;
    // Newest first: the sets keep insertion order.
    final ordered = <String>[];
    for (final id in [...priceIds, ...stockIds].reversed) {
      if (!ordered.contains(id) && int.tryParse(id) != null) ordered.add(id);
    }
    if (ordered.isEmpty) {
      return const SingleChildScrollView(
        child: _EmptyBlock(
          icon: Icons.notifications_none,
          title: FavoritesStrings.alertsEmptyTitle,
          body: FavoritesStrings.alertsEmptyBody,
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsetsDirectional.only(bottom: 8),
      itemCount: ordered.length + 1,
      separatorBuilder: (context, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        if (index == 0) {
          if (account) return const SizedBox.shrink();
          return const _NoteCard(
            key: ValueKey('fav-alerts-note'),
            text: FavoritesStrings.alertsNote,
          );
        }
        final id = ordered[index - 1];
        final price = priceIds.contains(id);
        final stock = stockIds.contains(id);
        return Padding(
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 8),
          child: AlertRowCard(
            key: ValueKey('alert-row-$id'),
            productId: int.parse(id),
            priceDrop: price,
            backInStock: stock,
            onRemoveAll: () => _remove(
              context,
              ref,
              id,
              price: price,
              stock: stock,
              message: FavoritesStrings.alertsDeleted,
            ),
            onRemovePrice: () => _remove(
              context,
              ref,
              id,
              price: true,
              stock: false,
              message: FavoritesStrings.alertDeleted,
            ),
            onRemoveStock: () => _remove(
              context,
              ref,
              id,
              price: false,
              stock: true,
              message: FavoritesStrings.alertDeleted,
            ),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// «المتاجر المتابعة» tab

class _StoresTabBody extends ConsumerWidget {
  const _StoresTabBody();

  Future<void> _unfollow(
    BuildContext context,
    WidgetRef ref,
    String key,
    String name,
  ) async {
    final ok = await confirmAction(
      context,
      title: FavoritesStrings.unfollowTitle(name),
      body: FavoritesStrings.unfollowBody,
      confirmLabel: FavoritesStrings.unfollow,
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    final notifier = ref.read(localIdSetProvider(followedStoresKey).notifier);
    if (notifier.contains(key)) await notifier.toggle(key);
    if (!context.mounted) return;
    showToast(
      context,
      ShopStrings.unfollowed,
      actionLabel: ShopStrings.undo,
      onAction: () {
        if (!notifier.contains(key)) notifier.toggle(key);
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final keys = ref
        .watch(localIdSetProvider(followedStoresKey))
        .toList()
        .reversed
        .toList();
    if (keys.isEmpty) {
      return const SingleChildScrollView(
        child: _EmptyBlock(
          icon: Icons.storefront,
          title: FavoritesStrings.storesEmptyTitle,
          body: FavoritesStrings.storesEmptyBody,
        ),
      );
    }
    final mode = ref.watch(followedStoresModeProvider);
    return CustomScrollView(
      key: ValueKey('stores-mode-${mode.name}-body'),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(8, 8, 8, 0),
            child: FollowedStoresSwitch(
              mode: mode,
              onChanged: (next) =>
                  ref.read(followedStoresModeProvider.notifier).state = next,
            ),
          ),
        ),
        if (mode == FollowedStoresMode.stores) ...[
          SliverToBoxAdapter(
            child: _NoteCard(
              key: const ValueKey('fav-stores-note'),
              text: ref.watch(accountUserIdProvider) != null
                  ? FavoritesStrings.storesNoteAccount
                  : FavoritesStrings.storesNote,
            ),
          ),
          SliverPadding(
            padding: const EdgeInsetsDirectional.fromSTEB(8, 8, 8, 8),
            sliver: SliverList.separated(
              itemCount: keys.length,
              separatorBuilder: (context, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final key = keys[index];
                return FollowedStoreRow(
                  key: ValueKey('store-row-$key'),
                  followKey: key,
                  onUnfollow: (name) => _unfollow(context, ref, key, name),
                );
              },
            ),
          ),
        ] else
          ..._followedProductsSlivers(ref, keys),
      ],
    );
  }
}

/// «المنتجات»: products of the followed stores.
///
/// Signed in: the account list from `GET /followed-stores/products`.
/// Guest: newest follow first, mixed round-robin from each store's public
/// page so one store does not fill the page.
// BACKEND: AVAILABLE (auth) GET /followed-stores/products (signed in).
// Guest: public GET /stores/{slug} → `products` (first page, 20).
// BACKEND: MISSING product list for stores saved by numeric id only.
List<Widget> _followedProductsSlivers(WidgetRef ref, List<String> keys) {
  if (ref.watch(accountUserIdProvider) != null) {
    final async = ref.watch(followedStoreProductsProvider);
    return _storeProductsBody(
      items: async.valueOrNull ?? const [],
      loading: async.isLoading && !async.hasValue,
      note: null,
    );
  }
  final slugs = [
    for (final key in keys)
      if (int.tryParse(key) == null) key,
  ];
  final skipped = keys.length - slugs.length;
  final lists = <List<ProductCardModel>>[];
  var loading = false;
  for (final slug in slugs) {
    final async = ref.watch(storeProvider(slug));
    if (async.isLoading && !async.hasValue) loading = true;
    final result = async.valueOrNull;
    if (result is RepoOk<StoreModel>) lists.add(result.data.products);
  }
  final items = <ProductCardModel>[];
  final seen = <int>{};
  for (var i = 0; lists.any((list) => i < list.length); i++) {
    for (final list in lists) {
      if (i < list.length && seen.add(list[i].id)) items.add(list[i]);
    }
  }
  return _storeProductsBody(
    items: items,
    loading: loading,
    note: skipped > 0
        ? '${FavoritesStrings.storeProductsNote} '
              '${FavoritesStrings.storeProductsSkipped(skipped)}'
        : FavoritesStrings.storeProductsNote,
  );
}

List<Widget> _storeProductsBody({
  required List<ProductCardModel> items,
  required bool loading,
  required String? note,
}) {
  return [
    if (note != null)
      SliverToBoxAdapter(
        child: _NoteCard(
          key: const ValueKey('fav-store-products-note'),
          text: note,
        ),
      ),
    const SliverToBoxAdapter(child: SizedBox(height: 8)),
    if (items.isNotEmpty)
      ProductGridSliver(
        key: const ValueKey('fav-store-products-grid'),
        items: items,
        swipeImages: true,
      )
    else if (loading)
      const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsetsDirectional.all(8),
          child: SkeletonBox(height: 240),
        ),
      )
    else
      SliverToBoxAdapter(
        child: Padding(
          key: const ValueKey('fav-store-products-empty'),
          padding: const EdgeInsetsDirectional.all(24),
          child: Text(
            FavoritesStrings.storeProductsEmpty,
            textAlign: TextAlign.center,
            style: _t(14, FontWeight.w600, DooryColors.textSecondary),
          ),
        ),
      ),
  ];
}

// ---------------------------------------------------------------------------
// Guest layout

class _GuestLayout extends ConsumerWidget {
  const _GuestLayout({required this.scroll});

  final ScrollController scroll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: DooryColors.surfaceSubtle,
      appBar: AppBar(
        toolbarHeight: 56,
        backgroundColor: DooryColors.surface,
        surfaceTintColor: DooryColors.surface,
        elevation: 1,
        scrolledUnderElevation: 1,
        shadowColor: DooryColors.shadowCard,
        centerTitle: false,
        title: Text(FavoritesStrings.title, style: _t(16, FontWeight.w700)),
      ),
      body: CustomScrollView(
        controller: scroll,
        slivers: [
          const SliverToBoxAdapter(child: FavoritesGuestCard()),
          ..._forYouSlivers(context, ref),
        ],
      ),
    );
  }
}
