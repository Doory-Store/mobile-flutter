import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/favorites_strings.dart';
import '../../core/theme/doory_colors.dart';
import '../../data/models/product_query.dart';
import '../listing/catalog_widgets.dart';

/// The three sorts the Favorites page supports (all local).
const favoritesSortRows = <CatalogSortRow>[
  CatalogSortRow(label: FavoritesStrings.sortNewest, sort: ProductSort.newest),
  CatalogSortRow(
    label: FavoritesStrings.sortPriceLow,
    sort: ProductSort.priceAsc,
  ),
  CatalogSortRow(
    label: FavoritesStrings.sortPriceHigh,
    sort: ProductSort.priceDesc,
  ),
];

String favoritesSortLabel(ProductSort sort) => switch (sort) {
  ProductSort.newest => FavoritesStrings.chipSort,
  ProductSort.priceAsc => FavoritesStrings.sortPriceLow,
  ProductSort.priceDesc => FavoritesStrings.sortPriceHigh,
};

/// White 60 dp bar: a search circle that opens into a 200 dp field, then
/// «السعر», «الفئة», «الترتيب». Scrolls sideways when too wide.
class FavoritesFilterBar extends StatefulWidget {
  const FavoritesFilterBar({
    required this.query,
    required this.onQuery,
    required this.priceLabel,
    required this.categoryLabel,
    required this.sort,
    required this.onPrice,
    required this.onCategory,
    required this.onSort,
    super.key,
  });

  final String query;
  final ValueChanged<String> onQuery;

  /// Null shows «السعر» / «الفئة» (inactive chip).
  final String? priceLabel;
  final String? categoryLabel;
  final ProductSort sort;
  final VoidCallback onPrice;
  final VoidCallback onCategory;
  final VoidCallback onSort;

  static const height = 60.0;

  @override
  State<FavoritesFilterBar> createState() => _FavoritesFilterBarState();
}

class _FavoritesFilterBarState extends State<FavoritesFilterBar> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.query,
  );
  final _focus = FocusNode();
  late bool _open = widget.query.isNotEmpty;
  Timer? _debounce;
  Timer? _fold;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      // The field stays open while it has text. With no text it folds back
      // into the circle only when focus stays away for a moment: the keyboard
      // and the focus system hand focus over for a frame or two (MD-48).
      _fold?.cancel();
      if (!_focus.hasFocus && _controller.text.isEmpty && _open) {
        _fold = Timer(const Duration(milliseconds: 400), () {
          if (mounted && !_focus.hasFocus && _controller.text.isEmpty) {
            setState(() => _open = false);
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _fold?.cancel();
    _debounce?.cancel();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _changed(String value) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 200),
      () => widget.onQuery(value),
    );
  }

  void _close() {
    _debounce?.cancel();
    _controller.clear();
    widget.onQuery('');
    _focus.unfocus();
    setState(() => _open = false);
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: DooryColors.surface,
        border: Border(bottom: BorderSide(color: DooryColors.border)),
      ),
      child: SizedBox(
        height: FavoritesFilterBar.height,
        child: ListView(
          key: const ValueKey('fav-filter-bar'),
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: 12,
            vertical: 12,
          ),
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              width: _open ? 200 : 36,
              height: 36,
              clipBehavior: Clip.hardEdge,
              decoration: const BoxDecoration(),
              child: _open
                  ? OverflowBox(
                      minWidth: 200,
                      maxWidth: 200,
                      alignment: AlignmentDirectional.centerStart,
                      child: _field(),
                    )
                  : _circle(),
            ),
            const SizedBox(width: 8),
            DooryFilterChip(
              key: const ValueKey('fav-chip-price'),
              large: true,
              label: widget.priceLabel ?? FavoritesStrings.chipPrice,
              active: widget.priceLabel != null,
              trailing: Icons.keyboard_arrow_down,
              onTap: widget.onPrice,
            ),
            const SizedBox(width: 8),
            DooryFilterChip(
              key: const ValueKey('fav-chip-category'),
              large: true,
              label: widget.categoryLabel ?? FavoritesStrings.chipCategory,
              active: widget.categoryLabel != null,
              trailing: Icons.keyboard_arrow_down,
              onTap: widget.onCategory,
            ),
            const SizedBox(width: 8),
            DooryFilterChip(
              key: const ValueKey('fav-chip-sort'),
              large: true,
              label: favoritesSortLabel(widget.sort),
              active: widget.sort != ProductSort.newest,
              trailing: Icons.keyboard_arrow_down,
              onTap: widget.onSort,
            ),
          ],
        ),
      ),
    );
  }

  Widget _circle() {
    return Material(
      color: DooryColors.surface,
      shape: const CircleBorder(side: BorderSide(color: DooryColors.border)),
      child: InkWell(
        key: const ValueKey('fav-search-open'),
        customBorder: const CircleBorder(),
        onTap: () {
          setState(() => _open = true);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _focus.requestFocus();
          });
        },
        child: const Tooltip(
          message: FavoritesStrings.searchTooltip,
          child: Center(
            child: Icon(Icons.search, size: 20, color: DooryColors.primary),
          ),
        ),
      ),
    );
  }

  Widget _field() {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: DooryColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: DooryColors.primary),
      ),
      child: Row(
        children: [
          const SizedBox(width: 8),
          const Icon(Icons.search, size: 20, color: DooryColors.primary),
          const SizedBox(width: 4),
          Expanded(
            child: TextField(
              key: const ValueKey('fav-search-field'),
              controller: _controller,
              focusNode: _focus,
              textInputAction: TextInputAction.search,
              onChanged: _changed,
              onSubmitted: (value) {
                _debounce?.cancel();
                widget.onQuery(value);
              },
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 14,
                color: DooryColors.textPrimary,
              ),
              decoration: const InputDecoration(
                isDense: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
                hintText: FavoritesStrings.searchHint,
                hintStyle: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 14,
                  color: DooryColors.textMuted,
                ),
              ),
            ),
          ),
          IconButton(
            key: const ValueKey('fav-search-close'),
            tooltip: FavoritesStrings.clearSearch,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 32, height: 32),
            iconSize: 18,
            onPressed: _close,
            icon: const Icon(Icons.close, color: DooryColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
