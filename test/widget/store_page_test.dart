import 'package:doory_mobile/app/router.dart';
import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/l10n/catalog_strings.dart';
import 'package:doory_mobile/core/l10n/doory_strings.dart';
import 'package:doory_mobile/core/l10n/pdp_strings.dart';
import 'package:doory_mobile/core/l10n/shop_strings.dart';
import 'package:doory_mobile/core/l10n/store_strings.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/network/auth_token.dart';
import 'package:doory_mobile/core/theme/doory_colors.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/core/widgets/product_shelf.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/models/catalog_models.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/account/local_preferences.dart';
import 'package:doory_mobile/features/auth/login_screen.dart';
import 'package:doory_mobile/features/listing/catalog_widgets.dart';
import 'package:doory_mobile/features/listing/listing_filter_screen.dart';
import 'package:doory_mobile/features/store/store_reviews.dart';
import 'package:doory_mobile/features/store/store_screen.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_auth.dart';
import '../support/fake_transport.dart';

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

Map<String, dynamic> _card(int id, int price) => {
  'id': id,
  'slug': '$id-item',
  'name': 'منتج رقم $id',
  'price_syp': price,
  'store': {'id': 3, 'name': 'بقالية أبو سليم', 'slug': 'abu-saleem'},
};

Map<String, dynamic> _page(List<Object> rows, {int page = 1, int last = 1}) => {
  'data': rows,
  'meta': {
    'page': page,
    'per_page': 20,
    'total': rows.length,
    'last_page': last,
  },
};

const _ratings = [5, 5, 4, 3, 5, 1, 2];

Map<String, dynamic> _store({String name = 'بقالية أبو سليم'}) => {
  'id': 3,
  'name': name,
  'slug': 'abu-saleem',
  'area_label': 'الإنشاءات',
  'followers_count': 12,
  'is_followed': false,
  'average_rating': 3.9,
  'reviews_count': _ratings.length,
  'products': _page([for (var i = 1; i <= 6; i++) _card(i, i * 1000)]),
};

final _categories = [
  {'id': 3, 'name': 'بقالة', 'slug': 'grocery', 'parent_id': null},
  {'id': 11, 'name': 'حبوب', 'slug': 'grocery-grains', 'parent_id': 3},
  {'id': 4, 'name': 'منظفات', 'slug': 'cleaning', 'parent_id': null},
];

typedef _Call = ({String path, Map<String, dynamic>? query});

class _Host {
  _Host(this.router, this.calls, this.writes);

  final GoRouter router;
  final List<_Call> calls;
  final FakeAuthWrites writes;

  List<_Call> to(String path) => [
    for (final call in calls)
      if (call.path == path) call,
  ];
}

