# Backend hooks (not wired)

Inventory of every place on the product page, search, and tab bar that
would talk to the server once wiring is approved. Nothing here is
connected yet. Live catalog data already in use (product name, photos,
price, options, store, category, rating, description, share URL, search
results) stays as it was.

Tags in the code:

- `// BACKEND: AVAILABLE <endpoint>` — the current buyer API already
  exposes this (`https://doory.elogyc.com/api/v1`, confirmed against
  `GET /products/{id}`, `GET /search`, `GET /search/suggest`,
  `GET /products/{id}/reviews`, `GET /products/{id}/questions`,
  `GET /products/{id}/recommendations`, and `BackEnd/backend/routes/api.php`).
- `// BACKEND: MISSING <what is needed>` — no source in the current API.

Counts of unique hook spots (mock comments that only document the same
spot are listed with it, not counted twice): **24 AVAILABLE**, **10 MISSING**.
The campaign row counts as AVAILABLE; its list-and-countdown part is MISSING.
Raw tag lines in `lib/` are higher (33 AVAILABLE, 16 MISSING) because the
mock data file repeats the tag next to each placeholder.

> **Exception: buyer auth is wired** (MD-12). Sign-in, sign-up, `GET /me`,
> `PATCH /me` and logout call the live API; see "Buyer auth" below.
> **Account data is wired for signed-in buyers** (MD-13): favorites,
> alerts, followed stores, notifications, the cart and recent searches; see
> "Account data (signed in)" below. Guests stay on the device. Rows further
> down that still say "local today" describe the guest behaviour.

## Buyer auth (wired)

Spec: `_agent-tmp/auth-spec/doory-buyer-auth.txt`. Sanctum personal access
token, `Authorization: Bearer <token>`, `Accept-Language: ar`. Probed
unauthenticated only: `GET /me` without a token → 401
`{"message":"Unauthenticated."}`. No real OTP or login was sent.

| Element | Tag | Endpoint / notes |
| --- | --- | --- |
| Request code (phone with fixed +963) | AVAILABLE, wired | `POST /auth/otp {phone: "+9639XXXXXXXX", purpose: "login"}` → 202 `{expires_in}`; the OTP screen counts down from `expires_in` (300 s) and enables «إعادة إرسال الرمز» at 0. Rate limit 3 / 15 min per phone. |
| Verify code (6 digits) and sign-up | AVAILABLE, wired | `POST /auth/otp/verify {phone, code, purpose: "login", referral_code?}` → `{token, token_type, user}`. A buyer account is created on the first verified phone (no separate register call). Optional «رمز الدعوة» field (max 16). |
| `simulation_code` | AVAILABLE (test servers) | Returned while `doory.otp.expose_simulation_code` is on. Auto-filled **only under `kDebugMode`**; release builds ignore it. |
| OTP delivery over WhatsApp | **MISSING** (not live) | WhatsApp is not connected on the server yet, so real buyers get no code. Red note on the OTP screen. |
| Password login | AVAILABLE, wired | `POST /auth/login {phone, password}` → same as verify; wrong credentials → 422 `errors.credentials` (shown under the password field). Needs a password set first in «إعدادات الحساب» (`PATCH /me/credentials`). |
| Leaving login after sign-in | — (app) | After verify / password / Google the session is `signedIn`, then the login route is **replaced** by `next` (or popped back to where it was opened, or `/account`), using the router captured before the request. A sign-in no longer refreshes the router; a signed-in buyer opening `/login` is redirected to `next` or `/account`. |
| Google sign-in | AVAILABLE in the API, **wired in the app**, **server verification MISSING** | `POST /auth/social/google {id_token}` → `{token, token_type, user}` (`user.phone` may be null). App: `google_sign_in` 7.x (`lib/features/auth/google_sign_in_gateway.dart`), needs `GOOGLE_SERVER_CLIENT_ID` (see «Google sign-in setup» below); without it the button is disabled with red «غير مفعّل». Server: see the Google rows below: today it does not verify the token. |
| Apple sign-in | AVAILABLE in the API, not wired | `POST /auth/social/apple`. No Apple SDK in the app (low priority); red «غير مدعوم». |
| Current user / restore | AVAILABLE, wired | `GET /me` at start-up when a token is stored; Account shows name + phone (or email for a Google account with no phone) + logout, or the guest card. |
| Account settings («إعدادات الحساب», `/profile`) | AVAILABLE, wired | Signed-in only. Name `PATCH /me {name}` (max 120). Email `PATCH /me/credentials {email}`; password `PATCH /me/credentials {password}` (8–128, with a confirm field checked in the app). Referral code `GET /referrals/me` (copy). Logout. 422 errors under each field; 429 disables every save button for `Retry-After` s. |
| Logout | AVAILABLE, wired | `POST /auth/logout` → 204 (Account page and settings). The token is cleared locally even when the call fails; the Google account is signed out of the picker too. |
| Current password on password change | **MISSING** | `PATCH /me/credentials` takes no `current_password`: anyone holding the token can change the password or email. Suggest requiring `current_password` when a password is already set (and an OTP otherwise). |
| Email verification | **MISSING** | No verify-email endpoint; the email is saved as typed. Google accounts get a placeholder `social.google.<id>@doory.invalid`, which the app hides. |
| Phone change (`/profile/phone`) | AVAILABLE, wired | `POST /me/phone-change/request-old` (code to the current phone, purpose `phone_change_old`) → 202 `{expires_in}`; `POST /me/phone-change/request-new {phone}` (`phone_change_new`) → 202; `POST /me/phone-change/complete {new_phone, old_code, new_code}` → `{phone}`. Codes depend on WhatsApp delivery (MISSING above); these responses have no `simulation_code`. |
| Add a first phone to a Google account | **MISSING** | Phone change needs the current phone's code; a Google-created buyer has `phone: null`. Red note on the settings page. |
| Sessions list / revoke (`/sessions`) | AVAILABLE, wired | `GET /me/sessions` → `{sessions:[{id, name, last_used_at, created_at, device_label}]}`; `DELETE /me/sessions/{tokenId}` → 204. «هذا الجهاز» is marked by the token id (the part before `|` in the Sanctum token). Revoking it signs out locally without `/auth/logout`. |
| Session device name / `is_current` | **MISSING** | `device_label` is always null (no `device_name` on login) and there is no `is_current` flag. Also, every login deletes the buyer's other tokens, so the list is normally one row. |
| Account deletion | AVAILABLE as a request, wired | `POST /me/data-requests {type: "deletion"}` → 202; the server marks the buyer `deletion_scheduled` (keeps financial records). Red button «حذف الحساب» with a confirm dialog, then logout. If a server has no deletion endpoint the app shows red «غير مدعوم» (`AuthRepository.supportsAccountDeletion`). |
| `DELETE /me` (immediate delete) | **MISSING** | Not in `routes/api.php`. Wanted: `DELETE /me` that deletes / anonymises the buyer and revokes all tokens in one call (the data-request route does not revoke tokens). |
| Data export | AVAILABLE, not wired | `POST /me/data-requests {type: "export"}` returns `artifact_path` (a server path); there is no download URL for the buyer. |
| Referral apply after sign-up | AVAILABLE, not wired | `POST /referrals/apply {referral_code}`; the app sends `referral_code` on OTP verify instead. |
| 401 handling | AVAILABLE | Any 401 for a request that carried the current token clears it and the app becomes a guest (one active token per buyer: a login on another device signs this one out). Account-only pages then redirect to login. |
| 422 / 429 | AVAILABLE | 422 `errors` map shown inline per field (`phone`, `code`, `password`, `email`, `name`, `referral_code`); 429 disables the buttons for `Retry-After` seconds. |
| Token storage | — | `flutter_secure_storage` (Keychain / Keystore), key `doory_token`. Never SharedPreferences, never logged; there is no `LogInterceptor`. The old sample session in SharedPreferences (`doory.mock.session.v1`) is deleted on start. |
| Transport writes | — | Exact allowlist in `api_transport.dart` (`authWriteAllowlist`): POST `/auth/otp`, `/auth/otp/verify`, `/auth/login`, `/auth/social/google`, `/auth/logout`, `/me/phone-change/request-old`, `/me/phone-change/request-new`, `/me/phone-change/complete`, `/me/data-requests`; PATCH `/me`, `/me/credentials`; DELETE `/me/sessions/{numeric id}`. Everything else (incl. query strings) is refused before a request; the rest of the app stays GET-only. |
| Guest gating | — | Browsing, cart and checkout are open to guests. Account-only pages (`/orders`, `/profile` and `/profile/*`, `/addresses` book, `/support/new`, `/sessions`) redirect to `/login?next=<page>` and return there. Alerts, cart and history keep working on the device for guests; signing in merges them into the account (MD-13). **Favorites hearts and follow/unfollow store need an account (MD-14):** a guest's tap writes nothing; `/login?next=<page>&back=1` opens over the page (`requireAccount`, `lib/features/auth/account_gate.dart`), a successful sign-in pops back to the page and then does the tapped action once for the account that signed in (`PendingAccountActions`: add favorite / follow only, never a removal; skipped if the account changed; dropped by a login not opened by a gate; expires after 30 min). Guests see no favorites and no followed stores. |

### Google sign-in setup (needed from Muaz)

The app sends Google's **ID token** to `POST /auth/social/google`. Values are
passed at build time; nothing is committed (placeholders only).

