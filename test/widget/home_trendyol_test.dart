import 'package:doory_mobile/app/app.dart';
import 'package:doory_mobile/app/router.dart';
import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/l10n/doory_strings.dart';
import 'package:doory_mobile/core/l10n/home_strings.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/theme/doory_colors.dart';
import 'package:doory_mobile/core/widgets/product_card.dart';
import 'package:doory_mobile/core/widgets/sample_badge.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/models/product_query.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/categories/categories_screen.dart';
import 'package:doory_mobile/features/home/brand_screens.dart';
import 'package:doory_mobile/features/home/home_brands.dart';
import 'package:doory_mobile/features/home/home_categories.dart';
import 'package:doory_mobile/features/home/home_screen.dart';
import 'package:doory_mobile/features/home/home_sections.dart';
import 'package:doory_mobile/features/home/home_widgets.dart';
import 'package:doory_mobile/features/listing/listing_screen.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_transport.dart';

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

Map<String, dynamic> _card(int id, String name, {int? discount}) => {
  'id': id,
  'slug': '$id-item',
  'name': name,
  'store_name': 'فرن الياسمين',
  'store_slug': 'furn-al-yasmin',
  'available': true,
  // Discounted cards get a short price: the test font draws every glyph as
  // a wide square, so «-30%» + «6,000 ل.س» would not fit a shelf card here.
  'price_syp': discount == null ? 6000 : 600,
  'can_purchase': true,
  if (discount != null) ...{
    'compare_at_syp': 900,
    'discount_percent': discount,
  },
};

const _categories = [
  {'id': 3, 'name': 'بقالة', 'slug': 'grocery', 'parent_id': null, 'level': 1},
  {'id': 31, 'name': 'حبوب', 'slug': 'grains', 'parent_id': 3, 'level': 2},
  {'id': 32, 'name': 'زيوت', 'slug': 'oils', 'parent_id': 3, 'level': 2},
];

class _Server {
  _Server({this.withProducts = true, this.lastPage = 1, this.latestCount = 1});

  /// Cards in «وصل حديثًا» (enough to make its rail scroll).
  final int latestCount;

  /// False: no product cards anywhere (narrow-screen header checks; the test
  /// font makes shelf cards overflow below ≈ 176 dp).
  final bool withProducts;

  /// `meta.last_page` of `/products`.
  final int lastPage;

  final productQueries = <Map<String, dynamic>>[];

  late final transport = FakeTransport((path, query) async {
    switch (path) {
      case '/home':
        return {
          'delivery_promise': {'message_ar': 'عادةً في نفس اليوم داخل حمص'},
          'banners': [],
          'featured': [if (withProducts) _card(1, 'خبز تنور بلدي')],
          'latest': [
            if (withProducts)
              for (var i = 0; i < latestCount; i++)
                _card(2 + i * 1000, 'حليب طازج $i'),
          ],
          'flash_sales': [],
          'flash_sale_products': [],
          'brands': [
            {
              'id': 7,
              'slug': 'alfurat',
              'name': 'الفرات',
              'logo_url': null,
              'product_count': 50,
            },
          ],
        };
      case '/categories':
        return _categories;
      case '/meta/status':
        return {'maintenance_active': false};
      case '/brands':
        return {
          'data': [
            {'id': 7, 'name': 'الفرات', 'product_count': 50},
            {'id': 8, 'name': 'بدر', 'product_count': 50},
          ],
          'meta': {'page': 1, 'per_page': 24, 'total': 2, 'last_page': 1},
        };
      case '/products':
        productQueries.add(Map<String, dynamic>.from(query ?? const {}));
        if (!withProducts) {
          throw const ApiException(ApiFailureKind.notFound, 'no');
        }
        return {
          'data': [
            _card(101, 'زيت زيتون', discount: 30),
            _card(102, 'لبنة بلدية', discount: 20),
            _card(103, 'عسل جبلي', discount: 10),
            _card(104, 'برغل ناعم'),
            _card(105, 'عدس أحمر'),
            _card(106, 'رز مصري'),
          ],
          'meta': {
            'page': query?['page'] ?? 1,
            'per_page': 24,
            'total': 6,
            'last_page': lastPage,
          },
        };
    }
    throw const ApiException(ApiFailureKind.notFound, 'no');
  });
}