Future<_Host> _pump(
  WidgetTester tester, {
  double height = 2400,
  double width = 390,
  String? storeName,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final calls = <_Call>[];
  final transport = FakeTransport((path, query) async {
    calls.add((path: path, query: query));
    switch (path) {
      case '/categories':
        return _categories;
      case '/stores/abu-saleem':
        return storeName == null ? _store() : _store(name: storeName);
      case '/products':
        return _page([_card(9, 9000), _card(8, 8000)]);
      case '/search':
        return {
          ..._page([_card(5, 5000)]),
          'search': {'q': query?['q']},
        };
      case '/stores/abu-saleem/reviews':
        return _page([
          for (var i = 0; i < _ratings.length; i++)
            {
              'id': i + 1,
              'rating': _ratings[i],
              'comment': 'تعليق رقم ${i + 1}',
              'seller_reply': i == 0 ? 'شكراً لك' : null,
              'created_at': '2026-11-0${i + 1}T10:00:00Z',
            },
        ]);
      case '/favorites':
      case '/product-watches':
      case '/followed-stores':
        return _page(const []);
    }
    throw const ApiException(ApiFailureKind.notFound, 'no');
  });
  final writes = FakeAuthWrites((method, path, data) async => null);
  final router = GoRouter(
    initialLocation: '/s/abu-saleem',
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const Scaffold(),
        routes: browseRoutes(),
      ),
      ...flowRoutes(),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appConfigProvider.overrideWithValue(_config),
        tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
        apiTransportProvider.overrideWith((ref) => transport),
        authTransportProvider.overrideWithValue(writes),
      ],
      child: MaterialApp.router(
        theme: dooryTheme(),
        locale: const Locale('ar'),
        routerConfig: router,
        builder: (context, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(find.byType(StoreScreen), findsOneWidget);
  return _Host(router, calls, writes);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _openTab(WidgetTester tester, String label) => _tap(
  tester,
  find.descendant(
    of: find.byKey(const ValueKey('store-tabs')),
    matching: find.text(label),
  ),
);

void main() {
  testWidgets('header: Follow on the name line (left), search, share, '
      'no message button', (tester) async {
    await _pump(tester);
    final name = find.text('بقالية أبو سليم').first;
    final follow = find.byKey(const ValueKey('store-follow'));
    expect(follow, findsOneWidget);
    expect(
      find.descendant(of: follow, matching: find.text(StoreStrings.follow)),
      findsOneWidget,
    );
    final nameRect = tester.getRect(name);
    final followRect = tester.getRect(follow);
    // Same line as the name, at its RTL end (to the left of it).
    expect(
      (followRect.center.dy - nameRect.center.dy).abs(),
      lessThan(nameRect.height),
    );
    expect(followRect.right, lessThanOrEqualTo(nameRect.left));
    // Follower count sits under Follow as small text, like the PDP.
    final followers = find.byKey(const ValueKey('store-followers'));
    expect(followers, findsOneWidget);
    expect(tester.widget<Text>(followers).data, PdpStrings.followers(12));
    // Only once: moved out of the stats line, not duplicated.
    expect(find.text(PdpStrings.followers(12)), findsOneWidget);
    final followersRect = tester.getRect(followers);
    expect(followersRect.top, greaterThanOrEqualTo(followRect.bottom));
    expect((followersRect.center.dx - followRect.center.dx).abs(), lessThan(1));
    expect(
      tester.widget<Text>(followers).style?.fontSize,
      lessThan(tester.widget<Text>(name).style!.fontSize!),
    );
    // Name a bit smaller than the page title; Follow a bit wider.
    expect(tester.widget<Text>(name).style?.fontSize, 20);
    expect(followRect.width, greaterThanOrEqualTo(88));

    // Search pill where Follow used to be, share beside it.
    final search = find.byKey(const ValueKey('store-search'));
    expect(search, findsOneWidget);
    expect(find.text(StoreStrings.searchHint), findsOneWidget);
    expect(tester.getRect(search).top, greaterThan(followRect.bottom));
    final share = find.byTooltip(DooryStrings.copyLink);
    expect(share, findsOneWidget);
    expect(
      (tester.getCenter(share).dy - tester.getCenter(search).dy).abs(),
      lessThan(4),
    );
    // «مراسلة المتجر» is back, between search and share, as before.
    final message = find.byTooltip(ShopStrings.messageStore);
    expect(message, findsOneWidget);
    expect(
      find.descendant(
        of: message,
        matching: find.byIcon(Icons.chat_bubble_outline),
      ),
      findsOneWidget,
    );
    final messageX = tester.getCenter(message).dx;
    expect(messageX, lessThan(tester.getRect(search).left));
    expect(messageX, greaterThan(tester.getCenter(share).dx));
    await tester.tap(message);
    await tester.pumpAndSettle();
    expect(
      find.text(DooryStrings.notWiredFeature(ShopStrings.messageStoreFeature)),
      findsOneWidget,
    );
    // Step 3: the original card had no other comment/review button; the
    // rating stays plain text.
    expect(find.byIcon(Icons.rate_review_outlined), findsNothing);
    expect(find.byIcon(Icons.comment_outlined), findsNothing);
  });

  for (final width in [390.0, 360.0]) {
    testWidgets('header and tabs fit at ${width.toInt()}px', (tester) async {
      await _pump(tester, width: width);
      expect(tester.takeException(), isNull);
      final follow = tester.getRect(find.byKey(const ValueKey('store-follow')));
      final info = tester.getRect(find.byKey(const ValueKey('store-info')));
      final followers = tester.getRect(
        find.byKey(const ValueKey('store-followers')),
      );
      expect(follow.left, greaterThanOrEqualTo(0));
      expect(followers.left, greaterThanOrEqualTo(0));
      expect(info.left, greaterThanOrEqualTo(follow.right));

      // Card content sits on the page's 16dp side gutter.
      final logo = tester.getRect(find.byKey(const ValueKey('store-logo')));
      final group = tester.getRect(
        find.byKey(const ValueKey('store-follow-group')),
      );
      final search = tester.getRect(find.byKey(const ValueKey('store-search')));
      final message = tester.getRect(find.byTooltip(ShopStrings.messageStore));
      final share = tester.getRect(find.byTooltip(DooryStrings.copyLink));
      expect(logo.right, width - 16);
      expect(search.right, width - 16);
      expect(group.left, 16);
      expect(share.left, 16);

      // Logo, name group and Follow + count share one vertical centre.
      final nameGroup = tester.getRect(
        find
            .ancestor(
              of: find.byKey(const ValueKey('store-name')),
              matching: find.byType(Column),
            )
            .first,
      );
      expect((nameGroup.center.dy - logo.center.dy).abs(), lessThan(1));
      expect((group.center.dy - logo.center.dy).abs(), lessThan(1));

      // Search, message and share: equal heights, one centre line.
      expect(search.height, 40);
      expect(message.height, search.height);
      expect(share.height, search.height);
      expect(message.center.dy, search.center.dy);
      expect(share.center.dy, search.center.dy);
      // Equal 8dp gaps between them.
      expect(search.left - message.right, 8);
      expect(message.left - share.right, 8);

      // Red sample verified badge beside the name, before ⓘ.
      final verified = find.byKey(const ValueKey('store-verified'));
      expect(verified, findsOneWidget);
      final badge = tester.getRect(verified);
      final name = tester.getRect(find.byKey(const ValueKey('store-name')));
      expect(badge.right, lessThanOrEqualTo(name.left));
      expect(badge.left, greaterThanOrEqualTo(info.right));
      expect((badge.center.dy - name.center.dy).abs(), lessThan(2));
      expect(tester.widget<Icon>(verified).color, DooryColors.backendMissing);

      await _openTab(tester, StoreStrings.tabProducts);
      expect(tester.takeException(), isNull);
      await _openTab(tester, StoreStrings.tabReviews);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a long name ellipsizes first; badge and ⓘ stay visible at '
      '360px', (tester) async {
    await _pump(
      tester,
      width: 360,
      storeName: 'متجر البقالة والخضار والفواكه الطازجة في حي الإنشاءات',
    );
    expect(tester.takeException(), isNull);
    final nameFinder = find.byKey(const ValueKey('store-name'));
    expect(
      tester.renderObject<RenderParagraph>(nameFinder).didExceedMaxLines,
      isTrue,
    );
    final name = tester.getRect(nameFinder);
    final badge = tester.getRect(find.byKey(const ValueKey('store-verified')));
    final info = tester.getRect(find.byKey(const ValueKey('store-info')));
    final group = tester.getRect(
      find.byKey(const ValueKey('store-follow-group')),
    );
    expect(badge.width, 16);
    expect(badge.right, lessThanOrEqualTo(name.left));
    expect(info.right, lessThanOrEqualTo(badge.left));
    expect(info.left, greaterThan(group.right));
  });

  testWidgets('ⓘ opens the store info sheet (old «عن المتجر» tab)', (
    tester,
  ) async {
    await _pump(tester);
    final info = find.byKey(const ValueKey('store-info'));
    expect(info, findsOneWidget);
    // On the name line, between the name and Follow.
    final name = tester.getRect(find.text('بقالية أبو سليم').first);
    final follow = tester.getRect(find.byKey(const ValueKey('store-follow')));
    final infoRect = tester.getRect(info);
    expect(infoRect.right, lessThanOrEqualTo(name.left));
    expect(infoRect.left, greaterThanOrEqualTo(follow.right));
    await _tap(tester, info);
    final sheet = find.byKey(const ValueKey('store-info-sheet'));
    expect(sheet, findsOneWidget);
    Finder inSheet(Finder f) => find.descendant(of: sheet, matching: f);
    expect(inSheet(find.text(ShopStrings.aboutStore)), findsOneWidget);
    expect(inSheet(find.text(ShopStrings.noStoreDescription)), findsOneWidget);
    expect(inSheet(find.text(DooryStrings.area)), findsOneWidget);
    expect(inSheet(find.text('الإنشاءات')), findsOneWidget);
    expect(inSheet(find.text(ShopStrings.city)), findsOneWidget);
    expect(inSheet(find.text(ShopStrings.delivery)), findsOneWidget);
    final report = inSheet(find.text(ShopStrings.reportStore));
    expect(report, findsOneWidget);
    await _tap(tester, report);
    expect(
      find.text(DooryStrings.notWiredFeature(ShopStrings.reportFeature)),
      findsOneWidget,
    );
  });

  testWidgets('tabs: home, products, reviews in that order, orange', (
    tester,
  ) async {
    await _pump(tester);
    final bar = tester.widget<TabBar>(find.byKey(const ValueKey('store-tabs')));
    expect(
      // MD-53: the labels are custom tab children (full-width text).
      [
        for (final tab in bar.tabs)
          tester
              .widget<Text>(
                find.descendant(
                  of: find.byWidget(tab),
                  matching: find.byType(Text),
                ),
              )
              .data,
      ],
      [StoreStrings.tabHome, StoreStrings.tabProducts, StoreStrings.tabReviews],
    );
    expect(bar.labelColor, const Color(0xFFF27A1A));
    expect(bar.indicatorColor, const Color(0xFFF27A1A));
    expect(find.text(ShopStrings.aboutStore), findsNothing);
  });

  testWidgets('home tab: banner, best sellers, exclusive, campaigns, '
      'then the store grid', (tester) async {
    await _pump(tester, height: 3200);
    final order = [
      'store-home-banner',
      'store-home-best',
      'store-home-exclusive',
      'store-home-campaigns',
      'store-home-others',
    ];
    final tops = [
      for (final key in order) tester.getRect(find.byKey(ValueKey(key))).top,
    ];
    for (var i = 1; i < tops.length; i++) {
      expect(tops[i], greaterThan(tops[i - 1]), reason: order[i]);
    }
    expect(find.text('1/5'), findsWidgets);
    expect(find.text(StoreStrings.shopNow), findsWidgets);
    expect(find.text(StoreStrings.bestSellers), findsOneWidget);
    expect(find.text(StoreStrings.exclusiveOffers), findsOneWidget);
    expect(find.text(StoreStrings.campaigns), findsOneWidget);
    expect(find.text(StoreStrings.otherProducts), findsOneWidget);
    // Unsupported sections are marked.
    expect(find.text(StoreStrings.unsupported), findsNWidgets(3));
    // The grid shows the store's products (page 1 of GET /stores/{slug}).
    final others = tester.getRect(
      find.byKey(const ValueKey('store-home-others')),
    );
    final gridCards = find
        .text('منتج رقم 6')
        .evaluate()
        .where((e) => tester.getRect(find.byWidget(e.widget)).top > others.top);
    expect(gridCards, isNotEmpty);

    // Best sellers «عرض الكل» uses the Home shelf button at the far left
    // with the same end inset as a Home ProductShelf header.
    final best = find.byKey(const ValueKey('store-home-best'));
    final bestViewAll = find.descendant(
      of: best,
      matching: find.text(DooryStrings.viewAll),
    );
    expect(
      find.descendant(of: best, matching: find.byType(ShelfViewAllButton)),
      findsOneWidget,
    );
    final storeRect = tester.getRect(bestViewAll);

    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appConfigProvider.overrideWithValue(_config),
          tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
        ],
        child: MaterialApp(
          theme: dooryTheme(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SingleChildScrollView(
                child: ProductShelf(
                  title: StoreStrings.bestSellers,
                  onViewAll: () {},
                  products: const [
                    ProductCardModel(id: 1, slug: '1-item', name: 'منتج'),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final homeRect = tester.getRect(find.text(DooryStrings.viewAll));
    expect(storeRect.left, homeRect.left);
    expect(storeRect.width, homeRect.width);
    expect(storeRect.left, lessThan(40));
  });

  testWidgets('«منتجات أخرى من متجر هذا البائع» is not ellipsized at 360px', (
    tester,
  ) async {
    await _pump(tester, width: 360, height: 3200);
    final title = find.descendant(
      of: find.byKey(const ValueKey('store-home-others-title')),
      matching: find.text(StoreStrings.otherProducts),
    );
    expect(title, findsOneWidget);
    final text = tester.widget<Text>(title);
    expect(text.maxLines, isNull);
    expect(text.overflow, isNot(TextOverflow.ellipsis));
    final paragraph = tester.renderObject<RenderParagraph>(title);
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(paragraph.text.toPlainText(), StoreStrings.otherProducts);
    expect(tester.takeException(), isNull);
  });

  testWidgets('products tab: the categories listing chip bar, sort sheet '
      'and price / category sheets, scoped to GET /products?store', (
    tester,
  ) async {
    final host = await _pump(tester);
    await _openTab(tester, StoreStrings.tabProducts);
    final chips = find.byKey(const ValueKey('store-product-chips'));
    // The very same widget as the categories listing.
    expect(tester.widget(chips), isA<ListingChipBar>());
    double x(String label) => tester
        .getCenter(
          find.descendant(of: chips, matching: find.textContaining(label)),
        )
        .dx;
    // RTL: listing chips first, then the store shortcuts.
    final labels = [
      CatalogStrings.sort,
      CatalogStrings.filter,
      CatalogStrings.price,
      CatalogStrings.category,
      StoreStrings.flashDeals,
      StoreStrings.bestSellers,
      StoreStrings.newest,
    ];
    for (var i = 1; i < labels.length; i++) {
      expect(x(labels[i]), lessThan(x(labels[i - 1])), reason: labels[i]);
    }
    expect(find.text(DooryStrings.productCount(6)), findsOneWidget);
    // Shortcut chips match the listing chip height.
    expect(
      tester
          .getSize(
            find
                .ancestor(
                  of: find.textContaining(StoreStrings.flashDeals),
                  matching: find.byType(Material),
                )
                .first,
          )
          .height,
      DooryFilterChip.height,
    );

    // Sort: the listing's sheet with the same rows; unsupported ones greyed.
    await _tap(
      tester,
      find.descendant(of: chips, matching: find.text(CatalogStrings.sort)),
    );
    for (final row in catalogSortRows) {
      expect(find.text(row.label), findsWidgets, reason: row.label);
    }
    expect(find.text(CatalogStrings.unsupported), findsWidgets);
    await _tap(tester, find.text(CatalogStrings.sortPriceHigh));
    final sorted = host.to('/products').last.query!;
    expect(sorted['store'], '3');
    expect(sorted['sort'], 'price_desc');
    expect(find.text('منتج رقم 9'), findsWidgets);

    // Price chip: the listing's price sheet.
    await _tap(
      tester,
      find.descendant(of: chips, matching: find.text(CatalogStrings.price)),
    );
    await tester.enterText(find.byType(TextField).first, '2000');
    await tester.pumpAndSettle();
    await _tap(tester, find.text(CatalogStrings.apply).last);
    final priced = host.to('/products').last.query!;
    expect(priced['store'], '3');
    expect(priced['min_price_syp'], 2000);
    expect(priced['sort'], 'price_desc');

    // Category chip: the listing's category sheet with top-level categories.
    await _tap(
      tester,
      find.descendant(of: chips, matching: find.text(CatalogStrings.category)),
    );
    await _tap(tester, find.text('منظفات').last);
    await _tap(tester, find.text(CatalogStrings.apply).last);
    final categorised = host.to('/products').last.query!;
    expect(categorised['store'], '3');
    expect(categorised['category'], 4);
    expect(categorised['min_price_syp'], 2000);

    // Shortcuts the server lacks say so (scroll the chip row to them).
    final flash = find.descendant(
      of: chips,
      matching: find.textContaining(StoreStrings.flashDeals),
    );
    await tester.drag(
      find.descendant(of: chips, matching: find.byType(Scrollable)).first,
      Offset(60 - tester.getCenter(flash).dx, 0),
    );
    await tester.pumpAndSettle();
    await tester.tap(flash);
    await tester.pumpAndSettle();
    expect(find.text(StoreStrings.chipUnsupported), findsOneWidget);
  });

  testWidgets('products tab: filter opens the listing filter screen with a '
      'store-scoped live count', (tester) async {
    final host = await _pump(tester);
    await _openTab(tester, StoreStrings.tabProducts);
    final chips = find.byKey(const ValueKey('store-product-chips'));
    final before = host.to('/products').length;
    await _tap(
      tester,
      find.descendant(of: chips, matching: find.text(CatalogStrings.filter)),
    );
    expect(find.byType(ListingFilterScreen), findsOneWidget);
    // Same groups as the listing: price, category, brand (unsupported).
    expect(find.text(CatalogStrings.price), findsWidgets);
    expect(find.text(CatalogStrings.category), findsWidgets);
    expect(find.text(CatalogStrings.brand), findsWidgets);
    expect(find.text(CatalogStrings.unsupported), findsWidgets);
    final counts = host.to('/products').skip(before).toList();
    expect(counts, isNotEmpty);
    expect(counts.last.query!['store'], '3');
    expect(counts.last.query!['per_page'], 1);

    // «مزيد من الفلاتر»: shown once, gone after the tap, extra rows stay.
    final more = find.byKey(const ValueKey('filter-more'));
    expect(more, findsOneWidget);
    expect(find.text(CatalogStrings.moreFilters), findsOneWidget);
    expect(find.text(CatalogStrings.gender), findsNothing);
    await tester.ensureVisible(more);
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(more, findsNothing);
    expect(find.text(CatalogStrings.moreFilters), findsNothing);
    for (final label in [
      CatalogStrings.gender,
      CatalogStrings.promo,
      CatalogStrings.campaign,
      CatalogStrings.size,
      CatalogStrings.color,
      CatalogStrings.discounted,
      CatalogStrings.productType,
    ]) {
      await tester.ensureVisible(find.text(label));
      expect(find.text(label), findsOneWidget, reason: label);
    }
  });

  testWidgets('in-store search uses GET /search?store and opens products', (
    tester,
  ) async {
    final host = await _pump(tester);
    await tester.enterText(find.byKey(const ValueKey('store-search')), 'زيت');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    final query = host.to('/search').single.query!;
    expect(query['q'], 'زيت');
    expect(query['store'], '3');
    expect(find.text(StoreStrings.searchResults('زيت')), findsOneWidget);
    expect(find.text('منتج رقم 5'), findsWidgets);

    await _tap(tester, find.byTooltip(StoreStrings.clearSearch));
    expect(find.text(StoreStrings.searchResults('زيت')), findsNothing);
    expect(find.text(DooryStrings.productCount(6)), findsOneWidget);
  });

  testWidgets('reviews tab: summary, photo strip, cards and «عرض الكل»', (
    tester,
  ) async {
    await _pump(tester);
    await _openTab(tester, StoreStrings.tabReviews);
    final summary = find.byKey(const ValueKey('store-rating-summary'));
    expect(
      find.descendant(of: summary, matching: find.text('3.9')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: summary,
        matching: find.text(StoreStrings.reviewPolicy),
      ),
      findsOneWidget,
    );
    // Rating on the right (start), policy on the left (end).
    expect(
      tester.getCenter(find.text('3.9')).dx,
      greaterThan(tester.getCenter(find.text(StoreStrings.reviewPolicy)).dx),
    );
    expect(find.byKey(const ValueKey('store-review-photos')), findsOneWidget);
    expect(find.text(StoreStrings.photoReviews), findsOneWidget);
    expect(find.byType(StoreReviewCard), findsNWidgets(storeReviewsPreview));
    expect(find.text(StoreStrings.buyer), findsWidgets);
    expect(find.textContaining(StoreStrings.maskedName), findsWidgets);
    expect(find.text('تعليق رقم 1'), findsOneWidget);
    expect(find.text('${StoreStrings.sellerReply}: شكراً لك'), findsOneWidget);
    expect(find.text(StoreStrings.helpfulMissing), findsWidgets);
    expect(find.byIcon(Icons.more_vert), findsWidgets);

    await _tap(tester, find.byKey(const ValueKey('store-reviews-all')));
    expect(find.byType(StoreReviewsScreen), findsOneWidget);
    expect(find.text(StoreStrings.productReviewsTitle), findsOneWidget);
  });

  testWidgets('full reviews page: star chips with counts filter the list', (
    tester,
  ) async {
    final host = await _pump(tester, height: 3200);
    host.router.push('/s/abu-saleem/reviews');
    await tester.pumpAndSettle();
    expect(find.byType(StoreReviewsScreen), findsOneWidget);
    expect(find.text(StoreStrings.filterByStars), findsOneWidget);
    expect(find.byType(StoreReviewCard), findsNWidgets(_ratings.length));
    expect(find.text(StoreStrings.starChip(5, 3)), findsOneWidget);
    expect(find.text(StoreStrings.starChip(4, 1)), findsOneWidget);
    expect(find.text(StoreStrings.starChip(1, 1)), findsOneWidget);
    expect(find.byKey(const ValueKey('store-review-photos')), findsOneWidget);
    // All pages loaded: no partial-count note.
    expect(find.text(StoreStrings.countsPartial), findsNothing);

    await _tap(tester, find.byKey(const ValueKey('store-star-5')));
    expect(find.byType(StoreReviewCard), findsNWidgets(3));
    await _tap(tester, find.byKey(const ValueKey('store-star-3')));
    expect(find.byType(StoreReviewCard), findsOneWidget);
    expect(find.text('تعليق رقم 4'), findsOneWidget);
    await _tap(tester, find.text(StoreStrings.allStars));
    expect(find.byType(StoreReviewCard), findsNWidgets(_ratings.length));
  });

  testWidgets('guest Follow still goes to login and writes nothing', (
    tester,
  ) async {
    final host = await _pump(tester);
    await _tap(tester, find.byKey(const ValueKey('store-follow')));
    final login = tester.widget<LoginScreen>(find.byType(LoginScreen));
    expect(login.fromGate, isTrue);
    expect(login.next, '/s/abu-saleem');
    expect(host.writes.accountCalls, isEmpty);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(LoginScreen)),
    );
    expect(container.read(localIdSetProvider(followedStoresKey)), isEmpty);
  });
}