1. **Google Cloud project** (Muaz's account) → APIs & Services → OAuth
   consent screen: set it up (External, app name «دوري», support email).
2. **Web application OAuth client** → Credentials → Create credentials →
   OAuth client ID → *Web application*. Its client ID
   (`<WEB_CLIENT_ID>.apps.googleusercontent.com`) is the app's
   `serverClientId` **and** the audience the backend must check. No
   redirect URIs needed. Build/run with:
   `flutter run --dart-define=GOOGLE_SERVER_CLIENT_ID=<WEB_CLIENT_ID>.apps.googleusercontent.com`
3. **Android OAuth client** → Create credentials → OAuth client ID →
   *Android*: package name `com.doory.doory_mobile`, SHA-1 of the signing
   key. One client per key (debug, and later release / Play App Signing).
   - Debug SHA-1 (Windows):
     `keytool -list -v -keystore "%USERPROFILE%\.android\debug.keystore" -alias androiddebugkey -storepass android -keypass android`
   - SHA-1 of the debug keystore on Muaz's PC (read 2026-11-29): `BD:E6:9D:21:63:F9:D8:9D:D4:FF:01:69:4C:24:F9:FC:3C:C8:A8:72` (it changes if `debug.keystore` is recreated or on another PC).
   - Or all variants: `cd android` then `.\gradlew signingReport`
   - Release builds are currently signed with the debug key
     (`android/app/build.gradle.kts`); when a release keystore exists, add
     its SHA-1 too: `keytool -list -v -keystore <release.jks> -alias <alias>`;
     with Play App Signing also add the SHA-1 from Play Console → App
     integrity.
   The Android client ID itself is not put in the app; Google matches the
   package + SHA-1.
4. **`google-services.json` is NOT needed** (no Firebase; `google_sign_in`
   7.x on Android uses Credential Manager with `serverClientId`).
5. **iOS (skipped, low priority)**: would need an iOS OAuth client,
   `--dart-define=GOOGLE_IOS_CLIENT_ID=...` and the reversed client ID as a
   URL scheme in `ios/Runner/Info.plist`. Until then iOS shows «غير مفعّل».
6. **Backend** (**MISSING**, must be done before Google works for real):
   `App\Domain\Growth\SocialLoginProvisioner` only has a `log` driver
   (`DOORY_SOCIAL_LOGIN_DRIVER`, default `log`): it does **not** verify the
   ID token; it uses `sha256(provider:id_token)` as the Google user id. Every
   new ID token is different, so each Google sign-in would create a **new
   account**, and any string is accepted (no signature check). Any other
   driver value returns 422 `provider: social_login_not_configured` (the app
   shows «تسجيل الدخول عبر Google غير مفعّل على الخادم بعد»). Needed: a
   `google` driver that verifies the token (Google JWKS or
   `google/apiclient` `verifyIdToken`), checks `aud` == the Web client ID
   (e.g. `GOOGLE_CLIENT_ID` env), `iss` ∈ {`accounts.google.com`,
   `https://accounts.google.com`}, `exp`, and uses the `sub` claim as
   `provider_user_id` (optionally `email` / `email_verified` / `name`).

## Account data (signed in) — MD-13

Wired for a signed-in buyer of the live API (`accountUserIdProvider` =
the user id; null for a guest or the no-API sample). Endpoints were read
from `BackEnd/backend` (408f550: `routes/api.php`, controllers, resources)
and each route was confirmed on the live API with an unauthenticated probe
(401 = exists, 404 = missing). No live login and no live write was made.

Rules in the code:

- **Guests stay local.** Device stores are only ever written for a guest;
  server data lives in memory (per-account metadata such as heart-time
  price, cart `public_id`, cart line photos and hidden recent searches use
  `…u<id>` keys, never the guest keys).
- **Per account.** Every account controller watches `accountUserIdProvider`
  and rebuilds when it changes; async results carry a generation and are
  dropped if the account changed meanwhile, so account B never sees A.
- **Logout** → the id becomes null → state goes back to the device store.
  Per-account device extras (`…u<id>`: heart-time prices, cart id, cart
  line photos, option-less cart lines, hidden recent searches) are kept for
  that account's next sign-in and read only with its own id. `GET /home`,
  `GET /products/{id}` and `GET /stores/{slug}` (per-buyer fields with the
  token: recently viewed, is_favorited, is_followed) reload on every
  account change; late failure toasts of a previous account are dropped.
- **Login merge** (also on restore): idempotent server calls, merged items
  leave the guest store, retryable failures (network, 5xx, 429) stay for
  the next sign-in, permanent refusals (404/422/403) are dropped, a 401
  stops the merge.
- **Optimistic UI** with rollback; failures raise a toast
  (`accountNoticeProvider`, shown by the shell); 422 shows the server's
  reason, 429 asks to wait (Retry-After), 401 is the auth interceptor's.
- **Transport allowlist**: only the exact method + path pairs below
  (`authWriteAllowlist` + `authWritePatterns` in `api_transport.dart`).

| Feature | Tag | Endpoints / notes |
| --- | --- | --- |
| Favorites list, heart (PDP, cards, rows), Favorites page | AVAILABLE (wired) | `GET /favorites` (paginated, ≤ 4 × 50), `POST /favorites {product_id}` (201 new / 200 existing), `DELETE /favorites/{product_id}` (204). `FavoriteEntriesController`. |
| Favorites merge on login | AVAILABLE (wired; legacy only since MD-14) | Guests can no longer save favorites or follow stores, so this only migrates device lists saved by earlier builds (`doory.favorites.v2`, `doory.mock.followed-stores.v1`): one `POST /favorites` per item, oldest first, and one follow per slug. Those lists are hidden from guests until then. |
| Bulk favorites sync / id-only list | **MISSING** | Live 404 for `/favorites/sync`, `/favorites/ids`. |
| Heart-time price, favorited date, category on `GET /favorites` | **MISSING** | Kept per account on the device (`doory.favorites.meta.u<id>`); hearts made on another device have none. |
| Price / stock alerts | AVAILABLE (wired) | `GET /product-watches`, `POST /product-watches {product_id, price_drop, back_in_stock}`, `DELETE /product-watches/{product_id}`. `AccountListsController`; PDP rows and the Alerts tab read it through `localIdSetProvider`. Writes are serialized. |
| Change one watch flag | **MISSING** | No `PATCH /product-watches/{id}` (live 405) and `POST` keeps an existing watch unchanged, so the app sends DELETE + POST of the remaining flag (re-creating resets the server's price baseline). If the POST fails after the DELETE the old watch is re-posted. |
| Watches merge on login | AVAILABLE (wired) | Server list read first; each guest watch is sent with the union of guest and server flags. |
| Followed stores (follow / unfollow, list) | AVAILABLE (wired) | `GET /followed-stores`, `POST`/`DELETE /stores/{slug}/follow`. Merge: one `POST` per guest slug not already followed. |
| Stores followed by numeric id only | **MISSING** | The follow route needs the slug; such guest entries stay on the device. |
| Followed-store products («المنتجات») | AVAILABLE (wired) | `GET /followed-stores/products` (first 50) when signed in; guest keeps the public `GET /stores/{slug}` stand-in. |
| Store logo on followed-store rows | **MISSING** | Red note kept. |
| Notifications list, mark read | AVAILABLE (wired) | `GET /notifications` (first 50), `POST /notifications/{id}/read`. Guest keeps the sample list. |
| Unread count, read-all, mark-unread | **MISSING** | Live 404. Count = unread rows in the loaded page; «قراءة الكل» = one POST per unread row. |
| Notification preferences | AVAILABLE, not wired (out of MD-13) | `GET/PATCH /me/notification-preferences`; still the sample. |
| Server cart (signed in) | AVAILABLE (wired) | `POST /carts`, `GET /carts/{public_id}`, `POST /carts/{public_id}/lines`, `PATCH`/`DELETE /carts/{public_id}/lines/{line}`, `POST /carts/{public_id}/coupons`, `DELETE /carts/{public_id}/coupons/{code}`, `POST /carts/{public_id}/attach`. `AccountCartRepository`. |
| Cart merge on login | AVAILABLE (wired) | Guest lines with an option id (or one resolved as below) go into a fresh cart that is then attached (the server merges it into the open cart). Option-less lines move into the account's device list (below). The guest cart ends empty except for lines that failed on the network (kept for the next try). |
| Option id for a draft without one (re-order, card add) | AVAILABLE (wired) | `POST /carts/{id}/lines` requires `product_option_id` (validated `required\|integer`; stock and price live on the option, `BuyerCartLines::add`). There is no default-option rule on the server, but every live product has ≥ 1 option and single-option products expose one «قطعة» option (checked live, `GET /products/{id}` → `options[]`). The app resolves it from `GET /products/{id}`: the option with the same label, else the only option. |
| Cart lines without `product_option_id` | **MISSING** | Not accepted by the server. A signed-in add that still has no option succeeds from the shopper's view: the line is kept on the device for that account (`doory.cart.local.u<id>`, never the guest cart) and shown in the same cart (negative line ids), so totals, badge and checkout include it. Quantity / remove act on it locally. |
| Find the buyer's open cart | **MISSING** | No `GET /carts/me` (live 404 for `/carts/me`, `/me/cart`, `/cart`). The app keeps `public_id` per account; with none it creates and attaches an empty cart (the attach returns the open cart's rotated id, which invalidates the id held by another device until it repeats this). |
| Photo / product slug on cart lines | **MISSING** | Kept per account on the device from the add (`doory.cart.extras.u<id>`). |
| Guest cart on the server (`X-Guest-Key`) | not used (decision) | The guest cart stays on the device and checkout from it is unchanged; no guest key is sent. |
| Checkout / orders | not wired (unchanged) | `POST /checkouts` etc. remain mocks; checkout reads the cart state (server cart when signed in). |
| Recent searches | AVAILABLE (wired) | `GET /search/suggest` without `q` → `recent[]` for the signed-in buyer. |
| Delete / clear recent searches | **MISSING** | Hidden per account on the device only. |
| Suggestions while typing | AVAILABLE (wired) | `GET /search/suggest?q=` (public, Bearer when signed in). |
| «مقترحات لك», «قطع لك خصيصًا», suggested searches | **MISSING** (red samples, unchanged) | No recommendation algorithm on the server. |

Write allowlist (exact):

- POST `/favorites`, `/product-watches`, `/carts`,
  `/stores/{slug}/follow`, `/notifications/{id}/read`,
  `/carts/{uuid}/lines`, `/carts/{uuid}/attach`, `/carts/{uuid}/coupons`
- PATCH `/carts/{uuid}/lines/{id}`
- DELETE `/favorites/{id}`, `/product-watches/{id}`, `/stores/{slug}/follow`,
  `/carts/{uuid}/lines/{id}`, `/carts/{uuid}/coupons/{code}`
  (plus the MD-12 auth / me pairs)

## Product detail page

| Screen / element | Tag | Endpoint or needed data |
| --- | --- | --- |
| Favorite toggle | AVAILABLE (wired for signed-in) | `POST /favorites`, `DELETE /favorites/{product_id}` (auth). Guests: sent to login first, saved after sign-in (MD-14). |
| Add to cart (sticky bar and option sheet) | AVAILABLE (wired for signed-in) | `POST /carts/{public_id}/lines {product_option_id, quantity}`. Guests: the device cart. A product with no option id cannot go into the server cart (toast). |
| Camera icon in the PDP search pill | **MISSING** (removed in MD-43) | Visual / image search endpoint. See BACKEND_GAPS.md §5. |
| Product attributes («ميزات المنتج») | AVAILABLE | `GET /products/{id}` → `buyer_attributes`, `buyer_highlights` (returned, not mapped in `ProductDetailDto`). Mock table is shown. |
| Same-store / similar shelf | AVAILABLE | `GET /products/{id}/recommendations` → `similar`, `related`, `also_viewed`. The same-store shelf from `GET /stores/{slug}` stays live. |
| Gallery badge chip | AVAILABLE | `GET /products/{id}` → `badges[{code,label}]` (returned, not mapped). |
| Orange «رمز خاص لك» strip and campaign row | AVAILABLE (one campaign, live only) / MISSING (list + end time) | `GET /products/{id}` → `campaign_badge {title, detail, code}`; strip + one row, hidden when null. Sample rows and «ينتهي خلال» removed in MD-43 (BACKEND_GAPS.md §1d, §4). |
| Brand name before the title | AVAILABLE | `GET /products/{id}` → `brand_name`, `brand_verified` (returned, not mapped). Store name is shown instead. |
| Social-proof ticker, message 1: «شاهده N شخصاً خلال آخر H ساعة» | AVAILABLE | `GET /products/{id}` → `viewer_activity {count, window_hours}` (now mapped on `ProductDetailModel`). |
| Social-proof ticker, message 2: «N شخصاً أضافوه إلى المفضلة» | **MISSING** (grey sample, kept in MD-43) | No `favorites_count` on `GET /products/{id}`. The shown number is `CardStrings.sampleFavoritesCount` with `SampleBadge.neutral()`. Kept because the animated strip stays (BACKEND_GAPS.md §10). |
| Reviews preview, sheet, and star filter | AVAILABLE | `GET /products/{id}/reviews` and `reviews_distribution` on the product. The list today comes from the mock engagement repository. |
| Write a review | AVAILABLE create / **MISSING** eligibility | `POST /orders/{public_id}/product-reviews` (auth; after delivery). The product-page button was removed in MD-43 (BACKEND_GAPS.md §8). |
| Expected delivery date | **MISSING** (removed in MD-43) | No per product/city estimate. BACKEND_GAPS.md §1a. |
| City picker | removed in MD-43 | `GET /cities` exists, but without an estimate the picker has no purpose. BACKEND_GAPS.md §1a. |
| Delivery partners | **MISSING** (removed in MD-43) | BACKEND_GAPS.md §1c. |
| Payment-method chips | AVAILABLE (platform-wide, live only) | `GET /payment-guide` → `methods[].label_ar` in `PdpPaymentCard` (`pdp_alerts.dart`); hidden when empty or on failure. Per product/store methods are MISSING. |
| Return policy row and sheet | **MISSING** (removed in MD-43) | No per-store return policy. BACKEND_GAPS.md §3. |
| Seller score | AVAILABLE | `GET /products/{id}` → `store.average_rating` (returned, not mapped in `StoreRefDto`). |
| Seller follower count (small line under «تابع») | AVAILABLE | `GET /products/{id}` → `store.followers_count` via `storeFollowersFromRaw` → `ProductDetailModel.storeFollowersCount`; Arabic compact format. Hidden when absent (sample fallback removed in MD-43). |
| Verified-seller badge (tick beside the store name) | **MISSING** (removed from the product page in MD-43) | Needs `store.is_verified` (bool) on `GET /products/{id}` and `GET /stores/{slug}`. BACKEND_GAPS.md §6. The store page still shows its badge. |
| Follow / unfollow seller | AVAILABLE (wired for signed-in) | `POST /stores/{slug}/follow`, `DELETE /stores/{slug}/follow` (auth). Guests: sent to login first, followed after sign-in (MD-14). |
| Q&A preview and sheet | AVAILABLE | `GET /products/{id}/questions`. Sample questions are shown. |
| Ask a question form | AVAILABLE | `POST /products/{id}/questions` (auth). Sending is not wired. |
| Other sellers | **MISSING** (one placeholder store) | No offers endpoint for the same product; one grey sample store is shown. BACKEND_GAPS.md §9. |
| Price-drop alert («تنبيه انخفاض السعر») | AVAILABLE | `POST /product-watches` `{product_id, price_drop}`, `GET /product-watches` (`watch_price_drop`), `DELETE /product-watches/{product_id}` (auth). Flags are not on `GET /products/{id}`. The PDP row uses on-device `priceWatchesKey`. |
| Report this product («الإبلاغ عن هذا المنتج») | AVAILABLE, wired (MD-43) | `POST /abuse-reports {subject_type: product, subject_id, reason, details?}` (auth). Reasons are client-side (no enum); BACKEND_GAPS.md §11. |
| Compare-at price / discount on the sticky bar | AVAILABLE | `GET /products/{id}` → `compare_at_syp`, `discount_percent`, `options[].price_syp` (returned, not mapped). |
| Back-in-stock alert («تنبيه عودة التوفر») and sticky «نبّهني عند التوفّر» | AVAILABLE | `POST /product-watches` `{product_id, back_in_stock}`, `GET /product-watches` (`watch_back_in_stock`), `DELETE /product-watches/{product_id}` (auth). Flags are not on `GET /products/{id}`. The PDP row and sticky notify share on-device `stockWatchesKey`. |

PDP section order (since MD-43): gallery, special-code strip, title
(price + ticker), seller, live campaign row (hidden when none), payment
chips (live `GET /payment-guide`, hidden when empty), options, price-drop
and back-in-stock alerts, features, description, questions, reviews,
other sellers (one placeholder), same-store shelf, more. Delivery,
shipping, commitments and return rows were removed (BACKEND_GAPS.md).
There is no separate wishlist: favorites
use `GET/POST /favorites` and `DELETE /favorites/{product_id}`.

Photos stay on the live image URLs from `GET /products/{id}` via `cached_network_image`. Share uses the live `share.url`.

## Product card (shelf and listing)

The listing grid and the Home shelf share `ProductCard`.

| Screen / element | Tag | Endpoint or needed data |
| --- | --- | --- |
| Favorites count (heart + compact number, directly under the title) | **MISSING** (red sample `1247` → «1.2 ألف») | No `favorites_count` on `GET /products`, `GET /home`, or `GET /search`. `ProductCardResource` returns only `is_favorited`. Shown only on the categories listing (`ProductCard.showFavorites`). Sample is `CardStrings.sampleListingFavoritesCount`. A live 0 keeps the 14 dp slot empty. |
| Struck compare-at price after the current price | AVAILABLE | `compare_at_syp` and `discount_percent` on the card payload (listing, home, search). Colour `#666666` (`DooryColors.textSecondary`). Shown only when the compare-at is higher and the percent is > 0. Current price stays `#C2410C`. |
| Net-discount tag «خصم صافٍ» | MISSING | No per-card promo / net-discount tag text. |
| Photo-review camera on the rating row | MISSING | No photo-review flag/count per product. |

## Search

| Screen / element | Tag | Endpoint or needed data |
| --- | --- | --- |
| Camera icon in the search field | MISSING | Visual / image search endpoint. |
| Recent searches (rows only; no «سجل البحث» header, no «مسح») | AVAILABLE (wired for signed-in, MD-13) | Signed in: `GET /search/suggest` (no `q`) → `recent[]`, recorded by the server on each `GET /search`. Guest: on the device (`doory.mock.recent-searches.v1`, max 10). 3 rows, then «عرض المزيد» shows all; a ✕ per row removes one. |
| Suggested searches («عمليات بحث مقترحة», was «البحث الشائع») | MISSING | No popular / trending terms endpoint. `GET /search/suggest` returns products, categories, stores, and recent only. Eight fixed sample keywords (`popularSearches`) in stadium pills with the red «غير مدعوم» label. |
| Suggestions while typing | AVAILABLE (wired, MD-13) | `GET /search/suggest?q=` → `products[]`, `categories[]`, `stores[]`, `recent[]` (max 5 each, `recent` only with a user or `X-Guest-Key`). Product, category and store names from the server are added to the on-device list (history, live category tree, sample terms). A failed call falls back to the device list. |
| Suggestion rows for brands («العلامة التجارية» tag) | MISSING | `/search/suggest` has no brands. Not shown. |
| «تصفّح الفئات» chips | AVAILABLE | Root categories from `GET /categories`; a chip opens `/categories/browse?root=<slug>`. |
| Remove a recent search (✕ per row) | MISSING (server) | `recent[]` is read-only on the server: no delete or clear endpoint (live 404 for `/search/recent`, `/search/history`, `/me/recent-searches`). Guest: the ✕ removes the word from the device list. Signed in: the word is hidden on this device only (`doory.search.hidden.u<id>`); other devices still show it. |
| «سجّل التصفح» shelf (thumbnails, «عرض الكل») | LOCAL / AVAILABLE (signed in, MD-13) | From `BrowsingHistory` (see below; signed in: server `recently_viewed` first, then the device list): newest 10, image only; «عرض الكل» opens the history page. Hidden when empty. |
| «قطع لك خصيصًا» shelf | MISSING («غير مدعوم», red) | No personalised feed for a buyer. Sample = `GET /products?per_page=10` (`recommendedProvider`, newest first). «عرض الكل» opens `/products?collection=recommended` with the same sample and the red label. Hidden when the call returns nothing. |
| Products under «no results» | AVAILABLE | `GET /home` → `featured` (else `latest`) shown under the note; not search-aware. Hidden when the call fails or returns only a demo sample. |

### Browsing history («سجلّ التصفح»)

| Screen / element | Tag | Endpoint or needed data |
| --- | --- | --- |
| Record a view when a product page opens | AVAILABLE (server-side, MD-13) | Views are recorded by the server on the authenticated `GET /products/{id}` (`ProductDetailController` → `RecordBuyerBrowsingView`, `buyer_product_views.user_id`) that the product page already makes, so the app sends **no extra call**. `POST /products/{id}/view` (`ProductViewController@store`) exists but is **not used and not allow-listed**: calling it too counted every open twice. Locally, the opened product is put first in the merged list right away. |
| Server recently viewed (signed in) | AVAILABLE (wired, MD-13) | `ProductRecommendationEngine::recentlyViewed` (max 8 distinct, newest first, from the last 50 `buyer_product_views` rows of the user, visible products only) in `GET /home` → `recommendations.recently_viewed` (also `GET /products/{id}/recommendations`). Read with `GET /home` (the GET-recorded views) when the account scope starts and when the history page or the search page opens. Merge on the history page, the search «سجّل التصفح» shelf (newest 10), the favorites tab and the gallery cache: server items first (minus hidden ones), then device items not already listed; deduplicated by id; each part newest first. A device copy of a server item keeps its fields (category, price at view time) in the server position. A page open puts the product first right away, as the server will. A failed read keeps the device list, no toast. |
| Full history list, paging | MISSING | Only the 8 `recently_viewed` above. No list endpoint and no pagination; older views exist only on the device. |
| Delete / clear history on the server | MISSING («غير مدعوم») | No delete or clear route for `buyer_product_views`. «حذف الكل» and the per-row trash change the device list only; the dialogs say so in red. Signed in, a deleted server item (or all of them on «حذف الكل») is hidden for this account on this device (`doory.browsing-history.hidden.u<id>`, max 200 ids) so it does not come back on the next read; «تراجع» or opening the product again shows it again. Other devices and other accounts still see it. |
| History on/off switch | MISSING (server) / LOCAL | No server-side on/off. Local bool `doory.browsing-history-enabled` (default on). Off stops recording only; saved items stay. |
| Price-drop filter («المنتجات التي انخفضت أسعارها») | LOCAL | Compares the price stored at view time with the live price from `GET /products/{id}` (via `productProvider`). Ignores estimates and entries without a stored price. No server field for price drops. |
| Category filter («الفئة») | LOCAL | `category.id/name` from `GET /products/{id}` saved with each entry (v2). Older entries have no category and show only under «الكل». |
| Row: coupon line («تم تطبيق الكوبون») and «العروض المميزة» ribbon | MISSING («غير مدعوم») | No per-product coupon or promo data on the card or detail payload. Not drawn. |
| Row: struck price / discount badge | AVAILABLE (card) | `compare_at_syp` and `discount_percent` come from the tapped card (passed to the page as the route `extra`); a deep link has none. After a detected price drop the viewed price is shown struck with a computed badge. |
| Row: heart, «إضافة إلى السلة» | AVAILABLE | Heart = favourites (local mock today; `POST /favorites`). Button fetches `GET /products/{id}` then adds one unit like the product page (cart is a local mock; `POST /carts/{public_id}/lines`); several options open the option sheet first. |
| History list on the device | LOCAL | Guest: `BrowsingHistory` snapshot **v2** (`doory.mock.browsing-history.v2`). Signed in: per account (`doory.browsing-history.v2.u<id>`); at sign-in the guest list moves into it (merged newest first by view time, one per product) and the guest store is emptied (decision 1), so a guest after logout and another account never see it; it stays for the same account's next sign-in. The state is rebuilt from `accountUserIdProvider` and a late `GET /home` of an old account is dropped. Up to 30 entries, newest first, de-duplicated, saved when a product page opens (id, slug, name, first photo, store, price, availability, rating, category id/name, price at view time, view time; plus struck price, discount, brand from the tapped card when known). v1 (`…v1`) lists are read once and migrated on the next save; a clear writes v2 so v1 never returns. Route `history` (`/history`, `/account/history`, …). |
| Home «شاهدته مؤخرًا» shelf | AVAILABLE | Cards unchanged: `GET /home` → `recommendations.recently_viewed`. Its «عرض الكل» now opens the local history page (it used to open a grid of the same 8 cards). |

Search results, sort, price filter, and category facets stay on the live `GET /search` (called only with a non-empty `q`).

## Bottom tab bar

| Screen / element | Tag | Endpoint or needed data |
| --- | --- | --- |
| Cart badge count | AVAILABLE | Signed in: the server cart (`GET /carts/{public_id}`). Guest: the device cart. |

## Product card (Home shelves, PDP «منتجات مشابهة» shelf)

`lib/core/widgets/product_card.dart`. The same card also renders in the
listing, search, and store grids. Order follows Doory's web card; look follows
Trendyol. Checked on 2026-11-26 with read-only `GET /products`, `GET /home`,
`GET /products/{id}`, `GET /stores/{slug}`, `GET /products/{id}/reviews`, and
`GET /products/{id}/recommendations`.

Card pieces the server does **not** provide are drawn in pure red
(`DooryColors.backendMissing`, `#FF0000`) so they stand out in review. Remove
the red once the data exists. AVAILABLE pieces render normally and collapse
when an item has no value. Mapping these card fields reads payloads the app
already fetches. No endpoint or action was wired.

| Card element | Tag | Source / needed data |
| --- | --- | --- |
| Product photo | AVAILABLE | `photo` (`…/card.webp`). |
| Seller lead-in, bold («دار المونة») | AVAILABLE | `brand_name`; falls back to `store_name` when there is no brand. |
| Verified check after the seller | AVAILABLE | `brand_verified` (brand only; there is no store verified flag on cards). |
| Product title, 2 lines | AVAILABLE | `name`. |
| Image badge chip («منتج محلي») | AVAILABLE | `badges[].label`. |
| Heart / favorite state | AVAILABLE (wired for signed-in) | `POST /favorites`, `DELETE /favorites/{product_id}` (auth); state from `GET /favorites`. Card `is_favorited` is not read (the account list is the source). Guests: the heart opens login (MD-14). |
| Rating number + partial stars | AVAILABLE | `average_rating`. |
| Rating count «(N)» | AVAILABLE | `reviews_count`. |
| Camera icon (photo reviews) | **MISSING** (red) | A per-product photo-review flag or count. `GET /products/{id}/reviews` items carry only `product_image_url` (the catalog photo), not buyer photos. |
| Net-discount tag line «خصم صافٍ» | **MISSING** (red) | A per-card promo / net-discount label and the rule for when to show it. Only `discount_percent` exists; the red line shows the label only (the percent lives on the price-row badge). |
| Current price | AVAILABLE | `price_syp` (+ `price_is_estimate`). |
| Struck old price | AVAILABLE | `compare_at_syp` (shown only when higher than `price_syp`). |
| «-20%» badge | AVAILABLE | `discount_percent`. First on the price row (RTL: badge, current price, struck old price). |

Gap to raise with the backend: `GET /home` → `featured[]` items omit
`brand_name`, `brand_verified`, `compare_at_syp`, `discount_percent`,
`badges`, and `viewer_activity`, while `latest[]`, `GET /products`, store
products, and recommendations include them. Featured cards therefore show only
the store name, rating, and price.

The product card has no views line. The vertical ticker (every 2 s, sliding
top-to-bottom) lives on the product page, in place of the old «1.2K+ من
التفضيلات» line. It cycles the live views message and a red sample favorites
count, animates only with 2+ messages, stays on the first message under
reduced motion, and pauses when the route or tab is hidden. One app-level
clock (`socialProofClockProvider`) is shared.

Unique card hook spots: **11 AVAILABLE**, **2 MISSING**.

## Fields already returned by `GET /products/{id}` but not mapped in the app DTOs

These are the highest-value AVAILABLE hooks: the payload is already on the wire.

- `brand_name`, `brand_verified`, `brand_id`
- `compare_at_syp`, `discount_percent`
- `campaign_badge {title, detail, code}`
- `buyer_highlights[]`, `buyer_attributes[]`
- `buyer_delivery_rows[]`
- `badges[{code, label}]`
- `viewer_activity` (mapped on `ProductDetailModel` for the PDP ticker; the card does not show a views line)
- `store.average_rating`, `store.followers_count`, `store.reviews_count`, `store.products_count`
- `options[].price_syp`, `options[].compare_at_syp`, `options[].discount_percent`
- `reviews_distribution[]`
- `is_favorited`

Confirmed also present, not used by these three screens yet:

- `GET /products/{id}/reviews`
- `GET /products/{id}/questions` and `POST /products/{id}/questions`
- `GET /products/{id}/recommendations`
- `GET /search/suggest`
- `GET /cities`
- `POST/DELETE /favorites`, `/stores/{slug}/follow`, `/product-watches`
- `POST /abuse-reports`, `POST /carts`, `POST /carts/{public_id}/lines`

## Categories, listing, sort and filters

Checked 2026-11-26 against `BackEnd/backend` (`BuyerCatalogListParams`, `BuyerSearchParams`, `CategoryResource`) and live read-only GETs on `https://doory.elogyc.com/api/v1`.

`GET /categories` returns a flat list of `{id, name, slug, parent_id, image}` (no product counts, no nested children; the app builds the tree). Live tree: 12 categories, 7 roots, max depth 2, most have images.

`GET /products` (the category listing) supports: `category` (numeric id), `include_children` (default true), `store`, `brand_id` (live 11 Dec 2026; the response echoes `applied_brand_id`), `sort` (`newest|price_asc|price_desc`), `min_price_syp`, `max_price_syp`, `page`, `per_page` (default 20, max 50). It returns `{data, meta}` only — no facets. Only in-stock products are listed (no in-stock toggle). `brand`, `city_id`, `q`, `rating`, `in_stock`, `discount` and any unknown param are ignored (total unchanged); invalid `sort`, a non-integer `brand_id` and `min_price_syp > max_price_syp` return 422. The Laravel copy in `/workspace/m17/be` is older than live: it has no `brand_id` handling in `LoadBuyerProducts`.

**Parent-category test (live):** `GET /products?category=3` (بقالة, a parent) returned **129** products; the same call with `include_children=0` returned **43**. Child products are included by default, so «عرض الكل» on a root category is supported.

`GET /search` (requires `q`) also supports `brand` and `city_id`, and returns `facets.category|brand|store` as `{id, count, name, slug}` (live; local code trait builds id+count, live adds name/slug). Engine was `database` with `degraded: true`. Sort options are the same three.

`GET /search/suggest` accepts `q` and `city_id`; returns `products`, `categories`, `stores`, `recent`.

| Filter / sort / chrome | `/products` listing | `/search` | UI |
| --- | --- | --- | --- |
| Newest / وصل حديثاً | SUPPORTED (`sort=newest`) | SUPPORTED | live |
| Price high / low | SUPPORTED | SUPPORTED | live |
| Price range | SUPPORTED | SUPPORTED | live |
| Category + children | SUPPORTED (`include_children` default true) | SUPPORTED | live |
| Store | SUPPORTED | SUPPORTED | not offered in the listing filter page (no store list) |
| Brand | SUPPORTED as `brand_id` (live; `brand` is ignored) | SUPPORTED (`brand`, also `brand_id`) + facet | **wired in MD-46**: filter screen «الماركة» (list from `GET /brands`) sends `brand_id`; hidden on a brand's own page |
| City | NOT SUPPORTED (param ignored) | SUPPORTED (`city_id`) | not in the listing filter page |
| Rating, in-stock toggle, discount, attributes, gender, size, color, campaigns, relevance / best-selling / favorites / most-rated sort | NOT SUPPORTED | NOT SUPPORTED | removed from the categories listing in MD-46 (see BACKEND_GAPS.md «Categories and listing — MD-46»); the store page still greys them |
| Visual / camera search | NOT SUPPORTED | NOT SUPPORTED | camera removed from the categories pages in MD-46 |
| Live result count on the filter page | extra `GET /products?per_page=1` using the draft | — | used as a count only, not a new endpoint |
| Price presets | not from the server | — | local SYP proposal |

## Categories landing («كل الفئات»)

`/categories` is the landing page; a card opens `/categories/browse?root=<slug>` (the rail page). Data is `GET /categories` roots only, in API order (fields: id, name, slug, parent_id, image).

| Item | Status | Note |
| --- | --- | --- |
| Root cards (name, photo) | AVAILABLE | `GET /categories`; photo is a square server image |
| Cut-out product art | MISSING | square photos only; a bottom-end crop + 20 dp / 12 dp fades stand in. No label on the card |
| «جديد» flag | MISSING | removed in MD-46 (`CategoryLandingCard.showNewBadge`, `_NewBadge`, `DooryStrings.newBadge`); needs `is_new` on the category |
| Curated non-category cards (brands, campaigns) | MISSING | only API roots are shown; nothing hard-coded |
| Per-card art direction | MISSING | one crop rule for all cards |
| Visual search (camera on the pill) | MISSING (removed in MD-46) | Needs an image-search endpoint; no `showNotWired` on the category pages any more |
| Deep link `/categories/c/:slug` | AVAILABLE | still opens the listing; back goes to the landing |

## Favorites page («المفضلات», tab 2)

Strip of four tabs (المفضلات، التنبيهات، المتاجر المتابعة، سجل التصفح),
filter bar, row cards, alerts, followed stores, guest card. For a guest
everything is on the device; signed in, favorites, alerts, followed stores
and followed-store products come from the account (see "Account data
(signed in)"). "Local today" below = the guest behaviour.

| Screen / element | Tag | Endpoint or needed data |
| --- | --- | --- |
| Favorites list, add, remove | AVAILABLE (auth) | `GET /favorites` (product cards; `sort` newest/price_asc/price_desc, `min_price_syp`, `max_price_syp`, `page`, `per_page` ≤ 50), `POST /favorites {product_id}` (201/200), `DELETE /favorites/{product_id}` (204). Local today: `doory.favorites.v2` (v1 is migrated on first write; its `price_syp` becomes the heart price). |
| Search and «الفئة» filter on favorites | **MISSING** | `GET /favorites` has no `q` or `category`, and the card has no category. Filtering is local; the category is read lazily from `GET /products/{id}` (public). |
| «منخفض من» strip (price at heart time) | **MISSING** on the server | Needs `price_at_favorite_syp` and `favorited_at` on `GET /favorites`. Computed locally from the saved heart price vs the live `GET /products/{id}` price. |
| Struck compare-at price and discount badge on rows | AVAILABLE | Card `compare_at_syp` / `discount_percent` (saved from the hearted card; a heart from the product page has none). |
| Stock per row / quantity limit | **MISSING** | The card hides stock; the quantity sheet is capped at 10 on the client. |
| «منتجات مشابهة» (3-dot menu) | AVAILABLE (live only) | `GET /products/{id}/recommendations` → `similar`, `related`, `also_viewed` on the live API; the backend checkout returns `related`, `bought_together`, `recently_viewed`. Not wired: the page shows same-category `GET /products?category_id=`. |
| «مشاركة» (3-dot menu) | AVAILABLE | Card `share.url` / detail share URL; saved from the product page or read from `GET /products/{id}`. |
| «مقترحات لك» | **MISSING** — removed in MD-47 (see BACKEND_GAPS.md) | No personalised feed and no `/recommendations` route (404). Was a sample from `GET /products?per_page=10`, saved products left out. The cart keeps its own «مقترحات لك». |
| «اشترى 20 شخصاً هذا المنتج» (for-you cards and favorite rows) | **MISSING** — removed in MD-47 (see BACKEND_GAPS.md) | Needs a per-product purchase count (`purchases_count` / `sold_count`) on the card payload (GET /products, /favorites, /home). |
| Favorite row details (Home card parity) | mixed | AVAILABLE: `brand_name`/`brand_verified`/`store_name` line, `name` under it, `average_rating`, `reviews_count`, `price_syp`, `compare_at_syp`, `discount_percent`. **MISSING**: photo-review camera flag (the red camera was removed in MD-47 and **restored in MD-48** at Muaz's request; still a red sample), «خصم صافٍ» net-discount tag and purchase count (red samples removed in MD-47; see BACKEND_GAPS.md). The rating row always shows (MD-48): «0» and five empty stars when `average_rating` is null. |
| Favorites price filter presets, search | local (MD-48) | The price sheet offers the categories page's five SYP ranges (local presets). Search is local: name, brand and store, word by word in any order (`GET /favorites` has no `q`). |
| In-card photo gallery (large grid cards: categories listing, search/collection/store grids, «مقترحات لك», followed-store products, similar; **not** Favorites rows, which keep one static photo) | **MISSING** on list payloads | Card payloads (`GET /products`, `/home`, `/stores/{slug}` products, `/favorites`) carry a single `photo` (checked live); only `GET /products/{id}` returns `photos[]`. No extra request is made per card: `cachedGalleryProvider` (lib/features/listing/cached_gallery.dart) uses photos already on the device — the favorites store (`doory.favorites.v2` → `photos`), the browsing history (`photos`, saved when a product page opens), or a product detail that is already loaded. Otherwise the photo is static. Needs `photos[]` (or `gallery`) on `ProductCardResource`. |
| Alerts tab (التنبيهات) | AVAILABLE (auth) | `GET /product-watches` (card + `watch_price_drop`, `watch_back_in_stock`; no slug, rating, compare-at, brand), `POST /product-watches {product_id, price_drop, back_in_stock}`, `DELETE /product-watches/{product_id}`. Local today: the product page's `price-watches` / `stock-watches` id sets, resolved through `GET /products/{id}`. Red note on the tab. |
| Edit one alert type | **MISSING** | No PATCH; a repeated POST keeps the old flags. |
| Price when the alert was set | **MISSING** | Stored internally (`last_price_drop_notified_minor`), not returned. |
| Push delivery of alerts | **MISSING in the app** | In-app notifications are wired (MD-13, `GET /notifications`); push (FCM) is not. |
| Followed stores tab | AVAILABLE (auth) | `GET /followed-stores` (id, name, slug, description, area_label, followers_count, is_followed, average_rating, reviews_count, share), `POST/DELETE /stores/{slug}/follow`, `GET /followed-stores/products`. Local today: `followed-stores` set, resolved through public `GET /stores/{slug}`. Red note on the tab. |
| Followed stores «المنتجات» switch | AVAILABLE (auth, not wired) / public stand-in | `GET /followed-stores/products` (auth → 401 without a token). Used instead: public `GET /stores/{slug}` → `products` (`data` + `meta`, first page of 20; `page`/`per_page` work), one call per followed slug, mixed round-robin. `GET /products` ignores a `store` filter (checked live). **MISSING**: products for stores saved by numeric id only (red note). |
| Store logo | **MISSING** | No logo in the backend checkout (`BuyerStoreSummaryResource`); live `GET /stores/{slug}` has `logo_url` (null so far), not mapped. Fallback letter disc. |
| Guest card «مفضلاتك على كل أجهزتك» | AVAILABLE | Favorites and follows need an account (MD-14); signing in merges device alerts (and favorites/follows saved by older builds) into the account (see "Account data"). Red tag removed. |
| «سجل التصفح» tab | see Browsing history | Reuses the history page body (device list up to 30; signed in, server views first). |

## Store page («المتجر», Trendyol layout) — MD-17

Header card kept (Follow moved onto the name line, at its RTL end; the
message button is gone; share kept). Tabs: «الصفحة الرئيسية» / «المنتجات» /
«التعليقات» («عن المتجر» tab removed). Red = sample / «غير مدعوم».
Code: lib/features/store/ (store_screen, store_feed, store_home_tab,
store_products_tab, store_reviews).

| Section | Tag | Endpoint or needed data |
| --- | --- | --- |
| Store card (name, area, rating, followers, Follow) | AVAILABLE | `GET /stores/{slug}` (`followers_count`, `is_followed`, `average_rating`, `reviews_count`, first products page + `meta`); Follow = `POST/DELETE /stores/{slug}/follow` (auth; guests go to login via `requireAccount`). Reloads per account (`storeProvider` watches the account id). |
| Verified badge beside the store name (MD-19) | **MISSING** (red sample) | Same `VerifiedSellerBadge` as the PDP seller row (lib/core/widgets/verified_seller_badge.dart). `GET /stores/{slug}` (and the `store` object on `GET /products/{id}`) have no verified flag; only `brand_verified` exists. Needs `is_verified` (or `verified_at`) on the store. |
| Header search «البحث في المتجر» | AVAILABLE | `GET /search?q=…&store={id}` (+ `sort`, `min_price_syp`, `max_price_syp`, `page`); results open in «المنتجات». Needs the numeric store id (live `GET /stores/{slug}` sends it). |
| Offers banner carousel (`x/5`, «تسوق الآن») | **MISSING** (red sample) | `GET /banners?placement=` has no store filter / store placement. Needs per-store banners (image, title, link). |
| «الأكثر مبيعاً» row | **MISSING** sort (red tag) | No best-selling sort (`sort` is only newest, price_asc, price_desc). Shows the store's first products. Needs `sort=best_selling` (or `sold_count`). |
| «عروض حصرية» card | **MISSING** (red sample) | No store offers / follower coupons endpoint. |
| «الحملات» strip | **MISSING** (red sample) | Ad campaigns are admin-only; no buyer endpoint for a store's campaigns. |
| «منتجات أخرى من متجر هذا البائع» grid | AVAILABLE | Page 1 from `GET /stores/{slug}`; next pages `GET /products?store={id}&page=N&per_page=<same>` (products only, no store view recorded; `store` filter re-checked live 30 Nov 2026). |
| Products tab chip bar (MD-18) | AVAILABLE | Same `ListingChipBar`, sort sheet (`showSortSheet` / `catalogSortRows`), `ListingFilterScreen` and price / category sheets as the categories listing, scoped with `store={id}`: `GET /products?store={id}&category&sort&min_price_syp&max_price_syp&page` (with an in-store query: `GET /search?q&store={id}&category&sort&min&max&page`). The filter screen's live count sends the same `store` (and `q`). |
| Store products sort rows | AVAILABLE: «وصل حديثاً» (`newest`), «الأعلى سعراً» (`price_desc`), «الأقل سعراً» (`price_asc`). **MISSING** (greyed «غير مدعوم»; the categories listing dropped them in MD-46): «الأنسب», «الأكثر مبيعاً», «المفضلة», «الأكثر تقييماً». | `sort` accepts only newest, price_asc, price_desc. |
| Store products filters: «السعر», «الفئة» | AVAILABLE | `min_price_syp` / `max_price_syp`; `category={id}` combines with `store` on both `/products` and `/search`. The category chip lists top-level categories (`GET /categories`), since a store has no single root category; there is no «كل الفئات» row (clear via the filter screen's «مسح»). |
| Store products filters: «الماركة» and «مزيد من الفلاتر» (gender, promo, campaign, size, color, discounted, product type) | **MISSING** (greyed «غير مدعوم»; on the categories listing «الماركة» is live and the rest are gone (MD-46)) | `brand_id` works on `/products` too (not wired here yet); the rest have no buyer params. |
| Store / seller filter | n/a | The categories listing has no store or seller filter, so nothing is hidden in the store scope. |
| «جديد» shortcut chip | AVAILABLE | `sort=newest`. |
| «العروض الخاطفة», «الأكثر مبيعاً» chips | **MISSING** (red chips, toast) | `GET /flash-sales` is global (no store filter); no best-selling sort. |
| Reviews summary (rating + stars + count) | AVAILABLE | `average_rating`, `reviews_count` on `GET /stores/{slug}`. «سياسة التعليقات» is static copy. |
| «تعليقات مع صور» photo strip | **MISSING** (red sample tiles) | Store reviews have no photos. |
| Review cards (stars, comment, date, seller reply, «مشتري هذا المنتج») | AVAILABLE | `GET /stores/{slug}/reviews` (`id`, `rating`, `comment`, `seller_reply`, `seller_replied_at`, `created_at`; paginated, newest first). Only order buyers can review a store. |
| Review card product (thumb, brand, name) | **MISSING** (red) | Store reviews are not tied to a product. Needs `product {id, name, brand_name, photo}` (or product reviews per store). |
| Reviewer name | **MISSING** | Not sent; shown masked «**** ****». |
| Helpful count 👍 | **MISSING** (red) | No helpful votes on reviews. |
| Review ⋮ «الإبلاغ عن التعليق» | AVAILABLE (not wired) | `POST /abuse-reports` (auth). |
| Full page «تعليقات المنتج» star filter + counts | **MISSING** | No `rating` filter and no per-star counts on `GET /stores/{slug}/reviews`; chips filter and count the loaded reviews (all pages load on scroll; a red note shows while not all are loaded). Needs `rating=` and `meta.rating_counts`. |

## Cart and checkout (Trendyol layout) — MD-22

Cart: pinned «تحديد الكل», store groups, unavailable lines, coupon, summary,
«مقترحات لك», sticky «إتمام الطلب». Checkout: steps «العنوان» / «الدفع» /
«تم!» (`/checkout`, `/checkout/success`; `/order-confirmation` redirects).
Red = sample / «غير مدعوم». Code: lib/features/cart/,
lib/features/checkout/ (checkout_flow_screen, checkout_widgets,
checkout_otp_sheet, checkout_providers, checkout_success_screen),
lib/data/account/account_cart_repository.dart (guest mode),
lib/data/checkout/neighborhood_centroids.dart.

| Section | Tag | Endpoint or needed data |
| --- | --- | --- |
| Guest cart | AVAILABLE | Public guest carts: `POST /carts` and line/coupon calls without a token; id kept in `doory.cart.public_id`. Lines added before the first server write move into it. On sign-in `POST /carts/{id}/attach` (the id rotates; the server merges an older account cart, see below). |
| Cart lines, quantities, delete + «تراجع» | AVAILABLE | `POST /carts/{id}/lines`, `PATCH`/`DELETE /carts/{id}/lines/{line}`. Undo re-adds the line. |
| Store groups and per-store fee («مجاني» when 0) | AVAILABLE | `store_groups[]` with `delivery_fee_syp`, `delivery_funded_by`. |
| Store slug / logo / rating in the group header | **MISSING** | Not on cart groups (the slug comes from the line extras kept at add time). |
| Old price / discount on a line | **MISSING** | No `compare_at` / `discount_percent` on cart lines: kept from the product card at add time (line extras); lines without extras show none. |
| Photo / product slug on a line | **MISSING** | Kept from the product card at add time. |
| Line selection (checkboxes, «حذف المحدد») | **MISSING** (local) | No `selected` on lines and no `line_ids` on `POST /checkouts`: unticked lines are parked on the device (`doory.cart.parked.v1`), removed from the server cart before checkout and re-added after the order or when the shopper leaves checkout. |
| Free-delivery progress (threshold 100,000) | **MISSING** (red sample) | Needs `free_delivery_threshold_syp` / remaining per group. The green «مجاني» state comes from a live fee of 0. |
| Coupon row and sheet | AVAILABLE | `POST /carts/{id}/coupons {code}`, `DELETE /carts/{id}/coupons/{code}`; works on guest carts. Device-only (sample) cart: `DOORY10` red sample. |
| «مقترحات لك» | **MISSING** (red sample) | No cart / user recommendations: a sample from `GET /products` (minus cart items), paged 10 up to 40. |
| Stock count / cart delivery promise | **MISSING** | Not on the cart. |
| «لديك حساب؟ تسجيل الدخول» | AVAILABLE | `/login?next=/checkout&back=1`. |
| Guest checkout with SMS code | AVAILABLE | `POST /auth/otp/request` and `/auth/otp/verify` with `purpose: checkout`; then `PATCH /me {name}` only when the account has no name, `POST /addresses`, cart attach. A guest order without a code is **MISSING**. |
| Address (signed in: card + change sheet; guest: form) | AVAILABLE | `GET /addresses`, `POST /addresses {lat, lng, landmark, label}`, `PATCH`/`DELETE /addresses/{id}`. «الافتراضي» is local (first address). |
| Neighborhood → address | **MISSING** | The server derives the neighborhood from `lat`/`lng`; there is no `neighborhood_id` input and no lat/lng on `GET /neighborhoods`. The app sends an approximate centroid per neighborhood (neighborhood_centroids.dart), so a wrong point gives a wrong neighborhood. Closed neighborhoods (ids 7, 8 today) are shown and refused. «تحديد على الخريطة» is red «غير مدعوم». |
| Delivery method (one per order, shown per store) | AVAILABLE | `standard` (default), `scheduled` (`GET /delivery-slots?neighborhood_id=`), `pickup_point` (`GET /pickup-points?city_id=1`, only when rows exist; today one TEST-GAP row). Per-store choice is **MISSING** (red note). |
| Fee preview per method | **MISSING** | No `?delivery_method=` on the cart; the per-store promise line is a red sample. |
| Slot ids | note | Slot ids are integers on the API, kept as strings in the model and sent as `delivery_slot_id` ints. |
| Place order | AVAILABLE | `POST /checkouts {cart_public_id, address_id, delivery_method, delivery_slot_id?, pickup_point_id?}` + `Idempotency-Key` (kept for retries); then COD `POST /checkouts/{id}/payment {method: cod, amount_syp}` + its own key. 401 → back to step 1; 404/403 → cart expired; 422 slot → slot sheet; 422 address → closed area; 422 stock → out-of-stock sheet. |
| Out-of-stock detail | **MISSING** | No `errors.lines[] {line_id, available_qty}`; the sheet names the message only. |
| Price changed | AVAILABLE | `grand_total_syp` on the checkout vs the cart total: dialog with «متابعة» only. |
| Payment: COD default, wallets | AVAILABLE | `GET /payment-guide` lists the wallets (COD is not listed; the app adds it). Wallet reference (and payer account for syriatel / paymera) entered on the success page: `POST /checkouts/{id}/payment {method, amount_syp, reference, payer_account?}`. Receiving accounts shown red when the guide has none. |
| «بطاقة مصرفية» | **MISSING** (red «غير مدعوم») | No card payments. |
| Order notes | **MISSING** (red) | No notes field on `POST /checkouts`. |
| Terms / privacy links | AVAILABLE | `GET /pages/{slug}` (tags stripped) in a sheet. |
| Order number on «تم!» | **MISSING** | No human order number; the first 8 of `public_id` are shown (copy button). |
| Converting the cart | note | The server converts the cart at checkout; the app forgets the guest/account cart id afterwards. There is no «my open cart» read (`GET /carts/me`). |
| Attach merge | note | Attaching a guest cart merges an older account cart; extra lines are parked (unticked) and a dialog explains it. |
| Orders list / tracking after checkout | not in MD-22 | Still the sample `MockOrderRepository`. |

## Card «إضافة إلى السلة» (Trendyol listing button) — MD-23

Opt-in `ProductCard(showAddToCart: true)` / `ProductGridSliver(showAddToCart: true)`,
on only three grids: the categories listing, search results and the cart's
«مقترحات لك» (filled and empty cart). Home, favorites, the store page, shelves
and the search no-results grid are unchanged. Code:
lib/features/product/card_add_to_cart_button.dart.

| Part | Tag | Endpoint or needed data |
| --- | --- | --- |
| Option ids / option count on card payloads | **MISSING** | `GET /products` and `GET /search` items carry `available` and `can_purchase` only (probed live 9 Dec 2026): no `options[]`, no default option id, no stock count. A tap therefore reads `GET /products/{id}` first (spinner on the button). Needs `default_option_id` and `options_count` (or `options[]`) on cards to add without the extra read. |
| Option list and per-option stock | AVAILABLE | `GET /products/{id}` → `options[] {id, label, available, low_stock_hint}`. One option → added at once; several → the product page's option sheet (`showPdpVariantSheet`); none in stock → «غير متوفر». |
| Out of stock on the card | AVAILABLE | `available: false` or `can_purchase: false` on the card → disabled «غير متوفر» (no request). |
| Add (guest and signed in) | AVAILABLE | `POST /carts/{public_id}/lines {product_option_id, quantity: 1}` through `CartController.add` (guest: the public guest cart; signed in: the account cart). Then «تمت الإضافة إلى السلة» + «الذهاب للسلة», and a 2 s «في السلة» state. Errors: «حدث خطأ عند إضافة المنتج إلى سلة المشتريات.» |
| No real option id (demo products, or a detail with no options) | **MISSING** (red «غير مدعوم») | The button stays; a tap shows a red «غير مدعوم» note instead of failing silently. The cart «مقترحات لك» list itself stays a red sample (no recommendations endpoint, see MD-22). |

## Address «اسم العنوان» and «علامة مميزة» — MD-25

Plain optional text fields in the checkout guest form («العنوان» step) and in
/addresses/new and /addresses/{id} (the signed-in «إضافة عنوان» in checkout
opens that same screen). The old المنزل/العمل/أخرى chips were replaced by the
plain «اسم العنوان» field (hint «المنزل»). Checked in
BackEnd/backend `AddressController` (store/update validation),
`BuyerAddressWriter` and `BuyerAddressPresenter`; live `GET /addresses` is
401 without a token (route exists).

| Part | Tag | Endpoint or needed data |
| --- | --- | --- |
| «اسم العنوان» | AVAILABLE | `label` (nullable string, max 80) on `POST /addresses` and `PATCH /addresses/{id}`; returned as `label` by `GET /addresses`. Empty → not sent on create. Shown as the card title. |
| «وصف المكان» / «تفاصيل العنوان» | AVAILABLE (unchanged) | Already sent as `landmark` (nullable string, max 300). |
| «علامة مميزة» | **MISSING** (red «تجريبي — غير مدعوم في الخادم») | No separate field: the server has only `lat`, `lng`, `landmark`, `label`, and `landmark` already carries the address details. Kept on the phone only (`doory.address.marks.v1`, `{addressId: text}`, lib/data/account/address_marks.dart), never sent. Needs e.g. `street`/`details` (or `landmark_note`) on `POST/PATCH /addresses` and the address resource. Shown on saved cards, the checkout address card and the address picker. |

## Home («الرئيسية», Trendyol layout) — MD-27

Nine sections in this order, then the older Home pieces kept below «فئات
شائعة» (delivery promise, «شاهدته مؤخرًا», the offline demo mosaic, About,
dark footer). Live API probed 9 Dec 2026 with unauthenticated GETs. Code:
lib/features/home/ (`home_screen.dart`, `home_providers.dart`,
`home_sections.dart`, `home_categories.dart`, `home_brands.dart`,
`home_banner_carousel.dart`, `brand_screens.dart`) and
lib/data/models/home_models.dart. Samples carry the red «تجريبي» badge
(`SampleBadge`).

| Section | Tag | Endpoint or needed data |
| --- | --- | --- |
| 1 Category strip | AVAILABLE | `GET /categories` roots (live 10, 8 with `image`). A tap opens the Categories tab on that root. **MISSING (nice to have):** a `show_on_home` / sort flag; roots stay in API order. |
| 2 Promo carousel | AVAILABLE, **empty live** → red sample | `GET /home` → `banners[]` (= `GET /banners?placement=home_hero` → `items[]`), item `{id, title, image_path, link_url}`. Both empty on live, so 4 sample banners are drawn in code. **MISSING:** a full image URL (only `image_path`; the app assumes `<origin>/storage/<path>`, unverified) and a size guideline (the slot is ≈ 4:1, height = width × 0.26). `link_url` paths `/ar/p|c|s/<ref>` and `/ar/search?q=` open in-app; anything else is ignored. |
| 3 «تسوق حسب الماركة» | AVAILABLE | `GET /home` → `brands[]` (live 11) in `cms_sections[key=brands_row].payload.brand_ids` order. Tile → `/b/<id>` listing on `GET /products?brand_id=<id>` (live: brand 1 → 50; `brand=` is ignored by `/products`, so `ProductsQuery` now sends `brand_id`; `/search` keeps `brand`, which its validator expects). «عرض الكل» → `/brands` on `GET /brands?page=&per_page=24`. Logos: see «Category and brand images — MD-39». |
| 4 «عروض اليوم» | AVAILABLE endpoint, **empty live**, shape unverified → red sample | `home.flash_sales[]` `{slug, title, starts_at, ends_at, items[product_option_id, sale_price_minor, stock_cap, sold_count]}` and `home.flash_sale_products[]` (empty, item shape unseen; parsed as product cards). Real data shows automatically with a countdown to `flash_sales[0].ends_at`. **MISSING:** a card payload per flash item (sale price + original price + sold %). Until then: discounted products from `GET /products?per_page=50` (filtered on the phone, no discount filter/sort on the server) and a sample countdown to local midnight. |
| 5 «مختارات» | AVAILABLE | `home.featured` (live 12). «عرض الكل» → the existing featured collection. |
| 6 «وصل حديثًا» | AVAILABLE | `home.latest` (live 24); «عرض الكل» → full catalog newest first. |
| 7 «مجموعات للتصفح» | **MISSING** → red sample | No `/bundles` or `/collections` (404). Sample: the first 6 level-2 categories, 4 products each from `GET /products?category=<id>&per_page=4`; a card opens the real category listing. Needed: `GET /bundles` → `{data: [{id, slug, title, image, products[] (cards), bundle_price_syp, compare_at_syp}]}` and `GET /bundles/{slug}`. |
| 8 «أشياء قد تعجبك» | AVAILABLE | `GET /products?page=&per_page=24` (newest) from page 2, deduped against sections 4–6; 2 pages auto-load, then «عرض المزيد». **MISSING:** a personalised feed (`sort=recommended` or `GET /feed`). |
| 9 «فئات شائعة» | AVAILABLE | `GET /categories` levels 1 and 2 (live 10 roots, 22 children). **MISSING (nice to have):** a popularity order. |
| Delivery promise line | AVAILABLE | `home.delivery_promise.message_ar` (kept, below section 9). |

## Product page — MD-33

Every part of the product page checked against the live API (9 Dec 2026,
unauthenticated GETs on products 519–521 and 529). Samples on this page use
the **neutral grey «تجريبي» pill** (`SampleBadge.neutral()`), never red.
Code: lib/features/product/ (`product_screen.dart`, `pdp_sheets.dart`,
`pdp_shipping_alerts.dart`), lib/data/models/product_engagement_models.dart,
lib/data/repositories/product_engagement_repository.dart.

| Part | Tag | Endpoint or needed data |
| --- | --- | --- |
| Gallery photos | AVAILABLE | `GET /products/{id}` → `photos[]` |
| Gallery chip | AVAILABLE | `badges[0].label` (green chip); hidden when `badges` is absent |
| Title, brand | AVAILABLE | `name`, `brand_name` leads the title (store name only when there is no brand). `brand_verified` / `brand_id` are mapped but not shown. |
| Seller name, link | AVAILABLE | `store.name`, `store.slug` |
| Seller followers | AVAILABLE | `store.followers_count` (grey sample only if absent) |
| Seller score | AVAILABLE | `store.average_rating` (chip hidden when null; was a fake 8.9) |
| Seller verified tick | **MISSING** (removed in MD-43) | `store.is_verified` (bool) on `GET /products/{id}` and `GET /stores/{slug}` |
| Price, old price, discount | AVAILABLE | `price_syp`, `compare_at_syp`, `discount_percent`; per option `options[].price_syp / compare_at_syp / discount_percent` (the picked option's price shows in the buy bar and variant sheet) |
| Rating, count | AVAILABLE | `average_rating`, `reviews_count` |
| Reviews list and sheet | AVAILABLE | `GET /products/{id}/reviews?per_page=50` → `data[]{id,rating,comment,seller_reply,created_at}`, `meta.total`. Empty list shows «لا توجد تقييمات بعد». **MISSING:** reviewer name (`author_name`; cards say «متسوّق»), photos, helpful count. `seller_reply` is returned but not shown. |
| Options, stock | AVAILABLE | `options[]{id,label,available,low_stock_hint}`, `available`, `can_purchase` |
| Add to cart, favourite | AVAILABLE | unchanged (`POST /carts/{public_id}/lines`, `POST/DELETE /favorites`) |
| Share | AVAILABLE | `share.url`, `share.share_text` (copied by «نسخ نص المشاركة») |
| Description | AVAILABLE | `description` |
| Specs («ميزات المنتج») | AVAILABLE | `buyer_attributes[]{label,value}`; hidden when empty (was a fixed sample). `buyer_highlights` returned, not shown. |
| Questions and answers | AVAILABLE | `GET /products/{id}/questions?per_page=50` → `data[]{id,question,answer,author,answers[],created_at}`, `meta.total`. Empty (live product 520) shows «لا توجد أسئلة عن هذا المنتج بعد.». Asking (`POST /products/{id}/questions`, auth) is not wired. |
| Campaign strip and row | AVAILABLE | `campaign_badge{title,detail,code}` (hidden when null). **MISSING:** `ends_at` (BACKEND_GAPS.md §4). |
| More campaigns, free-delivery threshold | **MISSING** (removed in MD-43) | `campaigns[]` per product and the store's free-delivery threshold (BACKEND_GAPS.md §1d, §4) |
| Delivery city list | removed in MD-43 | `GET /cities` (BACKEND_GAPS.md §1a) |
| Expected delivery date | **MISSING** (removed in MD-43) | needs `delivery_estimate {min_days, max_days, label_ar}` per product/city (BACKEND_GAPS.md §1a) |
| «توصيل سريع من متاجر قريبة» | **MISSING** (removed in MD-43) | Fast-delivery eligibility per product/area (BACKEND_GAPS.md §1b) |
| Delivery partners | **MISSING** (removed in MD-43) | `delivery_partners[]` per product/city (BACKEND_GAPS.md §1c) |
| Payment chips | AVAILABLE (platform-wide) | `GET /payment-guide` → `methods[].label_ar` (COD is not listed on live). **MISSING:** accepted methods per product/store. Failed load → sample chips; empty list → chips hidden. |
| Doory commitments | **MISSING** (removed in MD-43) | A CMS/meta field for the commitments text (BACKEND_GAPS.md §2) |
| Return policy and summary | **MISSING** (removed in MD-43) | Per-store `return_policy` (BACKEND_GAPS.md §3) |
| Other sellers | **MISSING** (sample) | `GET /products/{id}/offers` → other stores selling the same catalog product |
| Favourites count line | **MISSING** (grey sample line in the ticker) | `favorites_count` on `GET /products/{id}` |
| Viewers line | AVAILABLE | `viewer_activity{count,window_hours}` |
| Same-store shelf | AVAILABLE | `GET /stores/{slug}` → `products`; a sample fallback store is hidden |
| Similar / related / also viewed | AVAILABLE, **not shown** | `GET /products/{id}/recommendations` → `similar`, `related`, `also_viewed` (8 each live; `bought_together`, `recently_viewed` empty). No section on the page yet (adding one changes the layout). |
| Price-drop and back-in-stock alerts | AVAILABLE | `POST /product-watches` (unchanged) |
| «الإبلاغ عن إعلان» / «الإبلاغ عن هذا المنتج» | AVAILABLE, wired (MD-43) | `POST /abuse-reports` (auth); BACKEND_GAPS.md §11 |
| Visual search camera in the bar | **MISSING** (removed in MD-43) | An image-search endpoint (BACKEND_GAPS.md §5) |

## Product page — MD-34

Checked on the live API (9 Dec 2026, unauthenticated GETs). Neutral grey markers only.

| Part | Tag | Endpoint or needed data |
| --- | --- | --- |
| Seller reply under a review | AVAILABLE | `GET /products/{id}/reviews` → `seller_reply` (string or null) and `seller_replied_at`. Live: product 521, review 2802 has a reply; hidden when null. Shown in the page list and the reviews sheet in the Q&A seller-answer style. |
| «منتجات مشابهة» | AVAILABLE | `GET /products/{id}/recommendations` → `similar[]` (product cards, 8 live). Above the same-store shelf; hidden when empty or on failure; «عرض الكل» opens the similar-products page. |
| Description arrow | UI only | Same `PdpExpandable` rotation as the specs row (200 ms). |

## Product page — MD-35 (review button removed in MD-43)

| Part | Tag | Endpoint or needed data |
| --- | --- | --- |
| Create a review | AVAILABLE | `POST /orders/{public_id}/product-reviews` (auth:sanctum). Body `{product_id, rating 1–5 required, comment ≤1000 optional}`; no photos. 422 «التقييم متاح بعد تسليم الطلب» (order not delivered) or «المنتج غير موجود في هذا الطلب». Re-posting for the same order and product updates the review. Live: a GET on the route answers 405 "Supported methods: POST". Allow-listed in `api_transport.dart`. |
| Is the buyer allowed to review this product? | **MISSING** | `GET /products/{id}` has no `can_review` / purchased flag; no reviewable endpoint (404); order lines expose no `product_id`. Needed: `{can_review, has_reviewed, order_public_id}` for the signed-in buyer. **MD-43:** the sample-eligibility button was removed; see BACKEND_GAPS.md §8. |
| Already reviewed | **MISSING** | Reviews carry no author id; same flag as above. |
| Guests | rule | (Was: the button is hidden for guests. The button is gone since MD-43.) |

## Product page — MD-36

| Part | Tag | Endpoint or needed data |
| --- | --- | --- |
| «اسأل البائع» | AVAILABLE | `POST /products/{id}/questions` (auth:sanctum). Body `{question}` required string, max 500 (`ProductQuestionController`). 201 `{id, status: "pending", question}`; 422 for empty text or listing-rule text («السؤال فارغ», content guard). New questions are `pending` and only `published` ones appear in `GET /products/{id}/questions`, so the sheet says the question will appear after review. Allow-listed in `api_transport.dart`. A guest is sent to login (`requireAccount`) and returns to the page. |

## Product page — MD-43

Checked 10 Dec 2026 (backend copy + unauthenticated GETs on the live API). The
product page now shows only what the backend serves. Removed (details and restore
commands from tag `with-samples` in **BACKEND_GAPS.md**): expected delivery, city
picker, fast delivery, delivery partners, free-delivery campaign row, Doory
commitments, return policy, sample campaign rows and end time, camera icon,
verified tick, sample follower fallback, the sample-eligibility review button.
Note: older sections above (shipping-info card, delivery rows) describe the page
before MD-43.

| Part | Tag | Endpoint or needed data |
| --- | --- | --- |
| Report this product | AVAILABLE, wired | `POST /abuse-reports` (auth:sanctum). Body `{subject_type: "product", subject_id, reason ≤120, details? ≤2000}` → 201 `{id, status: "pending", subject_type, subject_id}`. Live GET answers 405 "Supported methods: POST". Allow-listed in `api_transport.dart`. Guest → login (`requireAccount`). Reasons sheet + in-sheet confirmation. |
| Report reasons | **MISSING** | `reason` is free text; the six reasons are client-side (`PdpStrings.reportReasons`). Needed: a reasons enum/endpoint. |
| Social-proof ticker | kept | Live viewers message + grey sample favourites message (`favorites_count` MISSING). |
| Other sellers | **MISSING** (one placeholder) | Offers endpoint for the same product. |
| Payment chips | AVAILABLE, live only | `GET /payment-guide`; no sample chips. |

## Category and brand images — MD-39

Checked 9 Dec 2026 with unauthenticated GETs on the live API and in the backend copy (`CategoryResource`: `'image' => Storage::disk('public')->url(image_path)`; `Brand` model: `logo_path`). Both fields already come back as full URLs. The app still resolves a bare path against `<origin>/storage/` (`resolveStorageUrl` / `storageBaseFor` in `home_models.dart`, used by `buildCategoryTree` and `parseBrand(s)`). Every image goes through `SafeNetworkImage`; null, empty or failed images show the existing fallback.

| Surface | Tag | Field and fallback |
| --- | --- | --- |
| Home category strip | AVAILABLE, wired | `GET /categories` → `image`, e.g. `https://doory.elogyc.com/storage/categories/257dae41-…/card.webp` (عام). Fallback: letter-on-pastel disc. |
| «فئات شائعة» (Home §9) | AVAILABLE, wired (new in MD-39) | Same `image`: a 32 dp photo before each root title and a 24 dp photo in each child chip. Fallback: letter-on-pastel disc. |
| Categories tab (landing cards, rail page tiles, chips) | AVAILABLE, wired | Same `image`. Fallback: title only on the grey card (landing); letter-on-pastel square (tiles). |
| «تسوق حسب الماركة» | AVAILABLE, wired | `GET /home` → `brands[].logo_url`, e.g. `https://doory.elogyc.com/storage/brands/bulk-test-brand.webp`. Fallback: brand name on grey. |
| All-brands page | AVAILABLE, wired | `GET /brands` → `data[].logo_url` (same tile). |
| Brand page header | AVAILABLE, wired (new in MD-39) | Logo + name above the brand listing. The logo comes with the tapped tile (`?logo=` on `/b/<id>`); a deep link looks it up on `GET /brands?per_page=100` (server caps at 60). Fallback: name on grey. **MISSING:** `GET /brands/{id}` (404). |

**Server files missing (backend action):** live 9 Dec 2026, 13 of 59 categories have `image` and 10 of 11 brands have `logo_url`, but 11 of the 13 category files and all 10 logo files answer **404** (only the two `categories/doory-demo-expansion-dabb3c/…` images, «القرطاسية والمكتب» and «مستلزمات الحيوانات الأليفة», load). The app shows the fallbacks for those until the files are uploaded again (or `storage:link` is fixed) on the server.

## Notifications — MD-41

Checked 10 Dec 2026 in the backend copy (`routes/api.php`, `NotificationController`, `ListBuyerNotifications`, `BuyerNotificationResource`, `BuyerInAppNotifications`, `NotificationEventCatalog`, `ProductWatchAlertNotifier`) and with unauthenticated GETs on the live API (`/notifications` → 401; `/coupons`, `/me/coupons`, `/promotions`, `/vouchers` → 404). No login, no writes.

Screen: four inner tabs «الكل» · «طلباتي» · «كوبوناتي» · «تنبيهات المنتجات». The app classifies each notification by the prefix of its `event_key` (`notificationKindOf` in `features/notifications/notification_kind.dart`).

| Part | Tag | Endpoint, fields, notes |
| --- | --- | --- |
| «الكل» (list) | AVAILABLE, wired | `GET /notifications?page=&per_page=` (auth:sanctum, newest first, `per_page` ≤ 50, default 20, `meta.{page,per_page,total,last_page}`). Row: `id`, `event_key`, `title`, `body`, `read_at`, `created_at`. Only `channel = in_app` rows. The app loads the first page of 50 (no infinite scroll yet). |
| «طلباتي» | AVAILABLE, wired | Same list, rows whose `event_key` starts with `order.`, `payment.`, `checkout.` (also `delivery`, `refund`, `return`). Order events are mandatory in-app (`NotificationEventCatalog::isMandatory`). |
| Tap on an order row | **MISSING** `order_public_id` | The resource has no order reference, so the tap opens the orders list (`/orders`). Needed: `order_public_id` (uuid) on `BuyerNotification`; the app already opens `/orders/{id}` when it is present. |
| «تنبيهات المنتجات» | AVAILABLE, wired | Same list, rows with `event_key` `product.price_drop` («انخفاض السعر») and `product.back_in_stock` («عاد للمخزون»), created by `ProductWatchAlertNotifier` for `POST /product-watches` subscribers. |
| Tap on a product alert | **MISSING** `product_id` | The row only has the product name in `body`. Needed: `product_id` (int) on `BuyerNotification`; the app already opens `/p/{product_id}` when it is present. |
| Thumbnail picture | **MISSING** `image_url` | Needed: absolute URL of the product, store or coupon image. The app shows it in the round 48 dp thumbnail when present; otherwise an icon per type. |
| Type / category field | **MISSING** | Needed: `type` (`orders` \| `coupons` \| `product_alerts` \| `other`) on `BuyerNotification`, plus `?type=` on `GET /notifications` so each tab can page on its own. Until then the app derives it from `event_key`. `NotificationEventCatalog::categoryFor` has only `orders`, `promotions` and `account`. |
| «كوبوناتي» | **MISSING** | The only coupon endpoints are `POST /carts/{public_id}/coupons` and `DELETE /carts/{public_id}/coupons/{code}` (apply or remove a code). No list of the coupons a buyer holds, and no `coupon.*` notification event is sent. The tab shows 3 sample coupons, each with the red «تجريبي» badge, plus any real notification whose `event_key` contains `coupon` or `voucher`. Needed: `GET /me/coupons` → `{data: [{id, code, title_ar, description_ar, discount_type: "percent"\|"fixed"\|"free_delivery", discount_value, min_order_syp, starts_at, expires_at, store_id?, status: "active"\|"used"\|"expired"}]}`, and a `coupon.received` / `coupon.expiring` event for the inbox. |
| Mark one read | AVAILABLE, wired | `POST /notifications/{id}/read` → the updated row (403 for another buyer's row, 404 unknown). The app marks it read at once and rolls back on failure. |
| Mark all read | **MISSING** | No endpoint: «تعليم الكل كمقروء» sends one POST per unread row. Needed: `POST /notifications/read-all` → 204. |
| Unread count (bell badge) | **MISSING** | The badge counts the unread rows of the loaded page. Needed: `unread_count` in `meta` of `GET /notifications` (or `GET /notifications/unread-count`). |
| Unread filter | **MISSING** | `?unread=1` on `GET /notifications`. |
| Preferences | AVAILABLE, not wired here | `GET/PATCH /me/notification-preferences` (settings screen; unchanged by MD-41). |
