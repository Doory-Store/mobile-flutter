// MD-39: category / brand images from the backend, and the whole product
// card opening the product page.
import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/l10n/doory_strings.dart';
import 'package:doory_mobile/core/network/auth_token.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/core/widgets/card_image_carousel.dart';
import 'package:doory_mobile/core/widgets/category_avatar.dart';
import 'package:doory_mobile/core/widgets/product_card.dart';
import 'package:doory_mobile/core/widgets/safe_network_image.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/models/buyer_dto.dart';
import 'package:doory_mobile/data/models/catalog_models.dart';
import 'package:doory_mobile/data/models/home_models.dart';
import 'package:doory_mobile/data/repositories/catalog_repository.dart';
import 'package:doory_mobile/data/repositories/commerce/commerce_providers.dart';
import 'package:doory_mobile/data/repositories/commerce/mock_repositories.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/data/repositories/repo_result.dart';
import 'package:doory_mobile/features/home/brand_screens.dart';
import 'package:doory_mobile/features/home/home_brands.dart';
import 'package:doory_mobile/features/home/home_categories.dart';
import 'package:doory_mobile/features/listing/catalog_widgets.dart';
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

const _storage = 'https://example.test/storage/';

// `.svg` URLs are known not to decode, so SafeNetworkImage draws its
// fallback at once without a network request in tests.
const _logo = 'https://example.test/storage/brands/noor.svg';
const _catImage = 'https://example.test/storage/categories/1/card.svg';

