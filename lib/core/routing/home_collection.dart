import '../l10n/doory_strings.dart';
import '../l10n/search_strings.dart';

/// Home shelves that open a full listing from «عرض الكل».
///
/// [key] travels in the `collection` query parameter of the `products` route,
/// so a shelf link survives a cold start or a shared deep link.
enum HomeCollection {
  featured('featured', DooryStrings.featured),
  latest('latest', DooryStrings.latest),
  recentlyViewed('recent', DooryStrings.recentlyViewed),

  /// «قطع لك خصيصًا» on the search page: sample data (no personalised feed).
  recommended('recommended', SearchStrings.recommendedTitle);

  const HomeCollection(this.key, this.title);

  final String key;
  final String title;

  static HomeCollection parse(String? raw) {
    for (final collection in values) {
      if (collection.key == raw) return collection;
    }
    return HomeCollection.latest;
  }
}

/// Listing key for the whole catalog: `GET /products` without a category.
const allProductsKey = '*';

/// Listing key for one brand (`GET /products?brand_id=`), e.g. `brand:7`.
const brandListingPrefix = 'brand:';

String brandListingKey(int brandId) => '$brandListingPrefix$brandId';

int? brandIdFromListingKey(String key) {
  if (!key.startsWith(brandListingPrefix)) return null;
  return int.tryParse(key.substring(brandListingPrefix.length));
}
