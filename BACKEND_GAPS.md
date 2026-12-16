# BACKEND_GAPS — product page (MD-43)

MD-43 (10 Dec 2026) removed everything on the product page (`lib/features/product/`)
that the backend cannot serve yet. Each removed part is still in git at the tag
**`with-samples`** (commit `caf9db1`, branch `app-view-test`). This file lists every
removed part, where it was, the backend contract it needs, and how to bring it back.

Restore recipe (all items): read the old code with
`git show with-samples:<path>` (or `git show with-samples:<path> > _agent-tmp/old.dart`),
copy the named widget/function back, wire it to the new endpoint instead of `PdpMock`,
and restore its strings from `git show with-samples:lib/core/l10n/pdp_strings.dart`.
Useful diff: `git diff with-samples -- lib/features/product lib/core/l10n/pdp_strings.dart`.

Old file layout at the tag:

| File at `with-samples` | Removed / changed in MD-43 |
| --- | --- |
| `lib/features/product/pdp_shipping_alerts.dart` | Deleted. `PdpShippingInfoCard`, `_ShippingHeader`, `_CommitmentsSection`, `_CommitmentsSubCard`, `_ReturnRow` removed; `_PaymentChips`, `PdpAlertsCard`, `_PdpAlertRow`, `toggleStockWatch`, `_toggle` moved to `lib/features/product/pdp_alerts.dart` (new `PdpPaymentCard` holds the live chips). |
| `lib/features/product/product_screen.dart` | `_DeliveryBlock`, `_AddReviewButton`, city state (`_city`, `city`/`onCity` on `_PdpBody`), camera icon in `_SearchPill`, verified tick + follower fallback in `_SellerBlock`, sample rows in `_CampaignsBlock`. |
| `lib/features/product/pdp_sheets.dart` | `showPdpCitySheet`, `showPdpReturnSheet`, `showPdpAddReviewSheet` + `_AddReviewForm` / `_AddReviewFormState`; `showPdpCampaignSheet` lost its end-time line. |
| `lib/features/product/pdp_mock.dart` | `PdpMock.specialCode`, `campaigns`, `favoritesCount`, `expectedDelivery`, `cities`, `deliveryPartners`, `paymentMessages`, `returnSummary`, `returnPolicy`, `attributes`, `sellerScore`, `sellerFollowers`, `questions`, `questionsTotal`; `PdpCampaign.endsIn`; `otherSellers` cut to one store. |
| `lib/data/models/product_engagement_models.dart` | `ReviewEligibility`, `ReviewLimits`. |
| `lib/data/repositories/product_engagement_repository.dart` | `reviewEligibility(id)`, `submitReview(...)`. |
| `lib/data/repositories/providers.dart` | `productReviewEligibilityProvider`, `deliveryCitiesProvider`. |
| `lib/core/network/api_transport.dart` | Write pattern `^/orders/<uuid>/product-reviews$`. |
| `lib/core/widgets/verified_seller_badge.dart` | The `neutral` parameter (MD-33). The widget itself stays (store page). |
| `test/widget/pdp_md35_test.dart` | Deleted (add-review button tests). |

---

## 1. Shipping and delivery

### 1a. Expected delivery date + city picker
- **Where:** product page, the delivery block under the options (`_DeliveryBlock` in `product_screen.dart`: «التسليم المتوقع» date, «اختر العنوان» city chip, city sheet `showPdpCitySheet` in `pdp_sheets.dart`). City list came from `deliveryCitiesProvider` (`GET /cities`, still available via `metaRepository.cities`).
- **Backend needed:** a per product + city estimate on `GET /products/{id}?city_id=` (or `GET /products/{id}/delivery-estimate?city_id=`): `delivery_estimate {min_days:int, max_days:int, label_ar:string}`. Today `buyer_delivery_rows` is placeholder text only.
- **Restore:** `git show with-samples:lib/features/product/product_screen.dart` → `_DeliveryBlock`, `_ProductScreenState._city`, `_PdpBody.city/onCity`; `git show with-samples:lib/features/product/pdp_sheets.dart` → `showPdpCitySheet`; `git show with-samples:lib/data/repositories/providers.dart` → `deliveryCitiesProvider`; strings `PdpStrings.expectedDelivery`, `chooseCity`, `deliverTo` in `pdp_strings.dart`; sample `PdpMock.expectedDelivery`, `PdpMock.cities`.

### 1b. Fast delivery («توصيل سريع من متاجر قريبة»)
- **Where:** the shipping card header (`_ShippingHeader` in `pdp_shipping_alerts.dart`).
- **Backend needed:** `fast_delivery {eligible:bool, label_ar}` per product + area on `GET /products/{id}`.
- **Restore:** `git show with-samples:lib/features/product/pdp_shipping_alerts.dart` → `PdpShippingInfoCard`, `_ShippingHeader`; strings `PdpStrings.shippingTitle`, `fastDelivery`.

### 1c. Delivery partners
- **Where:** the shipping card (`PdpShippingInfoCard`), list `PdpMock.deliveryPartners`.
- **Backend needed:** `delivery_partners[] {name, logo_url?}` per product/city on `GET /products/{id}`.
- **Restore:** `PdpShippingInfoCard` from `pdp_shipping_alerts.dart` at the tag; `PdpMock.deliveryPartners` from `pdp_mock.dart`; string `PdpStrings.deliveryPartners`.