Future<void> _pumpBare(
  WidgetTester tester,
  Widget child, {
  List<Override> overrides = const [],
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        ...overrides,
      ],
      child: MaterialApp(
        theme: dooryTheme(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('image URL mapping', () {
    test(
      'brand logo: full URL kept, bare path made absolute, blank → null',
      () {
        BrandTile? brand(Object? logo) => parseBrand({
          'id': 1,
          'name': 'نور',
          'logo_url': logo,
        }, storageBase: _storage);

        expect(
          brand('https://doory.elogyc.com/storage/brands/noor.webp')!.logoUrl,
          'https://doory.elogyc.com/storage/brands/noor.webp',
        );
        expect(
          brand('brands/noor.webp')!.logoUrl,
          'https://example.test/storage/brands/noor.webp',
        );
        expect(
          brand('/storage/brands/noor.webp')!.logoUrl,
          'https://example.test/storage/brands/noor.webp',
        );
        expect(brand(null)!.logoUrl, isNull);
        expect(brand('  ')!.logoUrl, isNull);
      },
    );

    test('category image: bare path made absolute, null stays null', () {
      final tree = buildCategoryTree([
        const CategoryDto(id: 1, name: 'عام', slug: 'general', image: 'x.webp'),
        const CategoryDto(
          id: 2,
          name: 'خبز',
          slug: 'bread',
          parentId: 1,
          image: 'https://cdn.test/a.webp',
        ),
        const CategoryDto(id: 3, name: 'حلويات', slug: 'sweets'),
      ], storageBase: _storage);
      expect(tree.first.imageUrl, 'https://example.test/storage/x.webp');
      expect(tree.first.children.single.imageUrl, 'https://cdn.test/a.webp');
      expect(tree.last.imageUrl, isNull);
    });

    test('repository: GET /brands and GET /categories resolve paths', () async {
      final transport = FakeTransport((path, query) async {
        if (path == '/brands') {
          return {
            'data': [
              {'id': 4, 'name': 'نور', 'logo_url': 'brands/noor.webp'},
            ],
            'meta': {'page': 1, 'per_page': 24, 'total': 1, 'last_page': 1},
          };
        }
        return [
          {'id': 1, 'name': 'عام', 'slug': 'general', 'image': 'c/1.webp'},
        ];
      });
      final repo = CatalogRepository(transport, _config);
      final brands = await repo.brands();
      expect(
        (brands as RepoOk<BrandPage>).data.items.single.logoUrl,
        'https://example.test/storage/brands/noor.webp',
      );
      final categories = await repo.categories();
      expect(
        (categories as RepoOk<List<CategoryNode>>).data.single.imageUrl,
        'https://example.test/storage/c/1.webp',
      );
    });
  });

  group('image surfaces', () {
    testWidgets('brand tile: logo through SafeNetworkImage, name fallback', (
      tester,
    ) async {
      await _pumpBare(
        tester,
        const Row(
          children: [
            HomeBrandTile(
              brand: BrandTile(id: 1, name: 'نور', logoUrl: _logo),
            ),
            HomeBrandTile(brand: BrandTile(id: 2, name: 'صفا')),
          ],
        ),
      );
      final image = tester.widget<SafeNetworkImage>(
        find.byType(SafeNetworkImage),
      );
      expect(image.imageUrl, _logo);
      // The broken logo and the logo-less brand both show the name.
      expect(find.text('نور'), findsOneWidget);
      expect(find.text('صفا'), findsOneWidget);
    });

    testWidgets('brand header: given logo, looked-up logo, name fallback', (
      tester,
    ) async {
      final transport = FakeTransport((path, query) async {
        return {
          'data': [
            {'id': 4, 'name': 'نور', 'logo_url': _logo},
            {'id': 5, 'name': 'صفا', 'logo_url': null},
          ],
          'meta': {'page': 1, 'per_page': 100, 'total': 2, 'last_page': 1},
        };
      });
      final overrides = [
        appConfigProvider.overrideWithValue(_config),
        apiTransportProvider.overrideWithValue(transport),
      ];

      await _pumpBare(
        tester,
        const BrandHeader(brandId: 4, name: 'نور', logoUrl: _logo),
        overrides: overrides,
      );
      expect(find.byKey(BrandHeader.logoKey), findsOneWidget);
      expect(transport.calls, isEmpty);

      await _pumpBare(
        tester,
        const BrandHeader(brandId: 4, name: 'نور'),
        overrides: overrides,
      );
      expect(
        tester
            .widget<SafeNetworkImage>(find.byKey(BrandHeader.logoKey))
            .imageUrl,
        _logo,
      );
      expect(transport.calls, ['/brands']);

      await _pumpBare(
        tester,
        const BrandHeader(brandId: 5, name: 'صفا'),
        overrides: overrides,
      );
      expect(find.byKey(BrandHeader.logoKey), findsNothing);
      expect(find.byKey(BrandHeader.fallbackKey), findsOneWidget);
    });

    testWidgets('«فئات شائعة»: photos on roots and chips, letter fallback', (
      tester,
    ) async {
      const roots = [
        CategoryNode(
          id: 3,
          name: 'بقالة',
          slug: 'grocery',
          imageUrl: _catImage,
          children: [
            CategoryNode(id: 31, name: 'حبوب', slug: 'grains'),
            CategoryNode(
              id: 32,
              name: 'زيوت',
              slug: 'oils',
              imageUrl: _catImage,
            ),
          ],
        ),
      ];
      await _pumpBare(
        tester,
        const HomePopularCategories(
          categories: AsyncValue.data(RepoOk<List<CategoryNode>>(roots)),
        ),
      );
      final avatars = tester
          .widgetList<CategoryAvatar>(find.byType(CategoryAvatar))
          .map((a) => a.imageUrl)
          .toList();
      expect(avatars, [_catImage, null, _catImage]);
      // Two images wired, both failing here → letter discs; one never had one.
      expect(find.byType(SafeNetworkImage), findsNWidgets(2));
      expect(find.text('ب'), findsOneWidget);
      expect(find.text('ح'), findsOneWidget);
      expect(find.text('ز'), findsOneWidget);
    });
  });

  group('whole product card is tappable', () {
    ProductCardModel card(int id, {bool available = true}) => ProductCardModel(
      id: id,
      slug: '$id-item',
      name: 'منتج $id',
      storeName: 'متجر',
      storeSlug: 'store',
      priceSyp: 10000,
      available: available,
      galleryUrls: const [
        'https://example.test/storage/p/1.svg',
        'https://example.test/storage/p/2.svg',
      ],
    );

    Future<void> pumpGrid(
      WidgetTester tester,
      List<ProductCardModel> items,
    ) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      mockLatency = Duration.zero;
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final router = GoRouter(
        initialLocation: '/grid',
        routes: [
          GoRoute(
            path: '/grid',
            builder: (_, _) => Scaffold(
              body: CustomScrollView(
                slivers: [
                  ProductGridSliver(
                    items: items,
                    swipeImages: true,
                    showAddToCart: true,
                  ),
                ],
              ),
            ),
          ),
          GoRoute(
            path: '/p/:ref',
            builder: (_, _) => const Scaffold(body: Text('product page')),
          ),
          GoRoute(
            path: '/login',
            builder: (_, _) => const Scaffold(body: Text('login page')),
          ),
          GoRoute(
            path: '/cart',
            builder: (_, _) => const Scaffold(body: Text('cart page')),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appConfigProvider.overrideWithValue(_config),
            sharedPreferencesProvider.overrideWithValue(prefs),
            tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
            apiTransportProvider.overrideWithValue(
              FakeTransport((path, query) async => throw Exception('offline')),
            ),
            cartRepositoryProvider.overrideWithValue(
              MockCartRepository(prefs, simulateLatency: false),
            ),
          ],
          child: MaterialApp.router(
            theme: dooryTheme(),
            routerConfig: router,
            builder: (context, child) =>
                Directionality(textDirection: TextDirection.rtl, child: child!),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    final productPage = find.text('product page');

    testWidgets('a tap on the in-card gallery opens the product', (
      tester,
    ) async {
      await pumpGrid(tester, [card(1)]);
      expect(find.byKey(CardImageCarousel.galleryKey), findsOneWidget);
      await tester.tap(find.byKey(CardImageCarousel.galleryKey));
      await tester.pumpAndSettle();
      expect(productPage, findsOneWidget);
    });

    testWidgets('a sideways swipe on the gallery swipes, not navigates', (
      tester,
    ) async {
      await pumpGrid(tester, [card(1)]);
      await tester.fling(
        find.byKey(CardImageCarousel.galleryKey),
        const Offset(150, 0),
        800,
      );
      await tester.pumpAndSettle();
      expect(productPage, findsNothing);
      expect(find.byKey(CardImageCarousel.activeKey(1)), findsOneWidget);
    });

    testWidgets('a tap on the text opens the product', (tester) async {
      await pumpGrid(tester, [card(1)]);
      await tester.tap(find.textContaining('منتج 1', findRichText: true));
      await tester.pumpAndSettle();
      expect(productPage, findsOneWidget);
    });

    testWidgets('a single static photo opens the product too', (tester) async {
      await pumpGrid(tester, [
        const ProductCardModel(
          id: 2,
          slug: '2-item',
          name: 'منتج 2',
          priceSyp: 5000,
          photoUrl: 'https://example.test/storage/p/2.svg',
        ),
      ]);
      expect(find.byKey(CardImageCarousel.galleryKey), findsNothing);
      final rect = tester.getRect(find.byType(ProductCard));
      // Middle of the 2:3 photo.
      await tester.tapAt(Offset(rect.center.dx, rect.top + rect.width * 0.75));
      await tester.pumpAndSettle();
      expect(productPage, findsOneWidget);
    });

    testWidgets('the heart keeps its own action and does not navigate', (
      tester,
    ) async {
      await pumpGrid(tester, [card(1)]);
      await tester.tap(find.byTooltip(DooryStrings.addFavorite));
      await tester.pumpAndSettle();
      expect(productPage, findsNothing);
      // A guest is sent to sign in to save the heart.
      expect(find.text('login page'), findsOneWidget);
    });

    testWidgets('add-to-cart (enabled or disabled) does not navigate', (
      tester,
    ) async {
      await pumpGrid(tester, [card(1), card(4, available: false)]);
      await tester.tap(find.byKey(const ValueKey('card-add-to-cart-1')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(productPage, findsNothing);

      await tester.tap(
        find.byKey(const ValueKey('card-add-to-cart-4')),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      expect(productPage, findsNothing);
    });
  });
}
