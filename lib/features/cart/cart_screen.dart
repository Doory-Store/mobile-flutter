import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/checkout_strings.dart';
import '../../core/l10n/shop_strings.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/widgets/chrome.dart';
import '../../core/widgets/ui_kit.dart';
import '../../data/models/commerce_models.dart';
import '../auth/session_controller.dart';
import '../listing/catalog_widgets.dart';
import '../shell/tab_signal.dart';
import 'cart_bottom_bar.dart';
import 'cart_controller.dart';
import 'cart_coupon_sheet.dart';
import 'cart_line_row.dart';
import 'cart_recommendations.dart';
import 'cart_selection.dart';
import 'cart_store_group_card.dart';
import 'cart_widgets.dart';

/// The cart (MD-22/MD-24, Trendyol look): select all, «رموز الخصم», store
/// groups, unavailable lines, summary, «مقترحات لك», and the sticky
/// «إتمام الطلب» bar.
// BACKEND: AVAILABLE /carts/{public_id}/* (guest and signed in).
// BACKEND: MISSING line selection (local), stock count, cart promise.
class CartScreen extends ConsumerStatefulWidget {
  const CartScreen({super.key});

  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends ConsumerState<CartScreen> {
  final _scroll = ScrollController();
  bool _parking = false;

  @override
  void initState() {
    super.initState();
    // Lines parked by a checkout that never came back (app closed) return.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final parking = ref.read(cartParkingProvider);
      if (parking.hasParked && !_parking) parking.restore();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _deleteSelected(List<CartLine> lines) async {
    final ok = await confirmAction(
      context,
      title: CartStrings.deleteSelectedConfirm(lines.length),
      confirmLabel: CartStrings.delete,
      destructive: true,
    );
    if (!ok || !mounted) return;
    final controller = ref.read(cartProvider.notifier);
    final removed = <CartLine>[];
    for (final line in lines) {
      final gone = await controller.remove(line.id);
      if (gone != null) removed.add(gone);
    }
    if (!mounted || removed.isEmpty) return;
    showToast(
      context,
      CartStrings.deletedMany(removed.length),
      actionLabel: ShopStrings.undo,
      onAction: () async {
        for (final line in removed) {
          await controller.restore(line);
        }
      },
    );
  }

  Future<void> _checkout(CartSummary selected) async {
    if (selected.isEmpty) {
      showToast(context, CartStrings.pickOne);
      return;
    }
    if (selected.hasUnpricedLines) {
      showToast(context, ShopStrings.unpricedNote);
      return;
    }
    setState(() => _parking = true);
    final ok = await ref.read(cartParkingProvider).parkUnselected();
    if (!mounted) return;
    setState(() => _parking = false);
    if (!ok) {
      await ref.read(cartParkingProvider).restore();
      if (mounted) showToast(context, CartStrings.parkFailed);
      return;
    }
    await context.push('/checkout');
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(tabReselectProvider, (previous, next) {
      if (next.tab != 3 || !_scroll.hasClients) return;
      _scroll.jumpTo(0);
    });
    ref.listen(cartProvider.select((s) => s.refreshed), (previous, next) {
      if (!next) return;
      showToast(context, CartStrings.refreshed);
      ref.read(cartProvider.notifier).clearRefreshed();
    });
    final state = ref.watch(cartProvider);
    final selectedIds = ref.watch(cartSelectionProvider);
    final selected = ref.watch(selectedCartSummaryProvider);
    final lines = state.snapshot.lines;
    final buyable = [
      for (final line in lines)
        if (line.purchasable) line,
    ];
    final unavailable = [
      for (final line in lines)
        if (!line.purchasable) line,
    ];
    final ticked = [
      for (final line in buyable)
        if (selectedIds.contains(line.id)) line,
    ];
    final empty = lines.isEmpty;
    final firstLoad = state.loading && empty;

    return Scaffold(
      backgroundColor: DooryColors.surfaceSubtle,
      appBar: AppBar(
        backgroundColor: DooryColors.surface,
        shape: const Border(bottom: BorderSide(color: DooryColors.border)),
        title: Text.rich(
          TextSpan(
            text: CartStrings.cart,
            children: [
              if (state.summary.itemCount > 0)
                TextSpan(
                  text: CartStrings.cartCount(state.summary.itemCount),
                  style: DooryTypography.body(context).copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                    color: DooryColors.textSecondary,
                  ),
                ),
            ],
          ),
          style: DooryTypography.page(context).copyWith(fontSize: 18),
        ),
        actions: [
          if (!empty && ticked.isNotEmpty)
            TextButton(
              key: const ValueKey('cart-delete-selected'),
              onPressed: () => _deleteSelected(ticked),
              child: const Text(CartStrings.deleteSelected),
            ),
        ],
      ),
      body: firstLoad
          ? const _CartSkeleton()
          : empty && state.loadError
          ? EmptyState(
              icon: Icons.cloud_off,
              title: CartStrings.loadFailed,
              actionLabel: CartStrings.retryLabel,
              onAction: () => ref.read(cartProvider.notifier).reload(),
            )
          : RefreshIndicator(
              onRefresh: () => ref.read(cartProvider.notifier).reload(),
              child: NotificationListener<ScrollNotification>(
                onNotification: (note) {
                  if (note.metrics.extentAfter < 400) {
                    ref.read(cartRecommendationsProvider.notifier).loadMore();
                  }
                  return false;
                },
                child: CustomScrollView(
                  controller: _scroll,
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: empty
                      ? [
                          const SliverToBoxAdapter(child: _EmptyCart()),
                          ..._suggestions(context),
                        ]
                      : [
                          SliverPersistentHeader(
                            pinned: true,
                            delegate: _SelectAllHeader(
                              ticked: ticked.length,
                              total: buyable.length,
                              onTap: () => ref
                                  .read(cartSelectionProvider.notifier)
                                  .setMany([
                                    for (final l in buyable) l.id,
                                  ], ticked.length != buyable.length),
                            ),
                          ),
                          if (state.sample)
                            const SliverToBoxAdapter(child: _SampleNote()),
                          const SliverToBoxAdapter(child: SizedBox(height: 8)),
                          // MD-24: «رموز الخصم» first, before the stores.
                          const SliverToBoxAdapter(child: CartCouponRow()),
                          for (final group in state.summary.groups)
                            SliverToBoxAdapter(
                              child: CartStoreGroupCard(
                                group: group,
                                sample: state.sample,
                              ),
                            ),
                          if (unavailable.isNotEmpty)
                            SliverToBoxAdapter(
                              child: _UnavailableSection(lines: unavailable),
                            ),
                          SliverToBoxAdapter(
                            child: _SummaryCard(
                              summary: selected,
                              sample: state.sample,
                            ),
                          ),
                          ..._suggestions(context),
                        ],
                ),
              ),
            ),
      bottomNavigationBar: empty || firstLoad
          ? null
          : CartBottomBar(
              summary: selected,
              actionLabel: CartStrings.checkout,
              actionKey: const ValueKey('cart-checkout'),
              enabled: !selected.isEmpty,
              busy: _parking,
              onAction: () => _checkout(selected),
            ),
    );
  }

  List<Widget> _suggestions(BuildContext context) {
    final items = ref.watch(cartSuggestionsProvider);
    if (items.isEmpty) return const [];
    return [
      SliverToBoxAdapter(
        child: SizedBox(
          height: 48,
          child: Padding(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
            child: Row(
              children: [
                Text(
                  CartStrings.forYou,
                  style: DooryTypography.section(context),
                ),
                const SizedBox(width: 8),
                const UnsupportedTag(),
              ],
            ),
          ),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsetsDirectional.fromSTEB(8, 0, 8, 16),
        sliver: ProductGridSliver(
          items: items,
          showFavorites: true,
          showAddToCart: true,
        ),
      ),
    ];
  }
}

class _SelectAllHeader extends SliverPersistentHeaderDelegate {
  _SelectAllHeader({
    required this.ticked,
    required this.total,
    required this.onTap,
  });

  final int ticked;
  final int total;
  final VoidCallback onTap;

  @override
  double get minExtent => 48;
  @override
  double get maxExtent => 48;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) {
    final value = ticked == 0
        ? false
        : ticked == total
        ? true
        : null;
    return Container(
      color: DooryColors.surface,
      height: 48,
      decoration: null,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: DooryColors.border)),
        ),
        child: Row(
          children: [
            const SizedBox(width: 8),
            CartCheckbox(
              key: const ValueKey('cart-select-all'),
              value: value,
              onChanged: total == 0 ? null : onTap,
            ),
            const SizedBox(width: 4),
            Text(
              CartStrings.selectAll,
              style: DooryTypography.labelStrong(context)
                  .copyWith(fontSize: 14),
            ),
            const Spacer(),
            Text(
              CartStrings.selectedOf(ticked, total),
              key: const ValueKey('cart-selected-count'),
              style: DooryTypography.cardMeta(
                context,
                color: DooryColors.textSecondary,
              ),
            ),
            const SizedBox(width: 16),
          ],
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(_SelectAllHeader old) =>
      old.ticked != ticked || old.total != total;
}

class _SampleNote extends StatelessWidget {
  const _SampleNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: DooryColors.surface,
      padding: const EdgeInsetsDirectional.fromSTEB(16, 6, 16, 6),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline,
            size: 14,
            color: DooryColors.backendMissing,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              CartStrings.sampleNote,
              key: const ValueKey('cart-sample-note'),
              style: DooryTypography.cardMeta(
                context,
                color: DooryColors.backendMissing,
              ).copyWith(fontSize: 11, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _UnavailableSection extends ConsumerWidget {
  const _UnavailableSection({required this.lines});

  final List<CartLine> lines;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      key: const ValueKey('cart-unavailable'),
      margin: const EdgeInsetsDirectional.fromSTEB(8, 0, 8, 8),
      decoration: BoxDecoration(
        color: DooryColors.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 40,
            child: Row(
              children: [
                const SizedBox(width: 12),
                Text(
                  CartStrings.unavailableSection(lines.length),
                  style: DooryTypography.labelStrong(context),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () async {
                    final controller = ref.read(cartProvider.notifier);
                    for (final line in lines) {
                      await controller.remove(line.id);
                    }
                  },
                  child: const Text(CartStrings.deleteAll),
                ),
              ],
            ),
          ),
          for (final line in lines) CartLineRow(line: line, busy: false),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.summary, required this.sample});