### 1d. Free-delivery threshold campaign row
- **Where:** «الحملات» block (`_CampaignsBlock` in `product_screen.dart`), sample row `PdpMock.campaigns` («توصيل مجاني للطلبات فوق 150,000 ل.س»).
- **Backend needed:** the store's `free_delivery_threshold_syp` (int) on `GET /products/{id}` → `store` (and on the cart groups).
- **Restore:** `_CampaignsBlock` (the `(PdpMock.campaigns…, true)` rows) from `product_screen.dart`; `PdpMock.campaigns` from `pdp_mock.dart`.

## 2. Doory commitments
- **Where:** shipping card, «التزامات دوري» section (`_CommitmentsSection`, `_CommitmentsSubCard` in `pdp_shipping_alerts.dart`).
- **Backend needed:** CMS/meta text, e.g. `GET /meta` → `buyer_commitments[] {title_ar, body_ar, icon}`.
- **Restore:** `git show with-samples:lib/features/product/pdp_shipping_alerts.dart` → `_CommitmentsSection`, `_CommitmentsSubCard`; strings `PdpStrings.commitmentsTitle`, `safeDelivery`, `inspectOnDelivery` (and their body lines) in `pdp_strings.dart`.

## 3. Return policy
- **Where:** «إرجاع سهل» row (`_ReturnRow` in `pdp_shipping_alerts.dart`) and its sheet `showPdpReturnSheet` (`pdp_sheets.dart`); copy `PdpMock.returnSummary`, `PdpMock.returnPolicy`.
- **Backend needed:** per store `return_policy {days:int, summary_ar, rules_ar[]}` on `GET /products/{id}` → `store` and `GET /stores/{slug}`. Only `POST /orders/{public_id}/return-requests` exists today.
- **Restore:** `_ReturnRow` from `pdp_shipping_alerts.dart`, `showPdpReturnSheet` from `pdp_sheets.dart`, the two `PdpMock` fields, strings `PdpStrings.freeReturn`, `returnPolicyTitle`.

## 4. Campaign end time and campaign list
- **Where:** `_CampaignsBlock` rows and `showPdpCampaignSheet` showed «ينتهي خلال …» (`PdpCampaign.endsIn`, `PdpStrings.endsIn`); sample `PdpMock.specialCode` / `PdpMock.campaigns`. The live `campaign_badge {title, detail, code}` is still shown (strip + one row, hidden when null).
- **Backend needed:** `campaign_badge.ends_at` (ISO 8601) for a countdown; `campaigns[] {title, detail, code?, ends_at?}` for more than one.
- **Restore:** `PdpCampaign.endsIn` + `PdpMock.campaigns` from `pdp_mock.dart`; `_CampaignsBlock` and `showPdpCampaignSheet` from the tag; `PdpStrings.endsIn`.

## 5. Visual search (camera icon)
- **Where:** the search pill in the product page app bar (`_SearchPill` in `product_screen.dart`, `Icons.photo_camera_outlined`, `showNotWired`).
- **Backend needed:** an image search endpoint, e.g. `POST /search/image` (multipart `image`) → same result shape as `GET /search`.
- **Restore:** the `Icon(Icons.photo_camera_outlined …)` child of `_SearchPill` from `git show with-samples:lib/features/product/product_screen.dart`. The search screen's own camera is unchanged.

## 6. Verified-seller tick
- **Where:** seller row (`_SellerBlock` in `product_screen.dart`), `VerifiedSellerBadge(neutral: true)` with key `pdp-seller-verified`.
- **Backend needed:** `store.is_verified` (bool) on `GET /products/{id}` and `GET /stores/{slug}`.
- **Restore:** the `VerifiedSellerBadge(...)` call in `_SellerBlock` and the `neutral` parameter from `git show with-samples:lib/core/widgets/verified_seller_badge.dart`.

## 7. Sample follower count fallback
- **Where:** `_SellerBlock`, small line under «تابع»: `product.storeFollowersCount ?? PdpMock.sellerFollowers` (sample 1200 with a grey badge). The live `store.followers_count` is still shown when present.
- **Backend needed:** nothing new; `store.followers_count` is AVAILABLE. Only demo data lacks it.
- **Restore:** the `?? PdpMock.sellerFollowers` branch in `_SellerBlock`, `PdpMock.sellerFollowers`.

