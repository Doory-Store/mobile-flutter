import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../data/models/catalog_models.dart';
import 'home_collection.dart';

/// Prefix of the tab that owns [path], or empty when the route sits on Home.
String tabPrefixFrom(String path) {
  const roots = <String>['/categories', '/favorites', '/cart', '/account'];
  for (final root in roots) {
    if (path == root || path.startsWith('$root/')) return root;
  }
  return '';
}

String currentTabPrefix(BuildContext context) {
  return tabPrefixFrom(GoRouterState.of(context).uri.path);
}

/// Opens the product page. The tapped [card] travels as the route `extra`, so
/// browsing history can keep its struck price, discount, and brand (they are
/// not on the detail payload). A deep link has no card.
void pushProduct(BuildContext context, String ref, {ProductCardModel? card}) {
  final prefix = currentTabPrefix(context);
  context.push('$prefix/p/$ref', extra: card);
}

void pushCategory(BuildContext context, String slug) {
  final prefix = currentTabPrefix(context);
  context.push('$prefix/c/$slug');
}

/// Opens the rail page (`CategoriesScreen`) with [slug]'s root selected.
void pushCategoryBrowse(BuildContext context, String slug) {
  final prefix = currentTabPrefix(context);
  context.push('$prefix/browse?root=${Uri.encodeQueryComponent(slug)}');
}

/// Opens the rail page from any tab. `browse` lives only under `/categories`,
/// so this switches to that tab (its landing stays underneath, so back works).
void goCategoryBrowse(BuildContext context, String slug) {
  context.go('/categories/browse?root=${Uri.encodeQueryComponent(slug)}');
}

/// «تسوق حسب الماركة» → one brand's listing (`GET /products?brand_id=`).
/// [logoUrl] rides along so the brand header shows the logo at once.
void pushBrand(BuildContext context, int id, {String? name, String? logoUrl}) {
  final prefix = currentTabPrefix(context);
  final query = {
    if (name != null && name.isNotEmpty) 'name': name,
    if (logoUrl != null && logoUrl.trim().isNotEmpty) 'logo': logoUrl.trim(),
  };
  final uri = Uri(
    path: '$prefix/b/$id',
    queryParameters: query.isEmpty ? null : query,
  );
  context.push(uri.toString());
}

/// «تسوق حسب الماركة» «عرض الكل» → every brand (`GET /brands`).
void pushBrands(BuildContext context) {
  final prefix = currentTabPrefix(context);
  context.push('$prefix/brands');
}

void pushHistory(BuildContext context) {
  final prefix = currentTabPrefix(context);
  context.push('$prefix/history');
}

/// «منتجات مشابهة» for a saved product ([name] is the subtitle,
/// [categoryId] saves a lookup when it is already known).
void pushSimilar(
  BuildContext context,
  int productId, {
  String? name,
  int? categoryId,
}) {
  final prefix = currentTabPrefix(context);
  final query = <String, String>{
    if (name != null && name.isNotEmpty) 'name': name,
    if (categoryId != null) 'cat': '$categoryId',
  };
  final uri = Uri(
    path: '$prefix/products/$productId/similar',
    queryParameters: query.isEmpty ? null : query,
  );
  context.push(uri.toString());
}

void pushStore(BuildContext context, String slug) {
  final prefix = currentTabPrefix(context);
  context.push('$prefix/s/$slug');
}

/// The store's full review list («تعليقات المنتج»).
void pushStoreReviews(BuildContext context, String slug) {
  final prefix = currentTabPrefix(context);
  context.push('$prefix/s/$slug/reviews');
}

void pushCollection(BuildContext context, HomeCollection collection) {
  final prefix = currentTabPrefix(context);
  context.push('$prefix/products?collection=${collection.key}');
}

/// Opens search. [query] runs a search at once (`q`). Without one,
/// [prefill] only puts text in the field (`text`, MD-58: the category
/// page's name), so the shopper sees suggestions and can edit or submit.
void pushSearch(
  BuildContext context, [
  String query = '',
  String prefill = '',
]) {
  final prefix = currentTabPrefix(context);
  final trimmed = query.trim();
  final text = prefill.trim();
  final location = trimmed.isNotEmpty
      ? '$prefix/search?q=${Uri.encodeQueryComponent(trimmed)}'
      : text.isNotEmpty
      ? '$prefix/search?text=${Uri.encodeQueryComponent(text)}'
      : '$prefix/search';
  context.push(location);
}

void replaceSearch(BuildContext context, String query) {
  final prefix = currentTabPrefix(context);
  final trimmed = query.trim();
  final location = trimmed.isEmpty
      ? '$prefix/search'
      : '$prefix/search?q=${Uri.encodeQueryComponent(trimmed)}';
  final current = GoRouterState.of(context).uri;
  final currentQ = current.queryParameters['q'] ?? '';
  if (current.path == '$prefix/search' && currentQ == trimmed) return;
  context.replace(location);
}

void goTabRoot(BuildContext context) {
  final prefix = currentTabPrefix(context);
  context.go(prefix.isEmpty ? '/' : prefix);
}