  final CartSummary summary;
  final bool sample;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsetsDirectional.fromSTEB(8, 0, 8, 8),
      padding: const EdgeInsetsDirectional.all(16),
      decoration: BoxDecoration(
        color: DooryColors.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                CheckoutStrings.orderSummary,
                style: DooryTypography.section(context),
              ),
              if (sample) ...[const SizedBox(width: 8), const UnsupportedTag()],
            ],
          ),
          const SizedBox(height: 8),
          CartSummaryRows(summary: summary, sample: sample),
          const SizedBox(height: 8),
          Text(
            CartStrings.codNote,
            style: DooryTypography.cardMeta(
              context,
              color: DooryColors.textSecondary,
            ).copyWith(fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _EmptyCart extends ConsumerWidget {
  const _EmptyCart();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final guest = !ref.watch(sessionProvider.select((s) => s.signedIn));
    return ColoredBox(
      color: DooryColors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 16,
              vertical: 24,
            ),
            child: Column(
              children: [
                Container(
                  width: 100,
                  height: 100,
                  decoration: const BoxDecoration(
                    color: DooryColors.primarySubtle,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.shopping_cart_outlined,
                    size: 48,
                    color: DooryColors.primary,
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  CartStrings.emptyTitle,
                  style: DooryTypography.page(context).copyWith(fontSize: 18),
                ),
                const SizedBox(height: 8),
                Text(
                  CartStrings.emptyBody,
                  textAlign: TextAlign.center,
                  style: DooryTypography.body(context)
                      .copyWith(color: DooryColors.textSecondary),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  height: 48,
                  child: DooryPrimaryButton(
                    key: const ValueKey('cart-start-shopping'),
                    label: CartStrings.startShopping,
                    onPressed: () => context.go('/'),
                  ),
                ),
              ],
            ),
          ),
          if (guest)
            InkWell(
              key: const ValueKey('cart-login-row'),
              onTap: () => context.push('/login?next=/cart'),
              child: SizedBox(
                height: 56,
                child: Padding(
                  padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: 16,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          CartStrings.loginToRestore,
                          style: DooryTypography.body(context)
                              .copyWith(fontSize: 13),
                        ),
                      ),
                      Text(
                        CartStrings.login,
                        style: DooryTypography.labelStrong(context)
                            .copyWith(color: DooryColors.primary),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Container(height: 8, color: DooryColors.surfaceSubtle),
        ],
      ),
    );
  }
}

class _CartSkeleton extends StatelessWidget {
  const _CartSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const ValueKey('cart-skeleton'),
      padding: const EdgeInsetsDirectional.all(8),
      children: [
        for (var g = 0; g < 2; g++)
          Container(
            margin: const EdgeInsetsDirectional.only(bottom: 8),
            padding: const EdgeInsetsDirectional.all(12),
            decoration: BoxDecoration(
              color: DooryColors.surface,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SkeletonBox(height: 28, width: 160),
                const SizedBox(height: 12),
                for (var i = 0; i < 2; i++)
                  const Padding(
                    padding: EdgeInsetsDirectional.only(bottom: 12),
                    child: Row(
                      children: [
                        SkeletonBox(height: 108, width: 66, radius: 6),
                        SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SkeletonBox(height: 14),
                              SizedBox(height: 8),
                              SkeletonBox(height: 14, width: 120),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