## 8. «أضف تقييمك» (write a review) on the product page
- **Where:** reviews block (`_AddReviewButton` in `product_screen.dart`, key `pdp-add-review`), sheet `showPdpAddReviewSheet` + `_AddReviewForm` (`pdp_sheets.dart`), `productReviewEligibilityProvider`, `ProductEngagementRepository.reviewEligibility` / `submitReview`, models `ReviewEligibility`, `ReviewLimits`, write pattern `/orders/<uuid>/product-reviews` in `api_transport.dart`, tests `test/widget/pdp_md35_test.dart`.
- **Backend:** create is AVAILABLE: `POST /orders/{public_id}/product-reviews {product_id, rating 1–5, comment ≤1000}` (auth). **MISSING:** eligibility for the signed-in buyer, e.g. on `GET /products/{id}`: `review_eligibility {can_review:bool, has_reviewed:bool, order_public_id:string|null}` (or `product_id` on order lines). Without it the button ran on sample eligibility, so it was removed.
- **Restore:** `git show with-samples:lib/features/product/product_screen.dart` → `_AddReviewButton`; `git show with-samples:lib/features/product/pdp_sheets.dart` → `showPdpAddReviewSheet`, `_AddReviewForm`, `_AddReviewFormState`; `git show with-samples:lib/data/models/product_engagement_models.dart` → `ReviewEligibility`, `ReviewLimits`; `git show with-samples:lib/data/repositories/product_engagement_repository.dart` → `reviewEligibility`, `submitReview`; `git show with-samples:lib/data/repositories/providers.dart` → `productReviewEligibilityProvider`; the regex in `authWritePatterns` from `git show with-samples:lib/core/network/api_transport.dart`; tests `git show with-samples:test/widget/pdp_md35_test.dart`.

## 9. Other sellers («البائعون الآخرون») — kept with one placeholder
- **Where:** `_OtherSellersBlock` in `product_screen.dart`, data `PdpMock.otherSellers` (now one store: «بقالية الحي», 9.6, «التسليم: خلال يومين», 45000, grey `SampleBadge.neutral()`). At the tag it had several sample stores.
- **Backend needed:** an offers endpoint for the same product, e.g. `GET /products/{id}/offers` → `data[] {store {id, name, slug, average_rating}, product_id, price_syp, compare_at_syp?, delivery_label_ar}`.
- **Restore (more sample stores):** `git show with-samples:lib/features/product/pdp_mock.dart` → `PdpMock.otherSellers`.

## 10. Sample favourites message in the animated ticker — kept
- **Where:** `_PdpSocialProof` → `SocialProofTicker` in `_TitleBlock` (`product_screen.dart`). Message 1 (live `viewer_activity`) and message 2 «N شخصاً أضافوه إلى المفضلة» using `CardStrings.sampleFavoritesCount` with a grey `SampleBadge.neutral()`. Kept because the animated strip was to stay.
- **Backend needed:** `favorites_count` (int) on `GET /products/{id}` (and on cards).
- **To drop it later:** remove the favourites message from `_PdpSocialProof`; nothing to restore.

## 11. Report this product — wired (reasons enum gap)
- **State:** «الإبلاغ عن هذا المنتج» in `_MoreBlock` now posts `POST /abuse-reports {subject_type:'product', subject_id, reason, details?}` (auth; guest → login) via `ProductEngagementRepository.reportProduct`, sheet `showPdpReportSheet` / `_ReportForm` in `pdp_sheets.dart`, allow-listed in `authWriteAllowlist`. Limits `ReportLimits` (reason ≤120, details ≤2000).
- **Gap:** the backend has no reasons enum; `reason` is free text. The six reasons are client-side (`PdpStrings.reportReasons`). Needed: `GET /abuse-reports/reasons?subject_type=product` → `[{code, label_ar}]`, and `reason` validated as one of those codes.
- **Restore of the old placeholder:** not needed (at the tag it was `showNotWired(context, feature: ShopStrings.reportFeature)`).

---

# Categories and listing — MD-46

MD-46 (11 Dec 2026) checked every sort and filter on the category pages (landing, rail
page, subcategory tiles, product listing) against the backend and removed what it cannot
serve. Restore from tag **`with-samples`** (commit `caf9db1`; `git show with-samples:<path>`).

## What the backend accepts (live `https://doory.elogyc.com/api/v1`, 11 Dec 2026)

| Endpoint | Params that change the result | Notes |
| --- | --- | --- |
| `GET /products` | `category` (id; children included unless `include_children=0`), `store` (id), `brand_id` (int; response echoes `applied_brand_id`), `sort` = `newest` \| `price_asc` \| `price_desc`, `min_price_syp`, `max_price_syp`, `filters` (MD-64: JSON ≤ 4096 bytes, `{"brands":[slug…≤20],"features":[[label,value]…≤24]}`; `{}` returns `filter_options`), `page`, `per_page` (default 20, max 50) | Unknown params (`brand`, `rating`, `in_stock`, `discount`, `q`, `city_id`, `color`…) are **ignored** (same total). 422 for an unknown `sort`, a non-integer `brand_id`, or min > max. |
| `GET /search` | `q` (required) + `sort` (same 3), `category`, `include_children`, `store`, `brand` / `brand_id`, `min_price_syp`, `max_price_syp`, `city_id`, `filters` (MD-64, same as `/products`), `page`, `per_page` | Returns `facets.category\|brand\|store` `{id, count, name, slug}`. No rating, stock, discount or attribute filter. |
| `GET /categories` | none | Flat `{id, name, slug, parent_id, level, breadcrumb, image}` (59 rows live). |
| `GET /brands` | `page`, `per_page` (max 60) | 13 brands on 15 Dec 2026 (was 11) `{id, slug, name, logo_url, product_count}`; no category scope. |

The Laravel copy in `/workspace/m17/be` is older than live (no `brand_id` in `LoadBuyerProducts`); live was used as the truth.

## Kept and wired (categories listing)

