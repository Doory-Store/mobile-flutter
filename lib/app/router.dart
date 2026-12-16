import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/l10n/doory_strings.dart';
import '../core/routing/home_collection.dart';
import '../core/widgets/chrome.dart';
import '../data/mock/sample_order_notices.dart';
import '../data/models/catalog_models.dart';
import '../features/account/account_screen.dart';
import '../features/account/phone_change_screen.dart';
import '../features/account/profile_screen.dart';
import '../features/account/sessions_screen.dart';
import '../features/addresses/address_form_screen.dart';
import '../features/addresses/addresses_screen.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/session_controller.dart';
import '../features/cart/cart_screen.dart';
import '../features/categories/categories_landing_screen.dart';
import '../features/categories/categories_screen.dart';
import '../features/checkout/checkout_screen.dart';
import '../features/checkout/order_confirmation_screen.dart';
import '../features/debug/api_status_screen.dart';
import '../features/favorites/favorites_screen.dart';
import '../features/favorites/similar_products_screen.dart';
import '../features/home/brand_screens.dart';
import '../features/home/home_screen.dart';
import '../features/listing/collection_screen.dart';
import '../features/listing/listing_screen.dart';
import '../features/notifications/notifications_screen.dart';
import '../features/orders/order_detail_screen.dart';
import '../features/orders/orders_screen.dart';
import '../features/product/product_screen.dart';
import '../features/search/browsing_history_screen.dart';
import '../features/search/search_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/shell/doory_shell.dart';
import '../features/store/store_reviews.dart';
import '../features/store/store_screen.dart';
import '../features/support/new_ticket_screen.dart';
import '../features/support/support_screen.dart';
import 'branch_keys.dart';

List<RouteBase> browseRoutes() {
  return [
    GoRoute(
      path: 'search',
      builder: (context, state) => SearchScreen(
        initialQuery: state.uri.queryParameters['q'] ?? '',
        initialText: state.uri.queryParameters['text'] ?? '',
      ),
    ),
    GoRoute(
      path: 'history',
      builder: (context, state) => const BrowsingHistoryScreen(),
    ),
    GoRoute(
      path: 'products/:id/similar',
      builder: (context, state) => SimilarProductsScreen(
        productId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
        name: state.uri.queryParameters['name'],
        categoryId: int.tryParse(state.uri.queryParameters['cat'] ?? ''),
      ),
    ),
    GoRoute(
      path: 'products',
      builder: (context, state) => CollectionScreen(
        collection: HomeCollection.parse(
          state.uri.queryParameters['collection'],
        ),
      ),
    ),
    GoRoute(path: 'brands', builder: (context, state) => const BrandsScreen()),
    GoRoute(
      path: 'b/:id',
      builder: (context, state) => BrandListingScreen(
        brandId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
        name: state.uri.queryParameters['name'],
        logoUrl: state.uri.queryParameters['logo'],
      ),
    ),
    GoRoute(
      path: 'c/:slug',
      builder: (context, state) => ListingScreen(
        slug: state.pathParameters['slug']!,
        // MD-54: the category routes get the «الفئات» filter group.
        categoriesFilterGroup: true,
      ),
    ),
    GoRoute(
      path: 'p/:ref',
      builder: (context, state) => ProductScreen(
        ref: state.pathParameters['ref']!,
        card: state.extra is ProductCardModel
            ? state.extra as ProductCardModel
            : null,
      ),
    ),
    GoRoute(
      path: 's/:slug',
      builder: (context, state) =>
          StoreScreen(slug: state.pathParameters['slug']!),
      routes: [
        GoRoute(
          path: 'reviews',
          builder: (context, state) =>
              StoreReviewsScreen(slug: state.pathParameters['slug']!),
        ),
      ],
    ),
  ];
}

/// Full-screen flows above the tab bar: auth, checkout, and account pages.
List<RouteBase> flowRoutes() {
  return [
    GoRoute(
      path: '/login',
      builder: (context, state) => LoginScreen(
        next: state.uri.queryParameters['next'],
        fromGate: state.uri.queryParameters['back'] == '1',
      ),
    ),
    GoRoute(
      path: '/checkout',
      builder: (context, state) => const CheckoutScreen(),
      routes: [
        GoRoute(
          path: 'success',
          builder: (context, state) => const CheckoutSuccessScreen(),
        ),
      ],
    ),
    GoRoute(
      path: '/order-confirmation',
      redirect: (_, _) => '/checkout/success',
    ),
    GoRoute(
      path: '/orders',
      builder: (context, state) => const OrdersScreen(),
      routes: [
        GoRoute(
          path: ':id',
          builder: (context, state) =>
              OrderDetailScreen(publicId: state.pathParameters['id']!),
        ),
      ],
    ),
    GoRoute(
      path: '/addresses',
      builder: (context, state) => const AddressesScreen(),
      routes: [
        GoRoute(
          path: 'new',
          builder: (context, state) => const AddressFormScreen(),
        ),
        GoRoute(
          path: ':id',
          builder: (context, state) => AddressFormScreen(
            id: int.tryParse(state.pathParameters['id'] ?? ''),
          ),
        ),
      ],
    ),
    GoRoute(
      path: '/notifications',
      builder: (context, state) => const NotificationsScreen(),
    ),
    GoRoute(
      path: '/settings',
      builder: (context, state) => const SettingsScreen(),
    ),
    GoRoute(
      path: '/profile',
      builder: (context, state) => const ProfileScreen(),
      routes: [
        GoRoute(
          path: 'phone',
          builder: (context, state) => const PhoneChangeScreen(),
        ),
      ],
    ),
    GoRoute(
      path: '/sessions',
      builder: (context, state) => const SessionsScreen(),
    ),
    GoRoute(
      path: '/support',
      builder: (context, state) => const SupportScreen(),
      routes: [
        GoRoute(
          path: 'new',
          builder: (context, state) =>
              NewTicketScreen(orderId: state.uri.queryParameters['order']),
        ),
      ],
    ),
  ];
}

