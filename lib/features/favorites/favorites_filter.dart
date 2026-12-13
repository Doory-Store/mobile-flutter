import '../../data/favorites/favorites_controller.dart';
import '../../data/models/product_query.dart';

/// The Favorites filters. All of them run on the device: `GET /favorites`
/// has sort and price params but no `q` or category, and is not wired.
// BACKEND: MISSING q / category filter on GET /favorites (local filter only)
class FavoritesFilter {
  const FavoritesFilter({
    this.query = '',
    this.minPriceSyp,
    this.maxPriceSyp,
    this.categoryId,
    this.sort = ProductSort.newest,
  });

  final String query;
  final int? minPriceSyp;
  final int? maxPriceSyp;
  final int? categoryId;
  final ProductSort sort;

  bool get hasPrice => minPriceSyp != null || maxPriceSyp != null;

  bool get isActive =>
      query.trim().isNotEmpty ||
      hasPrice ||
      categoryId != null ||
      sort != ProductSort.newest;

  FavoritesFilter copyWith({
    String? query,
    int? Function()? minPriceSyp,
    int? Function()? maxPriceSyp,
    int? Function()? categoryId,
    ProductSort? sort,
  }) {
    return FavoritesFilter(
      query: query ?? this.query,
      minPriceSyp: minPriceSyp == null ? this.minPriceSyp : minPriceSyp(),
      maxPriceSyp: maxPriceSyp == null ? this.maxPriceSyp : maxPriceSyp(),
      categoryId: categoryId == null ? this.categoryId : categoryId(),
      sort: sort ?? this.sort,
    );
  }
}

/// Lower-case, no tashkeel, and one form for ا/أ/إ/آ, ى/ي, ة/ه.
String normalizeArabic(String input) {
  final lower = input.toLowerCase().trim();
  final buffer = StringBuffer();
  for (final rune in lower.runes) {
    // Tashkeel and tatweel.
    if ((rune >= 0x064B && rune <= 0x065F) ||
        rune == 0x0670 ||
        rune == 0x0640) {
      continue;
    }
    switch (rune) {
      case 0x0623 || 0x0625 || 0x0622:
        buffer.writeCharCode(0x0627);
      case 0x0649:
        buffer.writeCharCode(0x064A);
      case 0x0629:
        buffer.writeCharCode(0x0647);
      default:
        buffer.writeCharCode(rune);
    }
  }
  return buffer.toString();
}

/// The search form of a text (MD-48): [normalizeArabic], then Arabic-Indic and
/// Persian digits as Latin ones, ؤ as و, ئ as ي, and runs of spaces as one.
String normalizeSearch(String input) {
  final buffer = StringBuffer();
  for (final rune in normalizeArabic(input).runes) {
    if (rune >= 0x0660 && rune <= 0x0669) {
      buffer.writeCharCode(0x30 + rune - 0x0660);
    } else if (rune >= 0x06F0 && rune <= 0x06F9) {
      buffer.writeCharCode(0x30 + rune - 0x06F0);
    } else if (rune == 0x0624) {
      buffer.writeCharCode(0x0648);
    } else if (rune == 0x0626) {
      buffer.writeCharCode(0x064A);
    } else {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString().trim().split(RegExp(r'\s+')).join(' ');
}

/// The words of a search text, in search form.
List<String> searchTokens(String query) {
  final text = normalizeSearch(query);
  return text.isEmpty ? const [] : text.split(' ');
}

/// The price used for filtering and sorting: [livePrices] when known, else
/// the saved snapshot. Null or ≤ 0 means «no price».
int? favoritePrice(FavoriteEntry entry, Map<int, int> livePrices) {
  final price = livePrices[entry.id] ?? entry.card.priceSyp;
  return price == null || price <= 0 ? null : price;
}

/// Applies [filter] to [entries] (kept newest first by the controller).
/// Search matches name, brand and store, word by word in any order (see
/// [normalizeSearch]); items without a price are hidden by
/// a price filter and go last in both price sorts.
List<FavoriteEntry> applyFavoritesFilter(
  List<FavoriteEntry> entries,
  FavoritesFilter filter, {
  Map<int, int> livePrices = const {},
}) {
  final tokens = searchTokens(filter.query);
  final result = <FavoriteEntry>[
    for (final entry in entries)
      if (_matches(entry, filter, tokens, livePrices)) entry,
  ];
  if (filter.sort != ProductSort.newest) {
    final ascending = filter.sort == ProductSort.priceAsc;
    final order = {for (var i = 0; i < result.length; i++) result[i].id: i};
    result.sort((a, b) {
      final pa = favoritePrice(a, livePrices);
      final pb = favoritePrice(b, livePrices);
      if (pa == null && pb == null) return order[a.id]!.compareTo(order[b.id]!);
      if (pa == null) return 1;
      if (pb == null) return -1;
      final byPrice = ascending ? pa.compareTo(pb) : pb.compareTo(pa);
      return byPrice != 0 ? byPrice : order[a.id]!.compareTo(order[b.id]!);
    });
  }
  return result;
}

bool _matches(
  FavoriteEntry entry,
  FavoritesFilter filter,
  List<String> tokens,
  Map<int, int> livePrices,
) {
  if (filter.categoryId != null && entry.categoryId != filter.categoryId) {
    return false;
  }
  if (filter.hasPrice) {
    final price = favoritePrice(entry, livePrices);
    if (price == null) return false;
    if (filter.minPriceSyp != null && price < filter.minPriceSyp!) return false;
    if (filter.maxPriceSyp != null && price > filter.maxPriceSyp!) return false;
  }
  if (tokens.isNotEmpty) {
    final card = entry.card;
    final haystack = normalizeSearch(
      [card.name, card.brandName ?? '', card.storeName ?? ''].join(' '),
    );
    // Every word must appear somewhere (any order); a word typed with the
    // «ال» article also matches without it.
    for (final token in tokens) {
      final bare = token.length > 3 && token.startsWith('ال')
          ? token.substring(2)
          : token;
      if (!haystack.contains(token) && !haystack.contains(bare)) return false;
    }
  }
  return true;
}