Sort «وصل حديثاً» (`newest`), «الأعلى سعراً» (`price_desc`), «الأقل سعراً» (`price_asc`); «السعر» (`min_price_syp`, `max_price_syp`); «الفئة» (`category`); infinite scroll (`page`, `per_page=24`). **Added:** «الماركة» in the filter screen (list from `GET /brands`, `BrandFilterEditor`; MD-64: multi-select in `filters.brands`, every page of `GET /brands`).

## Removed

### M1. Sort rows «الأنسب», «الأكثر مبيعاً», «المفضلة», «الأكثر تقييماً»
- **Was:** greyed «غير مدعوم» rows in the listing sort sheet (`catalogSortRows` in `lib/features/listing/catalog_widgets.dart`, shown by `showSortSheet`, called from `_PinnedHeader` in `lib/features/listing/listing_screen.dart`).
- **Now:** `listing_screen.dart` passes `rows: backendSortRows` (the 3 supported). `catalogSortRows` stays for the store, search and favorites pages.
- **Contract needed:** `sort=relevance` (`/products`; `/search` already ranks), `sort=best_selling` (+ sold count), `sort=favorites` (favorites count), `sort=rating` (average rating).
- **Restore:** `git show with-samples:lib/features/listing/listing_screen.dart` line 252, `showSortSheet(context, state.sort)`: drop the `rows:` argument.

### M2. Filter groups «الجنس», «منتجات ترويجية», «الحملات», «المقاس», «اللون», «مخفّض», «نوع المنتج» and «مزيد من الفلاتر»
- **Was:** `FilterGroup.gender/promo/campaign/size/color/discounted/productType`, the `extra` list and the `filter-more` button in `_ListingFilterScreenState._buildRoot` (`lib/features/listing/listing_filter_screen.dart`), greyed with «غير مدعوم».
- **Now:** the listing opens `ListingFilterScreen.open(..., backendOnly: true, brandFilter: ...)`, which hides them. The code stays for the store page (`store_products_tab.dart`), which still shows the greyed rows.
- **Contract needed:** `gender`, `promo` / `campaign_id`, `size`, `color` (product options), `discounted=1` (or `min_discount`), `product_type`; for facets a `GET /products/facets` or `facets` in `/products`.
- **Restore:** call `ListingFilterScreen.open` in `listing_screen.dart` without `backendOnly` (`git show with-samples:lib/features/listing/listing_screen.dart`, line 258).

### M3. Unsupported «الماركة» row (replaced by the live filter)
- **Was:** `_GroupRowData(group: FilterGroup.brand, supported: false)`; `ListingFilters.brand` (String, never sent).
- **Now (MD-64):** `ListingFilters.brands` (slug + name, up to 20) sent as `filters.brands`; `brand_id` stays only for a brand's own page. Not shown on a brand's own page (`brand:<id>` listings, which reuse `ListingScreen` and so also lost the camera and the unsupported sort rows).
- **Contract gap that remains:** a brand list scoped to the category (today `GET /brands` lists all 11, and a brand with no products in the category gives an empty result; the footer count shows 0). Needs `GET /brands?category={id}` or `facets.brand` on `/products`.

### M4. Camera (visual search) on the search pill of the landing, the rail page and the listing
- **Was:** `showCamera: true` + `onCameraTap: showNotWired(... SearchStrings.visualSearchFeature)` in `DoorySearchField` in `categories_landing_screen.dart` (`CategoriesLandingScreen.build`), `categories_screen.dart` (`_CategoriesScreenState.build`) and `listing_screen.dart` (`_PinnedHeader.build`).
- **Contract needed:** an image-search endpoint (`POST /search/by-image` with a file, returning product cards). See §5 above.
- **Restore:** `git show with-samples:lib/features/categories/categories_landing_screen.dart` line 69 (same for the other two files); add back the `search_strings.dart` import (and `ui_kit.dart` where `showNotWired` is used).

### M5. «جديد» badge on landing cards
- **Was:** `CategoryLandingCard.showNewBadge` (default false, never shown), `_CardPhoto.showNewBadge`, `_NewBadge` in `lib/features/categories/categories_landing_screen.dart`; `DooryStrings.newBadge` in `lib/core/l10n/doory_strings.dart`.
- **Contract needed:** `is_new` (bool) or `badge` on each `GET /categories` row.
- **Restore:** `git show with-samples:lib/features/categories/categories_landing_screen.dart` lines 217–226, 257, 297–300, 349–350, 356–379, and `git show with-samples:lib/core/l10n/doory_strings.dart` for `newBadge`.

## Not removed (not a sort, filter, chip or control) — for a decision
- The offline sample fallback with the «تجريبي» `DemoLabel` (shown only when `GET /categories` or `/products` is unreachable).
- On the listing cards (`ProductCard`, shared with Home and other pages): the sample favourites-count line (`CardStrings.sampleListingFavoritesCount`, needs `favorites_count` on `GET /products`) and the in-card photo swipe from the on-device cache (needs `photos[]` on card payloads).
- Price presets in the price sheet are local shortcuts that fill `min_price_syp` / `max_price_syp`.
- **Store filter:** `store` is accepted by `/products` and `/search`, but no endpoint lists stores (`GET /stores` is 404), so no control was added. Needs `GET /stores` (or `facets.store` on `/products`).