/// Pages that only make sense with a buyer account (server data). Guests are
/// sent to `/login?next=<page>` and come back after signing in.
///
/// NOT gated on purpose: browsing, the cart, checkout/buying (incl. adding an
/// address from checkout), and the on-device alerts and history.
/// Favorites hearts and follow/unfollow store are gated per action (login
/// opens over the page, see `requireAccount` in
/// `features/auth/account_gate.dart`).
bool requiresAccount(String path) {
  // A sample order from a sample notification (MD-42) has no account data.
  if (path.startsWith('/orders/') && isSampleOrderId(path.substring(8))) {
    return false;
  }
  if (path == '/orders' || path.startsWith('/orders/')) return true;
  if (path == '/profile' || path.startsWith('/profile/')) return true;
  if (path == '/sessions') return true;
  if (path == '/addresses') return true; // saved-address book
  if (path == '/support/new') return true; // tickets need an account
  return false;
}

/// Only same-app paths are accepted as a return target.
String? safeNext(String? next) {
  if (next == null || next.isEmpty) return null;
  if (!next.startsWith('/') || next.startsWith('//') || next.contains('://')) {
    return null;
  }
  if (Uri.tryParse(next)?.path == '/login') return null;
  return next;
}

/// The login location for a guest who opened [location].
String loginLocation(String location) =>
    Uri(path: '/login', queryParameters: {'next': location}).toString();

/// go_router redirect for the session: guests opening an account-only page
/// go to login with a return path. While a stored token is being checked
/// nothing is redirected yet; the refresh after the check decides.
///
/// A signed-in buyer opening `/login` (a deep link, or a stale back entry) is
/// sent to its `next`, or to the Account tab.
String? authRedirect(GoRouterState state, SessionState session) {
  if (session.restoring) return null;
  final path = state.uri.path;
  if (session.signedIn) {
    if (path != '/login') return null;
    return safeNext(state.uri.queryParameters['next']) ?? '/account';
  }
  if (!requiresAccount(path)) return null;
  return loginLocation(state.uri.toString());
}

/// Which session changes re-run the redirect: becoming a guest (logout, a
/// 401: leave account pages) and the end of the start-up restore. A
/// sign-in does NOT: the login screen itself replaces its route with the
/// return path, so the back stack stays intact.
bool refreshesRouter(SessionState? previous, SessionState next) {
  if (previous?.status == next.status) return false;
  if (next.status == AuthStatus.guest) return true;
  return previous?.status == AuthStatus.restoring;
}

GoRouter buildRouter({
  GoRouterRedirect? redirect,
  Listenable? refreshListenable,
}) {
  return GoRouter(
    initialLocation: '/',
    redirect: redirect,
    refreshListenable: refreshListenable,
    errorBuilder: (context, state) => const _MissingPage(),
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return DooryShell(
            navigationShell: navigationShell,
            location: state.uri.path,
          );
        },
        branches: [
          StatefulShellBranch(
            navigatorKey: branchNavigatorKeys[0],
            routes: [
              GoRoute(
                path: '/',
                builder: (context, state) => const HomeScreen(),
                routes: browseRoutes(),
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: branchNavigatorKeys[1],
            routes: [
              GoRoute(
                path: '/categories',
                builder: (context, state) => const CategoriesLandingScreen(),
                routes: [
                  GoRoute(
                    path: 'browse',
                    builder: (context, state) => CategoriesScreen(
                      initialSlug: state.uri.queryParameters['root'],
                    ),
                  ),
                  ...browseRoutes(),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: branchNavigatorKeys[2],
            routes: [
              GoRoute(
                path: '/favorites',
                builder: (context, state) => FavoritesScreen(
                  initialTab: state.uri.queryParameters['tab'],
                ),
                routes: browseRoutes(),
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: branchNavigatorKeys[3],
            routes: [
              GoRoute(
                path: '/cart',
                builder: (context, state) => const CartScreen(),
                routes: browseRoutes(),
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: branchNavigatorKeys[4],
            routes: [
              GoRoute(
                path: '/account',
                builder: (context, state) => const AccountScreen(),
                routes: [
                  GoRoute(
                    path: 'status',
                    builder: (context, state) => const ApiStatusScreen(),
                  ),
                  ...browseRoutes(),
                ],
              ),
            ],
          ),
        ],
      ),
      ...flowRoutes(),
    ],
  );
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen<SessionState>(sessionProvider, (previous, next) {
    if (refreshesRouter(previous, next)) refresh.value++;
  });
  final router = buildRouter(
    redirect: (context, state) =>
        authRedirect(state, ref.read(sessionProvider)),
    refreshListenable: refresh,
  );
  ref.onDispose(router.dispose);
  ref.onDispose(refresh.dispose);
  return router;
});

class _MissingPage extends StatelessWidget {
  const _MissingPage();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: const StatusMessage(title: DooryStrings.notFoundPage),
    );
  }
}