Future<ProviderContainer> _pumpHome(
  WidgetTester tester,
  _Server server, {
  // Tall enough that every Home section is laid out at once; wide enough
  // that shelf cards reach their 176 dp maximum with the test font.
  Size size = const Size(1200, 9000),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiTransportProvider.overrideWith((ref) => server.transport),
        appConfigProvider.overrideWithValue(_config),
      ],
      child: const DooryApp(),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(DooryApp)));
}

Uri _location(ProviderContainer container) =>
    container.read(routerProvider).routerDelegate.currentConfiguration.uri;

/// Location of the page on top (a push does not change the router's base).
Uri _topPage(WidgetTester tester) =>
    GoRouterState.of(tester.element(find.byType(Scaffold).last)).uri;

void main() {
  group('ProductsQuery brand filter', () {
    test('/products sends brand_id, /search keeps brand', () {
      const query = ProductsQuery(brandId: 7, q: 'زيت');
      final products = query.toQuery(search: false)!;
      expect(products['brand_id'], 7);
      expect(products.containsKey('brand'), isFalse);

      final search = query.toQuery(search: true)!;
      expect(search['brand'], 7);
      expect(search.containsKey('brand_id'), isFalse);

      final none = const ProductsQuery().toQuery(search: false)!;
      expect(none.containsKey('brand_id'), isFalse);
      expect(none.containsKey('brand'), isFalse);
    });
  });

  testWidgets('Home shows the nine sections in order, then the kept pieces', (
    tester,
  ) async {
    await _pumpHome(tester, _Server());

    double top(Finder finder) {
      expect(finder, findsWidgets);
      return tester.getTopLeft(finder.first).dy;
    }

    final order = <Finder>[
      find.byType(HomeCategoryChip),
      find.text(HomeStrings.sampleBanners.first.$1),
      find.text(HomeStrings.brandsTitle),
      find.text(HomeStrings.dealsTitle),
      find.text(DooryStrings.featured),
      find.text(DooryStrings.latest),
      find.text(HomeStrings.bundlesTitle),
      find.text(HomeStrings.feedTitle),
      find.text(DooryStrings.popularCategories),
      find.text('عادةً في نفس اليوم داخل حمص'),
      find.text(DooryStrings.aboutTitle),
    ];
    final tops = [for (final finder in order) top(finder)];
    for (var i = 1; i < tops.length; i++) {
      expect(
        tops[i],
        greaterThan(tops[i - 1]),
        reason: 'section ${i + 1} must sit below section $i',
      );
    }
    // «فئات شائعة» shows level 1 and level 2.
    expect(find.text('حبوب'), findsWidgets);
    expect(find.text('زيوت'), findsWidgets);
  });

  testWidgets('samples carry the red «تجريبي» marker; real shelves do not', (
    tester,
  ) async {
    await _pumpHome(tester, _Server());

    // Banner (empty on the server), «عروض اليوم» (no flash items) and
    // «مجموعات للتصفح» (no endpoint).
    expect(find.byType(SampleBadge), findsNWidgets(3));
    expect(find.text(HomeStrings.sample), findsNWidgets(3));
    expect(
      find.descendant(
        of: find.byType(HomeDealsSection),
        matching: find.byType(SampleBadge),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(HomeBundlesSection),
        matching: find.byType(SampleBadge),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(HomeBrandsRow),
        matching: find.byType(SampleBadge),
      ),
      findsNothing,
    );
    // The deals sample keeps only discounted products.
    expect(
      find.descendant(
        of: find.byType(HomeDealsSection),
        matching: find.textContaining('زيت زيتون', findRichText: true),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(HomeDealsSection),
        matching: find.textContaining('رز مصري', findRichText: true),
      ),
      findsNothing,
    );
    expect(find.byType(CountdownPill), findsOneWidget);
  });

  testWidgets('a category chip opens that category listing (MD-60)', (
    tester,
  ) async {
    final container = await _pumpHome(tester, _Server());
    await tester.tap(find.byType(HomeCategoryChip).first);
    await tester.pumpAndSettle();
    // Was the Categories tab rail (`/categories/browse?root=`) before MD-60.
    expect(_location(container).path, isNot('/categories/browse'));
    expect(_topPage(tester).path, '/c/grocery');
    expect(find.byType(ListingScreen), findsOneWidget);
    expect(find.byType(CategoriesScreen), findsNothing);
  });

  testWidgets('a brand tile opens its own listing filtered by brand_id', (
    tester,
  ) async {
    final server = _Server();
    await _pumpHome(tester, server);
    server.productQueries.clear();

    await tester.tap(find.byType(HomeBrandTile).first);
    await tester.pumpAndSettle();
    expect(_topPage(tester).path, '/b/7');
    expect(find.byType(BrandListingScreen), findsOneWidget);
    expect(server.productQueries, isNotEmpty);
    expect(server.productQueries.last['brand_id'], 7);
    expect(server.productQueries.last.containsKey('brand'), isFalse);
  });

  testWidgets('brands «عرض الكل» opens the all-brands page', (tester) async {
    await _pumpHome(tester, _Server());
    await tester.tap(
      find.descendant(
        of: find.byType(HomeBrandsRow),
        matching: find.text(DooryStrings.viewAll),
      ),
    );
    await tester.pumpAndSettle();
    expect(_topPage(tester).path, '/brands');
    expect(find.byType(BrandsScreen), findsOneWidget);
    expect(find.text('بدر'), findsOneWidget);
  });

  testWidgets('MD-28: the brands title shows in full, never ellipsized', (
    tester,
  ) async {
    await _pumpHome(
      tester,
      _Server(withProducts: false),
      size: const Size(320, 3000),
    );
    final title = find.text(HomeStrings.brandsTitle);
    expect(title, findsOneWidget);
    final text = tester.widget<Text>(title);
    expect(text.overflow, isNot(TextOverflow.ellipsis));
    final paragraph = tester.renderObject<RenderParagraph>(title);
    expect(paragraph.didExceedMaxLines, isFalse);
    // Laid out at its full width (then scaled down to fit), not clipped.
    expect(
      paragraph.size.width,
      greaterThanOrEqualTo(paragraph.getMaxIntrinsicWidth(double.infinity)),
    );
    expect(
      find.descendant(
        of: find.byType(HomeBrandsRow),
        matching: find.text(DooryStrings.viewAll),
      ),
      findsOneWidget,
    );
  });

  testWidgets('MD-28: every «عرض الكل» sits at the far end of its header', (
    tester,
  ) async {
    await _pumpHome(tester, _Server());
    final headers = find.byWidgetPredicate(
      (widget) => widget is HomeSectionHeader && widget.onViewAll != null,
    );
    // Brands, «مختارات», «وصل حديثًا».
    expect(headers, findsNWidgets(3));
    for (final header in headers.evaluate()) {
      final headerRect = tester.getRect(find.byWidget(header.widget));
      final button = find.descendant(
        of: find.byWidget(header.widget),
        matching: find.byType(TextButton),
      );
      final buttonRect = tester.getRect(button);
      // RTL: the end side is the left; same 12 dp inset in every header.
      expect(buttonRect.left - headerRect.left, moreOrLessEquals(12));
    }
    // «مختارات» (white) and «وصل حديثًا» (tinted, inside the 8 dp margin)
    // use the same shared header.
    expect(
      find.descendant(
        of: find.byType(HomeProductSection),
        matching: find.byType(HomeSectionHeader),
      ),
      findsNWidgets(2),
    );
  });

  testWidgets('MD-28: the feed shows one page; scrolling loads nothing more', (
    tester,
  ) async {
    final server = _Server(lastPage: 5);
    await _pumpHome(tester, server, size: const Size(1200, 1600));
    final scroll = find.descendant(
      of: find.byType(HomeScreen),
      matching: find.byType(CustomScrollView),
    );
    for (var i = 0; i < 6; i++) {
      await tester.drag(scroll.first, const Offset(0, -3000));
      await tester.pumpAndSettle();
    }
    final feedPages = [
      for (final query in server.productQueries)
        if (query['per_page'] == 24 && !query.containsKey('category'))
          query['page'],
    ];
    expect(feedPages, [2]);
    expect(find.text('عرض المزيد'), findsNothing);
    expect(
      find.widgetWithText(OutlinedButton, DooryStrings.viewAll),
      findsOneWidget,
    );
  });

  testWidgets('MD-28: the feed «عرض الكل» opens the full product listing', (
    tester,
  ) async {
    await _pumpHome(tester, _Server());
    final button = find.widgetWithText(OutlinedButton, DooryStrings.viewAll);
    expect(button, findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle();
    final page = _topPage(tester);
    expect(page.path, '/products');
    expect(page.queryParameters['collection'], 'latest');
    expect(find.byType(ListingScreen), findsOneWidget);
  });

  testWidgets(
    'MD-29: tinted sections clip their rail inside a fixed, inset box',
    (tester) async {
      await _pumpHome(tester, _Server(latestCount: 10));
      const screenWidth = 1200.0;

      for (final section in [
        find.byType(HomeDealsSection),
        find.byType(HomeProductSection).at(1),
      ]) {
        final box = find.descendant(
          of: section,
          matching: find.byType(HomeTintedBox),
        );
        expect(box, findsOneWidget);
        final clip = find
            .descendant(of: box, matching: find.byType(ClipRRect))
            .first;
        final rail = find.descendant(of: box, matching: find.byType(HomeRail));
        // The rail lives inside the rounded clip.
        expect(
          find.descendant(of: clip, matching: find.byType(HomeRail)),
          findsOneWidget,
        );
        final before = tester.getRect(clip);
        expect(before.left, moreOrLessEquals(8));
        expect(before.right, moreOrLessEquals(screenWidth - 8));
        expect(
          tester.widget<ClipRRect>(clip).borderRadius,
          BorderRadius.circular(16),
        );

        // MD-30: the rail's clipped viewport sits a fixed 16 dp in from the
        // box on both sides; the first card starts right at its edge (no
        // scrolling side padding).
        final railClip = find
            .descendant(
              of: find.descendant(
                of: box,
                matching: find.byType(HomeTintedRail),
              ),
              matching: find.byType(ClipRect),
            )
            .first;
        void expectInset() {
          final outer = tester.getRect(clip);
          final inner = tester.getRect(railClip);
          expect(inner.left - outer.left, moreOrLessEquals(16));
          expect(outer.right - inner.right, moreOrLessEquals(16));
        }

        expectInset();
        final firstCard = find
            .descendant(of: rail, matching: find.byType(ProductCard))
            .first;
        // RTL: the first card sits at the right edge of the viewport.
        expect(
          tester.getRect(firstCard).right,
          moreOrLessEquals(tester.getRect(railClip).right),
        );
        final border =
            (tester
                        .widget<DecoratedBox>(
                          find
                              .descendant(
                                of: box,
                                matching: find.byType(DecoratedBox),
                              )
                              .first,
                        )
                        .decoration
                    as BoxDecoration)
                .border!
                .top;
        expect(border.width, HomeTintedBox.borderWidth);
        expect(border.color, isNot(DooryColors.border));

        await tester.drag(rail, const Offset(600, 0));
        await tester.pumpAndSettle();
        expect(tester.getRect(clip), before);
        expectInset();
      }

      // «وصل حديثًا» really scrolled (10 cards are wider than the box).
      final latestList = find.descendant(
        of: find.byType(HomeProductSection).at(1),
        matching: find.byType(Scrollable),
      );
      final position = tester.state<ScrollableState>(latestList.first).position;
      expect(position.pixels, greaterThan(0));
    },
  );
}