---

# Favorites page — MD-47

MD-47 (12 Dec 2026) removed the experimental / red sample parts of the Favorites page
(`lib/features/favorites/`) that the backend cannot serve. The Favorites files were unchanged
since the snapshot, so every removed part is in git at the tag **`with-samples`** (commit
`caf9db1`, branch `app-view-test`); checked with `git diff caf9db1 -- lib/features/favorites`
before editing (no difference).

Restore recipe: `git show with-samples:<path>` and copy the named block back.

Checked against the latest buyer spec `https://api.dooryy.elogyc.com/docs?buyer-v1.yaml`
(12 Dec 2026): `GET /favorites` → `data[] BuyerProductCard` + `meta`; `BuyerProductCard` has
`store_name`, `brand_id`, `brand_name`, `brand_verified`, `name`, `average_rating`,
`reviews_count`, `price_syp`, `compare_at_syp`, `discount_percent`, `badges`
(`best_price`, `local_product`) and `viewer_activity` (`metric` = `unique_viewers` only,
`count`, `window_hours`). No purchase count, no net-discount field, no photo-review flag.

## F1. «مقترحات لك» section (favorites tab and guest page)
- **Was:** `_forYouSlivers(context, ref, {exclude})` in `lib/features/favorites/favorites_screen.dart`, called at the end of `_FavoritesTabBody` (`..._forYouSlivers(context, ref, exclude: {saved ids})`) and of `_GuestLayout` (`..._forYouSlivers(context, ref)`). It drew the title «مقترحات لك» (`FavoritesStrings.forYou`), the red `UnsupportedTag` (key `fav-for-you-unsupported`), the «عرض الكل» `ViewAllLink` (key `fav-for-you-view-all`, opens `/products?collection=recommended`) and a `ProductGridSliver(items: …, showPurchasedBy: true, swipeImages: true)` of Home cards with the red «اشترى 20 شخصاً هذا المنتج» line. Sample = `recommendedProvider` (`lib/features/search/recommended_shelf.dart`, `GET /products?per_page=10`), saved products left out.
- **Now:** removed from both places; the four imports it alone used (`home_collection.dart`, `nav.dart`, `product_card.dart`, `recommended_shelf.dart`) were dropped from `favorites_screen.dart`. `recommendedProvider`, `ProductCard.showPurchasedBy` and `FavoritesStrings.forYou` stay: the search shelf / collection and the cart's «مقترحات لك» still use them, and the cart section is unchanged.
- **Contract needed:** a personalised recommendations feed for the buyer (or guest), e.g. `GET /favorites/recommendations` or `GET /recommendations?context=favorites` → `data[] BuyerProductCard`. Today `GET /products/{id}/recommendations` is per product only (related / similar / bought_together / also_viewed).
- **Restore:** `git show with-samples:lib/features/favorites/favorites_screen.dart` lines 419–423 (tab call), 429–488 (`_forYouSlivers`), 1006 (guest call), and the imports `core/routing/home_collection.dart`, `core/routing/nav.dart`, `core/widgets/product_card.dart`, `search/recommended_shelf.dart`.

## F2. «اشترى 20 شخصاً هذا المنتج» on favorite rows
- **Was:** `_MissingLine` (key `fav-row-purchased-by`, red, shopping-bag icon) directly under the product name in `_FavoriteRowCardState.build` (`lib/features/favorites/favorite_row_card.dart`), text `CardStrings.purchasedBy(CardStrings.samplePurchasedCount)` (sample 20), with a 2 dp gap above it.
- **Contract needed:** a per-product purchase count on the card, e.g. `purchases_count` / `sold_count` (int) on `BuyerProductCard` (`GET /favorites`). `viewer_activity` is `unique_viewers` (views), not purchases.
- **Restore:** `git show with-samples:lib/features/favorites/favorite_row_card.dart` lines 251–260.

## F3. «خصم صافٍ» line on favorite rows
- **Was:** `const _MissingLine(key: ValueKey('fav-row-net-discount'), icon: Icons.local_offer_outlined, text: CardStrings.netDiscountPlaceholder)`, red, between the rating and the price row, with 4 dp gaps.
- **Contract needed:** a net-discount / promo tag per product, e.g. `net_discount_percent` or `promo_label_ar` on `BuyerProductCard`. `compare_at_syp` and `discount_percent` are the normal discount and are still shown (struck price + «-N%» badge).
- **Restore:** `git show with-samples:lib/features/favorites/favorite_row_card.dart` lines 268–273. `_MissingLine` (lines 609–633 at the tag) served F2 and F3 and was deleted with them.

