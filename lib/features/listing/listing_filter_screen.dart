import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/price_format.dart';
import '../../core/l10n/catalog_strings.dart';
import '../../core/l10n/doory_strings.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_tokens.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/widgets/chrome.dart';
import '../../data/models/catalog_models.dart';
import '../../data/models/home_models.dart';
import '../../data/models/product_query.dart';
import '../../data/repositories/providers.dart';
import '../../data/repositories/repo_result.dart';
import 'listing_state.dart';

enum FilterGroup {
  price,
  category,
  categories,
  brand,
  gender,
  promo,
  campaign,
  size,
  color,
  discounted,
  productType,
}

class ListingFilterScreen extends ConsumerStatefulWidget {
  const ListingFilterScreen({
    required this.initial,
    required this.sort,
    required this.children,
    this.rootCategoryId,
    this.rootCategoryName,
    this.storeId,
    this.searchQuery,
    this.backendOnly = false,
    this.brandFilter = false,
    this.favoritesStyle = false,
    this.categoriesGroup = false,
    this.allCategories = false,
    super.key,
  });

  final ListingFilters initial;
  final ProductSort sort;
  final List<CategoryNode> children;
  final int? rootCategoryId;
  final String? rootCategoryName;

  /// Store page scope: the live count is this store's (`store={id}`).
  final int? storeId;

  /// Store page in-store search: the live count uses `GET /search?q`.
  final String? searchQuery;

  /// Category listing: only the groups the API filters on are shown (no
  /// greyed «غير مدعوم» rows, no «مزيد من الفلاتر»).
  final bool backendOnly;

  /// Shows the live «الماركة» group (`brand_id`). Off on a brand's own page.
  final bool brandFilter;

  /// MD-51: the «السعر» group is laid out like the Favorites price sheet
  /// (stacked «من» / «إلى» fields, then the preset ranges). Categories only.
  final bool favoritesStyle;

  /// MD-54/55: shows the «الفئات» group: «الكل» plus a checkbox for each
  /// direct sub-category of the entered category ([children], live from
  /// `GET /categories`). One tick is sent as `category`; several are not
  /// supported by the server yet (see [SubCategoryFilterEditor]). Opt-in:
  /// only the category routes turn it on; brand, store, search and favorites
  /// keep their groups. It stands in for the older «الفئة» row, and the
  /// grey 120 dp block under the group rows is left out.
  // BACKEND: AVAILABLE GET /categories + GET /products?category= (one id).
  final bool categoriesGroup;

  /// MD-56 (search results): with [categoriesGroup], the «الفئات» group lists
  /// every category of `GET /categories` as one flat radio list (level 1
  /// first, then level 2, then level 3, no indentation) and picks one as the
  /// single integer `category` of `GET /search`.
  // BACKEND: AVAILABLE GET /search?category=<id> (one integer;
  // `include_children` defaults to true, verified live).
  final bool allCategories;

  static Future<ListingFilters?> open(
    BuildContext context, {
    required ListingFilters initial,
    required ProductSort sort,
    required List<CategoryNode> children,
    int? rootCategoryId,
    String? rootCategoryName,
    int? storeId,
    String? searchQuery,
    bool backendOnly = false,
    bool brandFilter = false,
    bool favoritesStyle = false,
    bool categoriesGroup = false,
    bool allCategories = false,
    bool slideFromBottom = false,
  }) {
    final navigator = Navigator.of(context, rootNavigator: true);
    Widget builder(BuildContext context) => ListingFilterScreen(
      initial: initial,
      sort: sort,
      children: children,
      rootCategoryId: rootCategoryId,
      rootCategoryName: rootCategoryName,
      storeId: storeId,
      searchQuery: searchQuery,
      backendOnly: backendOnly,
      brandFilter: brandFilter,
      favoritesStyle: favoritesStyle,
      categoriesGroup: categoriesGroup,
      allCategories: allCategories,
    );
    // MD-51: Categories opens the filter screen from the bottom up and
    // closes it downward. Other callers keep the platform transition.
    if (slideFromBottom) {
      return navigator.push<ListingFilters>(
        PageRouteBuilder<ListingFilters>(
          fullscreenDialog: true,
          transitionDuration: const Duration(milliseconds: 300),
          reverseTransitionDuration: const Duration(milliseconds: 250),
          pageBuilder: (context, animation, secondaryAnimation) =>
              builder(context),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return SlideTransition(
              position: animation.drive(
                Tween<Offset>(
                  begin: const Offset(0, 1),
                  end: Offset.zero,
                ).chain(CurveTween(curve: Curves.easeOutCubic)),
              ),
              child: child,
            );
          },
        ),
      );
    }
    return navigator.push<ListingFilters>(
      MaterialPageRoute(fullscreenDialog: true, builder: builder),
    );
  }

  @override
  ConsumerState<ListingFilterScreen> createState() =>
      _ListingFilterScreenState();
}