## F4. Photo-review camera on the rating row — RESTORED in MD-48 (temporary)
- **MD-48 (12 Dec 2026):** put back exactly as it was (`Icons.photo_camera_outlined`, key `fav-row-photo-reviews`, 12 dp, red `backendMissing`, 4 dp gap after the review count, semantic label `CardStrings.photoReviews`) **at Muaz's request**, "for now". It is still a red sample: the backend sends **no** photo-review flag or count (checked in the buyer spec: `BuyerProductCard` has none). Remove it again when Muaz decides, or replace it with the real flag once the contract below exists. The backup of the MD-47 state is `_agent-tmp/md47-before`.
- **Was (before MD-47, and again since MD-48):** `const Icon(Icons.photo_camera_outlined, key: ValueKey('fav-row-photo-reviews'), …)` in red after the review count in `_RatingRow` (`favorite_row_card.dart`), semantic label `CardStrings.photoReviews`.
- **Contract needed:** a photo-review flag or count per product, e.g. `photo_reviews_count` (int) or `has_photo_reviews` (bool) on `BuyerProductCard`.
- **Restore:** `git show with-samples:lib/features/favorites/favorite_row_card.dart` lines 792–802 (the icon and the 4 dp `SizedBox` before it).

## Spacing after the removals
The text column is now seller → name → 4 dp → rating (when `average_rating` is set) → 4 dp → price → 8 dp → `Spacer` → quantity / «إضافة إلى السلة». The card keeps its `minHeight` of the 179 dp photo (plus 8 dp padding), so short rows stay level with the photo and the controls stay at the bottom; nothing is reserved for the removed lines. Image size and layout are unchanged.

## Not removed (Favorites screen, for a decision) — MD-47
- The red notes on the «التنبيهات» and «المتاجر المتابعة» tabs (local-only alerts / follows, store logo missing) are status notes about device-only data, not sample product lines; the task scoped MD-47 to the favorites list and guest page.
- `FavoritesStrings.forYou` is now unused by the Favorites screen but left in `favorites_strings.dart` (harmless, helps a restore).

---

# Favorites page — MD-48

MD-48 (12 Dec 2026), four follow-ups from Muaz. Nothing was removed, so there is nothing to restore except what is noted.

## G1. Rating row always shows
- **Was:** the rating row (`_RatingRow` in `lib/features/favorites/favorite_row_card.dart`) only when `average_rating` was not null.
- **Now:** always; with no rating it reads «0» with five empty stars and no review count (`reviews_count` is ignored without a rating). BACKEND: AVAILABLE (`average_rating`, `reviews_count` on `BuyerProductCard`). Spacing is unchanged: name → 4 dp → rating → 4 dp → price.

## G2. Photo-review camera restored
See F4 above: back at Muaz's request, still **MISSING** on the server (needs `photo_reviews_count` or `has_photo_reviews` on `BuyerProductCard`).

## G3. Price presets in the Favorites price sheet
- `showPriceSheet` (`lib/features/listing/catalog_widgets.dart`) got an optional `presets` flag (default false). Only the Favorites page passes `true`; the search page's call is unchanged.
- With the flag, the sheet shows the same five ranges as the categories filter (`PriceFilterEditor.presets`: 0–25,000, 25,000–50,000, 50,000–100,000, 100,000–250,000, 250,000+), in the same rows (64 dp, bold 14, dividers). A tap fills «من / إلى» like the categories page; «تطبيق» applies it. Filtering stays local on the saved products (`GET /favorites` does accept `min_price_syp` / `max_price_syp`, not wired).
- Still local ("proposal") presets: the server has no price-range list.

## G4. Favorites search
- The search bar (`favorites_filter_bar.dart`) and `applyFavoritesFilter` (`favorites_filter.dart`) stay local: `GET /favorites` has no `q` (BACKEND: MISSING).
- Matching changed: see the MD-48 report. Words match in any order, extra spaces are ignored, Arabic-Indic and Persian digits equal Latin digits, ؤ≈و, ئ≈ي, and a word typed with «ال» also matches without it. Name, brand and store are still the only fields searched.
- The empty search field folds back into the circle only after focus stays away for 400 ms (it used to fold on any blur).

---

# Categories filter — MD-55

MD-55 (13 Dec 2026): the «الفئات» group of the categories filter screen (`ListingFilterScreen`, `c/:slug` routes) shows «الكل» plus a checkbox for each direct sub-category of the entered category. MD-57 (14 Dec 2026): every descendant, flat by depth. MD-58 (15 Dec 2026): single-select radios (the server takes one integer `category`, buyer spec 0.2.1).

## H1. Several categories in one `GET /products` request — BACKEND: MISSING
- **Where:** `SubCategoryFilterEditor` (`listing_filter_screen.dart`; single pick in `ListingFilters.categoryId`, `listing_state.dart`); the request is built in `ListingController._fetch` / `ProductsQuery.toQuery`.
- **Checked:** the buyer spec (`/products`, `/search`: `category` is `type: integer`) and the backend (`BuyerCategoryFilter::categoryIdsFromRequest` reads `$request->query('category')` as one positive int; `BuyerSearchParams` validates `category` as `integer`). Live probe with two leaf categories (15 → 27 products, 16 → 50), `include_children=0`: `category=15,16` → 27 (first id only); `category[]=15&category[]=16` → 2 (read as id 1); `category=15&category=16` → 50 (last one wins); `categories[]=…`, `categories=15,16` and `category_ids=15,16` → 524 (ignored, whole catalog).
- **Interim behaviour:** since MD-58 the group is single-select (radio): the picked sub-category is sent as `category=<id>` (works), «الكل» sends the entered category. The MD-55 multi-pick fallback and its note («اختيار أكثر من فئة غير مدعوم من الخادم بعد…», `CatalogStrings.categoriesMultiNote`) were removed. Nothing is merged on the device.
- **Contract needed:** `GET /products?category=15,16` (comma list) or `category[]=15&category[]=16`, each id validated as a positive integer (max e.g. 20), results = products in any of them (plus their descendants unless `include_children=0`); same on `GET /search`. The response meta should stay the normal page meta.
- **Restore / wire:** make `ProductsQuery` carry a `categoryIds` list and write it in `toQuery`; give `ListingFilters` a set of ids again and turn `SubCategoryFilterEditor` back into checkboxes (`radio: false`, see the MD-55 version in commit `eee9c59`).

---

# Search results filter — MD-56

MD-56 (13 Dec 2026): the search results page (`SearchScreen`, opened from the top search bar) uses the categories filter screen (`ListingFilterScreen` with `allCategories: true`: «السعر», «الفئات» flat single pick, «الماركة»). Its sort sheet now lists only what `GET /search` accepts.

## J1. Sort rows «الأنسب», «الأكثر مبيعاً», «المفضلة», «الأكثر تقييماً» on `GET /search` — BACKEND: MISSING
- **Was:** the search sort sheet showed all of `catalogSortRows` (`lib/features/listing/catalog_widgets.dart`) from `_FilterBar` in `lib/features/search/search_screen.dart`, including these four rows.
- **Now:** `_FilterBar` calls `showSortSheet(context, state.sort, rows: backendSortRows)`, so only «وصل حديثاً» (`newest`), «الأعلى سعراً» (`price_desc`) and «الأقل سعراً» (`price_asc`) remain.
- **Checked:** live probe on `GET /search?q=…` (13 Dec 2026): `sort=relevance` and `sort=best_selling` → 422; favorites and rating sorts are not in the accepted enum either (backend: `BuyerCatalogListParams` validates `sort` with `Rule::in(['newest', 'price_asc', 'price_desc'])`, and the OpenAPI enums in `app/OpenApi/CatalogPaths.php` list the same 3). `GET /products` has the same 3 (see M1 above).
- **Contract needed:** extend the `sort` enum on `GET /search` (and `GET /products`, so the categories listing can restore M1) to `newest|price_asc|price_desc|relevance|best_selling|most_favorited|top_rated`, keeping `newest` the default on `/products`:
  - `relevance`: text-match score for `q` (name > brand > store, exact word before prefix), ties by `newest`; on `/products` (no `q`) fall back to `newest` or a curated rank.
  - `best_selling`: completed-order units over a stated window (e.g. last 30 days) descending, ties by `newest`; optionally expose `sold_count` on the card.
  - `most_favorited`: number of buyers who saved the product, descending (`favorites_count` on the card).
  - `top_rated`: average rating descending, products with fewer than N reviews (e.g. 3) after rated ones, ties by `reviews_count` descending.
  - Unknown values should stay a 422; page meta unchanged.
- **Restore / wire:** add the values to `ProductSort` → query mapping, then in `search_screen.dart` `_FilterBar` drop `rows: backendSortRows` (or pass a list with the newly supported rows), and remove the `BACKEND` note in the `_FilterBar` doc comment.

---

# Product cards — MD-59

MD-59 (15 Dec 2026): every `ProductCard` (`lib/core/widgets/product_card.dart`: categories listing, search results, home shelves and feed, collections, similar products, store home/products, favorites-store grid, cart «مقترحات لك») shows only `BuyerProductCard` fields (buyer spec 0.2.1). Checked against the spec: `BuyerProductCard` has no favourites/likes count, no add-to-cart count, no sold/purchase count, no net-discount or promo tag, no subscriber («Plus») price, no photo-review flag. The product page is untouched. Favorites / alert / history rows were already cleaned in MD-47/MD-58. Restore source for everything below: `git show 849b958:lib/core/widgets/product_card.dart` (or `_agent-tmp/md59-before/lib_core_widgets_product_card.dart`, lines 510–622).

## K1. Favourites count line («1.2 ألف» + filled heart) — removed
- **Was:** `_FavoritesCountLine` (key `card-favorites-count`) under the title, only with `ProductCard.showFavorites` (categories listing and cart «مقترحات لك»); `favoritesCount` from the payload or the red sample `CardStrings.sampleListingFavoritesCount` (1247). The server never sends a count on cards, so it was always the sample.
- **Now:** its slot shows `viewer_activity` (K4). `showFavorites` / `sampleListingFavoritesCount` were deleted.
- **Contract needed:** `favorites_count` (int) on `BuyerProductCard`.

## K2. «اشترى 20 شخصاً هذا المنتج» (purchased-by) and the add-to-cart counter («وضع 64 من الأشخاص هذا…») — removed
- **Was:** `_PurchasedByLine` (key `card-purchased-by`, red, `CardStrings.purchasedBy(CardStrings.samplePurchasedCount)`) with `ProductCard.showPurchasedBy` / `ProductGridSliver.showPurchasedBy` (no caller since MD-47). The «وضع 64 من الأشخاص هذا…» cart line in Bahaa's reference image is not in the Flutter code (no string or widget for it in `lib/`); it is the same kind of sample counter and is not in the spec.
- **Now:** gone; the `viewer_activity` line (K4) takes that place when the server sends it. `showPurchasedBy`, `samplePurchasedCount` and `CardStrings.purchasedBy` were deleted.
- **Contract needed:** `purchases_count` / `sold_count` and/or `in_carts_count` (int, with a window) on `BuyerProductCard`. `viewer_activity.metric` is only `unique_viewers`.