class _ListingFilterScreenState extends ConsumerState<ListingFilterScreen> {
  late ListingFilters _draft = widget.initial;
  FilterGroup? _group;
  bool _more = false;
  int? _liveTotal;
  bool _counting = false;
  Timer? _debounce;
  CancelToken? _countCancel;

  @override
  void initState() {
    super.initState();
    _scheduleCount();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _countCancel?.cancel();
    super.dispose();
  }

  void _setDraft(ListingFilters next) {
    setState(() => _draft = next);
    _scheduleCount();
  }

  void _scheduleCount() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _refreshCount);
  }

  Future<void> _refreshCount() async {
    final min = _draft.minPrice;
    final max = _draft.maxPrice;
    if (min != null && max != null && min > max) {
      setState(() {
        _liveTotal = 0;
        _counting = false;
      });
      return;
    }
    _countCancel?.cancel();
    final cancel = CancelToken();
    _countCancel = cancel;
    setState(() => _counting = true);
    final query = ProductsQuery(
      categoryId: _draft.categoryId ?? widget.rootCategoryId,
      store: widget.storeId?.toString(),
      brandId: _draft.brandId,
      sort: widget.sort,
      minPriceSyp: _draft.minPrice,
      maxPriceSyp: _draft.maxPrice,
      page: 1,
      perPage: 1,
      q: widget.searchQuery,
    );
    final search = widget.searchQuery?.trim().isNotEmpty ?? false;
    final int? total;
    if (search) {
      final result = await ref.read(searchRepositoryProvider).search(query);
      total = switch (result) {
        RepoOk<SearchPage>(:final data) => data.meta.total,
        _ => null,
      };
    } else {
      final result = await ref.read(catalogRepositoryProvider).products(query);
      total = switch (result) {
        RepoOk<ProductPage>(:final data) => data.meta.total,
        _ => null,
      };
    }
    if (!mounted || cancel.isCancelled) return;
    setState(() {
      _counting = false;
      _liveTotal = total;
    });
  }

  @override
  Widget build(BuildContext context) {
    final onSub = _group != null;
    final footerLabel = onSub
        ? CatalogStrings.apply
        : (_counting || _liveTotal == null
              ? CatalogStrings.showResults
              : CatalogStrings.showResultsCount(_liveTotal!));
    return Scaffold(
      backgroundColor: DooryColors.surface,
      body: SafeArea(
        child: Column(
          children: [
            _FilterToolbar(
              title: switch (_group) {
                FilterGroup.price => CatalogStrings.price,
                FilterGroup.category => CatalogStrings.category,
                FilterGroup.categories => CatalogStrings.categories,
                FilterGroup.brand => CatalogStrings.brand,
                _ => CatalogStrings.filter,
              },
              showClear: !onSub,
              onLeading: () {
                if (onSub) {
                  setState(() => _group = null);
                } else {
                  Navigator.of(context).pop();
                }
              },
              onClear: onSub ? null : () => _setDraft(ListingFilters.empty),
            ),
            Expanded(child: onSub ? _buildSubPage() : _buildRoot()),
            _FilterFooter(
              label: footerLabel,
              enabled:
                  onSub ||
                  (!_counting && (_liveTotal == null || _liveTotal! > 0)),
              onPressed: () {
                if (onSub) {
                  setState(() => _group = null);
                  return;
                }
                Navigator.of(context).pop(_draft);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRoot() {
    final groups = <_GroupRowData>[
      _GroupRowData(
        group: FilterGroup.price,
        title: CatalogStrings.price,
        supported: true,
        selected: _draft.hasPrice,
        summary: _priceSummary(),
      ),
      if (widget.categoriesGroup && widget.allCategories)
        _GroupRowData(
          group: FilterGroup.categories,
          title: CatalogStrings.categories,
          supported: true,
          selected: _draft.categoryId != null,
          summary: _pickedCategorySummary(),
        )
      else if (widget.categoriesGroup && widget.children.isNotEmpty)
        _GroupRowData(
          group: FilterGroup.categories,
          title: CatalogStrings.categories,
          supported: true,
          selected: _draft.categoryIds.isNotEmpty,
          summary: _pickedCategoriesSummary(),
        )
      else if (!widget.categoriesGroup && widget.children.isNotEmpty)
        _GroupRowData(
          group: FilterGroup.category,
          title: CatalogStrings.category,
          supported: true,
          selected:
              _draft.categoryId != null &&
              _draft.categoryId != widget.rootCategoryId,
          summary: _categorySummary(),
        ),
      if (!widget.backendOnly)
        const _GroupRowData(
          group: FilterGroup.brand,
          title: CatalogStrings.brand,
          supported: false,
        )
      else if (widget.brandFilter)
        _GroupRowData(
          group: FilterGroup.brand,
          title: CatalogStrings.brand,
          supported: true,
          selected: _draft.brandId != null,
          summary: _draft.brandName,
        ),
    ];
    const extra = <_GroupRowData>[
      _GroupRowData(
        group: FilterGroup.gender,
        title: CatalogStrings.gender,
        supported: false,
      ),
      _GroupRowData(
        group: FilterGroup.promo,
        title: CatalogStrings.promo,
        supported: false,
      ),
      _GroupRowData(
        group: FilterGroup.campaign,
        title: CatalogStrings.campaign,
        supported: false,
      ),
      _GroupRowData(
        group: FilterGroup.size,
        title: CatalogStrings.size,
        supported: false,
      ),
      _GroupRowData(
        group: FilterGroup.color,
        title: CatalogStrings.color,
        supported: false,
      ),
      _GroupRowData(
        group: FilterGroup.discounted,
        title: CatalogStrings.discounted,
        supported: false,
      ),
      _GroupRowData(
        group: FilterGroup.productType,
        title: CatalogStrings.productType,
        supported: false,
      ),
    ];
    return ListView(
      children: [
        for (final row in groups)
          _GroupTile(row: row, onTap: () => setState(() => _group = row.group)),
        // Once tapped, the button goes and only the extra rows stay.
        if (!widget.backendOnly && !_more)
          InkWell(
            key: const ValueKey('filter-more'),
            onTap: () => setState(() => _more = true),
            child: SizedBox(
              height: 56,
              child: Center(
                child: Text(
                  CatalogStrings.moreFilters,
                  style: DooryTypography.labelStrong(context)
                      .copyWith(color: DooryColors.primary, fontSize: 14),
                ),
              ),
            ),
          ),
        if (!widget.backendOnly && _more)
          for (final row in extra) _GroupTile(row: row, onTap: () {}),
        // MD-55: the categories filter has no grey 120 dp block under the rows
        // (the other callers keep it).
        if (!widget.categoriesGroup)
          const ColoredBox(
            color: DooryColors.surfaceSubtle,
            child: SizedBox(height: 120),
          ),
      ],
    );
  }

  Widget _buildSubPage() {
    if (_group == FilterGroup.price) {
      return PriceFilterEditor(
        min: _draft.minPrice,
        max: _draft.maxPrice,
        stacked: widget.favoritesStyle,
        onChanged: (min, max) => _setDraft(
          _draft.copyWith(
            minPrice: min,
            maxPrice: max,
            clearPrice: min == null && max == null,
          ),
        ),
      );
    }
    if (_group == FilterGroup.category) {
      return CategoryFilterEditor(
        rootId: widget.rootCategoryId,
        rootName: widget.rootCategoryName,
        children: widget.children,
        selectedId: _draft.categoryId ?? widget.rootCategoryId,
        onChanged: (id) => _setDraft(_draft.copyWith(categoryId: id)),
      );
    }
    if (_group == FilterGroup.categories && widget.allCategories) {
      return FlatCategoryFilterEditor(
        selectedId: _draft.categoryId,
        onChanged: (id) => _setDraft(
          _draft.copyWith(categoryId: id, clearCategory: id == null),
        ),
      );
    }
    if (_group == FilterGroup.categories) {
      return SubCategoryFilterEditor(
        children: widget.children,
        selected: _draft.categoryIds,
        onChanged: (picks) {
          // One pick is a real `category=` filter. Several cannot be sent
          // yet, so the page's own category stays (the editor says so).
          // BACKEND: MISSING multi-category on GET /products (BACKEND_GAPS.md).
          final single = picks.length == 1 ? picks.first : null;
          _setDraft(
            _draft.copyWith(
              categoryIds: picks,
              categoryId: single,
              clearCategory: single == null,
            ),
          );
        },
      );
    }
    if (_group == FilterGroup.brand) {
      return BrandFilterEditor(
        selectedId: _draft.brandId,
        onChanged: (brand) => _setDraft(
          brand == null
              ? _draft.copyWith(clearBrand: true)
              : _draft.copyWith(brandId: brand.id, brandName: brand.name),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  String? _priceSummary() {
    if (!_draft.hasPrice) return null;
    final min = _draft.minPrice;
    final max = _draft.maxPrice;
    if (min != null && max != null) {
      return '${formatSypDigits(min)} – ${formatSypDigits(max)}';
    }
    if (min != null) return '${formatSypDigits(min)}+';
    return '– ${formatSypDigits(max!)}';
  }

  /// The single picked category's name from the live list (null = «الكل»).
  String? _pickedCategorySummary() {
    final id = _draft.categoryId;
    if (id == null) return null;
    final result = ref.watch(categoriesProvider).valueOrNull;
    final nodes = switch (result) {
      RepoOk<List<CategoryNode>>(:final data) => data,
      RepoUnavailable<List<CategoryNode>>(:final sample) => sample,
      _ => null,
    };
    return nodes == null ? null : findCategoryById(nodes, id)?.name;
  }

  /// The ticked sub-categories' names, in list order (null = «الكل»).
  String? _pickedCategoriesSummary() {
    final names = [
      for (final child in widget.children)
        if (_draft.categoryIds.contains(child.id)) child.name,
    ];
    return names.isEmpty ? null : names.join('، ');
  }

  String? _categorySummary() {
    final id = _draft.categoryId;
    if (id == null || id == widget.rootCategoryId) return null;
    for (final child in widget.children) {
      if (child.id == id) return child.name;
    }
    return widget.rootCategoryName;
  }
}

class _GroupRowData {
  const _GroupRowData({
    required this.group,
    required this.title,
    required this.supported,
    this.selected = false,
    this.summary,
  });

  final FilterGroup group;
  final String title;
  final bool supported;
  final bool selected;
  final String? summary;
}

class _GroupTile extends StatelessWidget {
  const _GroupTile({required this.row, required this.onTap});

  final _GroupRowData row;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        InkWell(
          onTap: row.supported ? onTap : null,
          child: SizedBox(
            height: 56,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 16, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(
                          TextSpan(
                            style: DooryTypography.labelStrong(context)
                                .copyWith(
                                  fontSize: 14,
                                  color: row.supported
                                      ? DooryColors.textPrimary
                                      : DooryColors.textMuted,
                                ),
                            children: [
                              TextSpan(text: row.title),
                              if (row.selected)
                                const TextSpan(
                                  text: ' (1)',
                                  style: TextStyle(color: DooryColors.primary),
                                ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (row.summary != null && row.summary!.isNotEmpty)
                          Text(
                            row.summary!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DooryTypography.cardMeta(context).copyWith(
                              fontSize: 12,
                              color: DooryColors.textMuted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (!row.supported)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: Text(
                        CatalogStrings.unsupported,
                        style: DooryTypography.cardMeta(context)
                            .copyWith(color: DooryColors.textMuted),
                      ),
                    ),
                  const Icon(
                    Icons.chevron_left,
                    size: 16,
                    color: DooryColors.primary,
                  ),
                ],
              ),
            ),
          ),
        ),
        const Divider(height: 1, thickness: 1, color: DooryColors.border),
      ],
    );
  }
}

class _FilterToolbar extends StatelessWidget {
  const _FilterToolbar({
    required this.title,
    required this.onLeading,
    this.showClear = true,
    this.onClear,
  });

  final String title;
  final VoidCallback onLeading;
  final bool showClear;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: DooryColors.surface,
      elevation: 2,
      child: SizedBox(
        height: 56,
        child: Row(
          children: [
            IconButton(
              tooltip: CatalogStrings.close,
              onPressed: onLeading,
              icon: Icon(
                showClear ? Icons.close : Icons.arrow_back,
                size: 24,
                color: DooryColors.textPrimary,
              ),
            ),
            Expanded(
              child: Text(
                title,
                style: DooryTypography.section(context).copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: DooryColors.textPrimary,
                ),
              ),
            ),
            if (showClear)
              TextButton(
                onPressed: onClear,
                child: Text(
                  CatalogStrings.clear,
                  style: DooryTypography.labelStrong(context)
                      .copyWith(color: DooryColors.primary, fontSize: 14),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FilterFooter extends StatelessWidget {
  const _FilterFooter({
    required this.label,
    required this.onPressed,
    required this.enabled,
  });

  final String label;
  final VoidCallback onPressed;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: DooryColors.surface,
      elevation: 8,
      child: SizedBox(
        height: 82,
        child: Padding(
          padding: const EdgeInsetsDirectional.all(16),
          child: SizedBox(
            height: 50,
            width: double.infinity,
            child: FilledButton(
              onPressed: enabled ? onPressed : null,
              style: FilledButton.styleFrom(
                backgroundColor: DooryColors.primary,
                disabledBackgroundColor: DooryColors.border,
                foregroundColor: DooryColors.textOnStrong,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4),
                ),
                textStyle: const TextStyle(
                  fontFamily: DooryTypography.family,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: Text(label),
            ),
          ),
        ),
      ),
    );
  }
}

/// Price fields plus local SYP presets (proposal; not from the server).
class PriceFilterEditor extends StatefulWidget {
  const PriceFilterEditor({
    required this.onChanged,
    this.min,
    this.max,
    this.stacked = false,
    super.key,
  });

  final int? min;
  final int? max;
  final void Function(int? min, int? max) onChanged;

  /// MD-51: fields one above the other with the Favorites sheet's plain
  /// fields, instead of side by side with a «–» between them.
  final bool stacked;

  static const presets = <(int?, int?)>[
    (0, 25000),
    (25000, 50000),
    (50000, 100000),
    (100000, 250000),
    (250000, null),
  ];

  @override
  State<PriceFilterEditor> createState() => _PriceFilterEditorState();
}

class _PriceFilterEditorState extends State<PriceFilterEditor> {
  late final _min = TextEditingController(text: widget.min?.toString() ?? '');
  late final _max = TextEditingController(text: widget.max?.toString() ?? '');

  @override
  void dispose() {
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  int? _parse(String raw) {
    final t = raw.replaceAll(',', '').trim();
    if (t.isEmpty) return null;
    return int.tryParse(t);
  }

  void _emit() => widget.onChanged(_parse(_min.text), _parse(_max.text));

  void _applyPreset(int? min, int? max) {
    _min.text = min?.toString() ?? '';
    _max.text = max?.toString() ?? '';
    _emit();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final min = _parse(_min.text);
    final max = _parse(_max.text);
    final invalid = min != null && max != null && min > max;
    return ListView(
      children: [
        if (widget.stacked)
          Padding(
            // MD-55: 16 dp under the top bar (was 4).
            padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _min,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(_emit),
                  decoration: const InputDecoration(
                    labelText: DooryStrings.minPrice,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _max,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(_emit),
                  decoration: const InputDecoration(
                    labelText: DooryStrings.maxPrice,
                  ),
                ),
              ],
            ),
          )
        else
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: _PriceField(
                    controller: _min,
                    label: CatalogStrings.minPrice,
                    onChanged: (_) {
                      setState(_emit);
                    },
                  ),
                ),
                const Padding(
                  padding: EdgeInsetsDirectional.symmetric(horizontal: 8),
                  child: Text('–'),
                ),
                Expanded(
                  child: _PriceField(
                    controller: _max,
                    label: CatalogStrings.maxPrice,
                    onChanged: (_) {
                      setState(_emit);
                    },
                  ),
                ),
              ],
            ),
          ),
        if (invalid)
          Padding(
            padding: widget.stacked
                ? const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 0)
                : const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 8),
            child: Text(
              DooryStrings.invalidRange,
              style: DooryTypography.label(context)
                  .copyWith(color: DooryColors.danger),
            ),
          ),
        if (widget.stacked) const SizedBox(height: 16),
        const ColoredBox(
          color: DooryColors.surfaceSubtle,
          child: SizedBox(height: 8),
        ),
        for (final preset in PriceFilterEditor.presets) ...[
          InkWell(
            onTap: () => _applyPreset(preset.$1, preset.$2),
            child: SizedBox(
              height: 64,
              child: Padding(
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    _presetLabel(preset.$1, preset.$2),
                    style: DooryTypography.labelStrong(context)
                        .copyWith(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
          ),
          const Divider(height: 1, thickness: 1, color: DooryColors.border),
        ],
      ],
    );
  }

  String _presetLabel(int? min, int? max) {
    if (min != null && max != null) {
      return '${formatSyp(min)} – ${formatSyp(max)}';
    }
    if (min != null) return '${formatSyp(min)}+';
    return formatSyp(max ?? 0);
  }
}

class _PriceField extends StatelessWidget {
  const _PriceField({
    required this.controller,
    required this.label,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        hintText: label,
        hintStyle: const TextStyle(color: DooryColors.textMuted),
        filled: true,
        fillColor: DooryColors.surface,
        contentPadding: const EdgeInsetsDirectional.symmetric(
          horizontal: 12,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: const BorderSide(color: DooryColors.borderControl),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: const BorderSide(color: DooryColors.borderControl),
        ),
      ),
    );
  }
}

class CategoryFilterEditor extends StatelessWidget {
  const CategoryFilterEditor({
    required this.children,
    required this.onChanged,
    this.rootId,
    this.rootName,
    this.selectedId,
    super.key,
  });

  final int? rootId;
  final String? rootName;
  final List<CategoryNode> children;
  final int? selectedId;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    final rows = <(int?, String)>[
      if (rootId != null) (rootId, rootName ?? CatalogStrings.category),
      for (final child in children) (child.id, child.name),
    ];
    return ListView(
      children: [
        for (final row in rows)
          InkWell(
            onTap: () => onChanged(row.$1),
            child: SizedBox(
              height: 56,
              child: Padding(
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Icon(
                      selectedId == row.$1
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off,
                      color: selectedId == row.$1
                          ? DooryColors.primary
                          : DooryColors.border,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        row.$2,
                        style: DooryTypography.body(context).copyWith(
                          fontSize: 14,
                          color: DooryColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// MD-55: the «الفئات» group. «الكل» (the category the shopper entered) and
/// one checkbox per direct sub-category of it, several can be ticked.
///
/// BACKEND: AVAILABLE one sub-category → `GET /products?category=<id>`
/// (`include_children` defaults to true, so its own children come too).
// BACKEND: MISSING more than one category in one request. Live probe:
// `category=15,16` returned only category 15's products, `category[]=`
// matched id 1, `category=15&category=16` only the last, and `categories[]=`
// `categories=` / `category_ids=` are ignored (whole catalog). Two or more
// ticks therefore fall back to the page's own category, and the editor says
// so; nothing is merged on the device. Needs BACKEND_GAPS.md §MD-55.
class SubCategoryFilterEditor extends StatelessWidget {
  const SubCategoryFilterEditor({
    required this.children,
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final List<CategoryNode> children;
  final Set<int> selected;
  final ValueChanged<Set<int>> onChanged;

  void _toggle(int id) {
    final next = {...selected};
    if (!next.remove(id)) next.add(id);
    onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        _CheckRow(
          key: const ValueKey('filter-category-all'),
          title: CatalogStrings.categoriesAll,
          checked: selected.isEmpty,
          onTap: () => onChanged(const {}),
        ),
        for (final child in children)
          _CheckRow(
            key: ValueKey('filter-category-${child.id}'),
            title: child.name,
            checked: selected.contains(child.id),
            onTap: () => _toggle(child.id),
          ),
        if (selected.length > 1)
          Padding(
            key: const ValueKey('filter-category-multi-note'),
            padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.info_outline,
                  size: 18,
                  color: DooryColors.textMuted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    CatalogStrings.categoriesMultiNote,
                    style: DooryTypography.label(context),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// MD-56: the search page's «الفئات» group. All categories of
/// `GET /categories` in one flat list ordered by level (every level-1 first,
/// then level 2, then level 3), no indentation, one radio each; «الكل» clears.
// BACKEND: AVAILABLE GET /search?category=<one id>.
class FlatCategoryFilterEditor extends ConsumerWidget {
  const FlatCategoryFilterEditor({
    required this.onChanged,
    this.selectedId,
    super.key,
  });

  final int? selectedId;

  /// Null = «الكل».
  final ValueChanged<int?> onChanged;

  /// Breadth-first: all roots, then all their children, and so on.
  static List<CategoryNode> byLevel(List<CategoryNode> roots) {
    final out = <CategoryNode>[];
    var level = roots;
    while (level.isNotEmpty) {
      out.addAll(level);
      level = [for (final node in level) ...node.children];
    }
    return out;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(categoriesProvider);
    return categories.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => StatusMessage(
        title: DooryStrings.unavailable,
        actionLabel: DooryStrings.retry,
        onAction: () => ref.invalidate(categoriesProvider),
      ),
      data: (result) {
        final nodes = switch (result) {
          RepoOk<List<CategoryNode>>(:final data) => data,
          RepoUnavailable<List<CategoryNode>>(:final sample) =>
            sample ?? const <CategoryNode>[],
          _ => const <CategoryNode>[],
        };
        if (nodes.isEmpty) {
          return StatusMessage(
            title: result is RepoRejected<List<CategoryNode>>
                ? result.message
                : DooryStrings.unavailable,
            actionLabel: DooryStrings.retry,
            onAction: () => ref.invalidate(categoriesProvider),
          );
        }
        return ListView(
          children: [
            _CheckRow(
              key: const ValueKey('filter-category-all'),
              title: CatalogStrings.categoriesAll,
              checked: selectedId == null,
              radio: true,
              onTap: () => onChanged(null),
            ),
            for (final node in byLevel(nodes))
              _CheckRow(
                key: ValueKey('filter-category-${node.id}'),
                title: node.name,
                checked: selectedId == node.id,
                radio: true,
                onTap: () => onChanged(node.id),
              ),
          ],
        );
      },
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({
    required this.title,
    required this.checked,
    required this.onTap,
    this.radio = false,
    super.key,
  });

  final String title;
  final bool checked;
  final VoidCallback onTap;

  /// A single-choice row (radio icon) instead of a checkbox.
  final bool radio;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      checked: checked,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 16,
              vertical: 8,
            ),
            child: Row(
              children: [
                Icon(
                  radio
                      ? (checked
                            ? Icons.radio_button_checked
                            : Icons.radio_button_off)
                      : (checked
                            ? Icons.check_box
                            : Icons.check_box_outline_blank),
                  color: checked ? DooryColors.primary : DooryColors.border,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: DooryTypography.body(context)
                        .copyWith(fontSize: 14, color: DooryColors.textPrimary),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Brands for the «الماركة» filter: `GET /brands` (one page, server caps at
/// 60). The listing itself filters with `brand_id`.
final filterBrandsProvider = FutureProvider.autoDispose<List<BrandTile>>((
  ref,
) async {
  final result = await ref.read(catalogRepositoryProvider).brands(perPage: 60);
  return switch (result) {
    RepoOk<BrandPage>(:final data) => data.items,
    _ => throw StateError('brands unavailable'),
  };
});

class BrandFilterEditor extends ConsumerWidget {
  const BrandFilterEditor({
    required this.onChanged,
    this.selectedId,
    super.key,
  });

  final int? selectedId;

  /// Null = «كل الماركات».
  final ValueChanged<BrandTile?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brands = ref.watch(filterBrandsProvider);
    return brands.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => StatusMessage(
        title: DooryStrings.unavailable,
        actionLabel: DooryStrings.retry,
        onAction: () => ref.invalidate(filterBrandsProvider),
      ),
      data: (items) {
        final rows = <(BrandTile?, String)>[
          (null, CatalogStrings.allBrands),
          for (final brand in items) (brand, brand.name),
        ];
        return ListView(
          children: [
            for (final row in rows)
              InkWell(
                onTap: () => onChanged(row.$1),
                child: SizedBox(
                  height: 56,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: 16,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          selectedId == row.$1?.id
                              ? Icons.radio_button_checked
                              : Icons.radio_button_off,
                          color: selectedId == row.$1?.id
                              ? DooryColors.primary
                              : DooryColors.border,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            row.$2,
                            style: DooryTypography.body(context).copyWith(
                              fontSize: 14,
                              color: DooryColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

Future<ListingFilters?> showPriceFilterSheet(
  BuildContext context, {
  required ListingFilters initial,
  bool favoritesStyle = false,
}) {
  // MD-51: Categories uses the Favorites price sheet's look and order.
  if (favoritesStyle) {
    return showModalBottomSheet<ListingFilters>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _FavoritesStylePriceSheet(initial: initial),
    );
  }
  var draft = initial;
  return showModalBottomSheet<ListingFilters>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: DooryColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
    ),
    builder: (context) {
      return SafeArea(
        child: SizedBox(
          height: 420,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        CatalogStrings.price,
                        style: DooryTypography.section(
                          context,
                        ).copyWith(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(context, draft),
                      child: Text(
                        CatalogStrings.apply,
                        style: const TextStyle(color: DooryColors.primary),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: PriceFilterEditor(
                  min: draft.minPrice,
                  max: draft.maxPrice,
                  onChanged: (min, max) => draft = draft.copyWith(
                    minPrice: min,
                    maxPrice: max,
                    clearPrice: min == null && max == null,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

Future<ListingFilters?> showCategoryFilterSheet(
  BuildContext context, {
  required ListingFilters initial,
  required List<CategoryNode> children,
  int? rootCategoryId,
  String? rootCategoryName,
}) {
  var draft = initial;
  return showModalBottomSheet<ListingFilters>(
    context: context,
    useRootNavigator: true,
    backgroundColor: DooryColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
    ),
    builder: (context) {
      return SafeArea(
        child: SizedBox(
          height: 360,
          child: StatefulBuilder(
            builder: (context, setSheet) {
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.all(16),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            CatalogStrings.category,
                            style: DooryTypography.section(context).copyWith(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(context, draft),
                          child: const Text(
                            CatalogStrings.apply,
                            style: TextStyle(color: DooryColors.primary),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: CategoryFilterEditor(
                      rootId: rootCategoryId,
                      rootName: rootCategoryName,
                      children: children,
                      selectedId: draft.categoryId ?? rootCategoryId,
                      onChanged: (id) => setSheet(
                        () => draft = draft.copyWith(categoryId: id),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      );
    },
  );
}

/// MD-51: the categories «السعر» sheet, laid out like the Favorites price
/// sheet (`showPriceSheet(presets: true)`): title, «من», «إلى» under it, a
/// full-width «تطبيق», «مسح», then the preset ranges. It still returns
/// [ListingFilters] with only the price changed, so the other filters stay.
class _FavoritesStylePriceSheet extends StatefulWidget {
  const _FavoritesStylePriceSheet({required this.initial});

  final ListingFilters initial;

  @override
  State<_FavoritesStylePriceSheet> createState() =>
      _FavoritesStylePriceSheetState();
}

class _FavoritesStylePriceSheetState extends State<_FavoritesStylePriceSheet> {
  late final TextEditingController _min = TextEditingController(
    text: widget.initial.minPrice?.toString() ?? '',
  );
  late final TextEditingController _max = TextEditingController(
    text: widget.initial.maxPrice?.toString() ?? '',
  );
  String? _error;

  @override
  void dispose() {
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  int? _parse(String raw) {
    final t = raw.replaceAll(',', '').trim();
    if (t.isEmpty) return null;
    return int.tryParse(t);
  }

  void _apply() {
    final minRaw = _min.text.replaceAll(',', '').trim();
    final maxRaw = _max.text.replaceAll(',', '').trim();
    final min = _parse(_min.text);
    final max = _parse(_max.text);
    if (minRaw.isNotEmpty && min == null) return;
    if (maxRaw.isNotEmpty && max == null) return;
    if (min != null && max != null && min > max) {
      setState(() => _error = DooryStrings.invalidRange);
      return;
    }
    Navigator.of(context).pop(
      widget.initial.copyWith(
        minPrice: min,
        maxPrice: max,
        clearPrice: min == null && max == null,
      ),
    );
  }

  /// «مسح» removes the price range only; the other filters stay.
  void _clear() {
    Navigator.of(context).pop(widget.initial.copyWith(clearPrice: true));
  }

  /// A preset fills the two fields; «تطبيق» then applies it.
  void _applyPreset(int? min, int? max) {
    setState(() {
      _min.text = min?.toString() ?? '';
      _max.text = max?.toString() ?? '';
      _error = null;
    });
  }

  String _presetLabel(int? min, int? max) {
    if (min != null && max != null) {
      return '${formatSyp(min)} – ${formatSyp(max)}';
    }
    if (min != null) return '${formatSyp(min)}+';
    return formatSyp(max ?? 0);
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return SingleChildScrollView(
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(16, 0, 16, 16 + bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              DooryStrings.priceFilter,
              style: DooryTypography.section(context),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _min,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: DooryStrings.minPrice,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _max,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: DooryStrings.maxPrice,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: DooryTypography.label(context)
                    .copyWith(color: DooryTokens.of(context).danger),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _apply,
              child: const Text(DooryStrings.apply),
            ),
            TextButton(
              onPressed: _clear,
              child: const Text(DooryStrings.clear),
            ),
            const SizedBox(height: 8),
            const ColoredBox(
              color: DooryColors.surfaceSubtle,
              child: SizedBox(height: 8),
            ),
            for (final preset in PriceFilterEditor.presets) ...[
              InkWell(
                key: ValueKey(
                  'price-preset-${preset.$1 ?? ''}-${preset.$2 ?? ''}',
                ),
                onTap: () => _applyPreset(preset.$1, preset.$2),
                child: SizedBox(
                  height: 64,
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      _presetLabel(preset.$1, preset.$2),
                      style: DooryTypography.labelStrong(context)
                          .copyWith(fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
              const Divider(height: 1, thickness: 1, color: DooryColors.border),
            ],
          ],
        ),
      ),
    );
  }
}