## K3. «خصم صافي 20%» tag and «لمشتركي Plus» — removed
- **Was:** `_NetDiscountLine` — the red placeholder «خصم صافٍ» (`CardStrings.netDiscountPlaceholder` / `netDiscount(percent)`) on every card between the rating and the price. «لمشتركي Plus» from the reference image has no widget or string in `lib/` and no field in the spec.
- **Now:** gone (`netDiscountPlaceholder` / `netDiscount` deleted). The real discount stays: `compare_at_syp` (struck old price) and `discount_percent` (the «-20%» chip).
- **Contract needed:** `net_discount_percent` or `promo_label_ar`, and a subscriber price (e.g. `plus_price_syp`) on `BuyerProductCard`, if wanted.

## K4. View count from `viewer_activity` — BACKEND: AVAILABLE
- `_ViewersLine` (key `card-viewers`, eye icon): «‎{count} شاهدوه خلال {window_hours} ساعة» (`CardStrings.cardViewers`, count via `formatCompactCount`, e.g. «1.2 ألف»), directly under the title, above the rating.
- Null `viewer_activity` → no line. Grids and shelves (`ProductGridSliver`, `ProductShelf`, home `HomeRail`, store «الأكثر مبيعاً») reserve the 14 dp row only when one of their cards has `viewer_activity` (`ProductCardMetrics.anyViewers`); otherwise cards use the short text block (78 dp at 1× instead of 94). Live `GET /products` (15 Dec 2026): 1 of 200 cards sends `viewer_activity`.

## K5. Badges «أفضل سعر» / «منتج محلي» — BACKEND: AVAILABLE
- Spec `BuyerProductBadge`: `code` ∈ `best_price`, `local_product` + `label` (live: «أفضل سعر», «منتج محلي»; 23 of 200 cards send badges).
- Now on every card: top-right of the photo (RTL start), stacked, «أفضل سعر» orange (`DooryColors.primary`), others dark (`surfaceInverse`), white text; keys `card-badge-0`, `card-badge-1`. Before MD-59 only the first badge showed, bottom-start, on a white chip. Empty `badges` → nothing. The card DTO keeps only `badges[].label` (`badgeLabelsFromJson`), so the colour keys on the label; keeping `code` would need a DTO change + build_runner.

## Kept
Image, brand (bold) + name, verified tick, store, heart (`is_favorited`), rating + review count (hidden when 0/null, MD-58), photo-review camera (red, BACKEND: MISSING, MD-48), price, «-N%» chip, struck old price, sold-out / not purchasable status, «إضافة إلى السلة».


## MD-64 (15 Dec 2026): multi-brand and feature filters — AVAILABLE

- **Multi-brand: AVAILABLE.** `filters={"brands":[slug,…]}` on `GET /products` and `GET /search` (up to 20 active slugs; 21 → 422 `filters.brands must not have more than 20 items`; integer ids → 422; unknown slug → 0 results; malformed JSON → 422). Live GET checks: `/products` الشام 51 + نور 50 → both 101 (25/25 on the page); `/search?q=زيت` الشام 8 + نور 4 → 12; with `category=1` → 1. The app sends slugs from `GET /brands`; `brand_id` is kept only for a brand's own page.
- **Feature filters: AVAILABLE.** `filters.features` = `[[label, value], …]` (up to 24 pairs; 25 → 422; a non-pair → 422). Live GET checks (category بقالة): الخامة=طبيعية 266, الخامة=قطن 14, both 280 (values of one label OR); طبيعية + الوزن=1 كغ 266, طبيعية + الحجم=750 مل 0 (distinct labels AND). Same on `/search?q=زيت`: 58 + 4 → 62.
- **`filter_options`: AVAILABLE, but the data is thin.** Returned only when `filters` is sent (`{}` is enough), `[{label, values[]}]`, «before feature selection and pagination» (verified: picking a feature leaves the options as they were). It never includes brands. Live today: almost every label has one value (الخامة: طبيعية/قطن is the only multi-value group), some values are test data (`الباركود`, `الطراز` «MH-2300 Dual Orbit», `المواصفات` «لذيذ جدا»), القرطاسية والمكتب and مستلزمات الحيوانات الأليفة return none. The app shows exactly what comes back (no hardcoded label or value).
- **App:** listing page 1 sends `filters={}` (or the picks) and keeps `filter_options`; the filter screen's live count sends the draft with `filters` and refreshes the groups. Category, search and store pages all show the feature groups (the store page still shows «الماركة» as unsupported).
- **Still missing:** a brand list scoped to the listing (brands are not in `filter_options`; `GET /brands` is global); counts per value in `filter_options`; a stable sort or key for labels (they come back alphabetical).
- **MD-64 item 1 (brand list):** the client read only page 1 of `GET /brands` (`per_page=60`, the server max), so brands past 60 were never listed, and each row was a fixed 56 dp so a long or enlarged name overflowed it. Now every page is read (up to 20) and rows grow with the name.

