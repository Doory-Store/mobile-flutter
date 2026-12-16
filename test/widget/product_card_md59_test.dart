import 'package:doory_mobile/core/format/price_format.dart';
import 'package:doory_mobile/core/l10n/card_strings.dart';
import 'package:doory_mobile/core/theme/doory_colors.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/core/widgets/product_card.dart';
import 'package:doory_mobile/core/widgets/product_shelf.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/models/catalog_models.dart';
import 'package:doory_mobile/features/listing/catalog_widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// MD-59: product cards show only `BuyerProductCard` fields (buyer spec
/// 0.2.1). Reference card from Bahaa: «دار المونة طحينة، 400 غ».
ProductCardModel _card({
  int id = 1,
  ViewerActivity? viewers,
  List<String> badges = const [],
  int? favoritesCount,
}) => ProductCardModel(
  id: id,
  slug: '$id-tahini',
  name: 'طحينة، 400 غ',
  storeName: 'متجر 1',
  brandName: 'دار المونة',
  brandVerified: true,
  priceSyp: 18000,
  compareAtSyp: 22500,
  discountPercent: 20,
  averageRating: 4.7,
  reviewsCount: 3,
  viewers: viewers,
  badgeLabels: badges,
  favoritesCount: favoritesCount,
);

const _bothBadges = ['أفضل سعر', 'منتج محلي'];
const _views = ViewerActivity(count: 64, windowHours: 24);

Future<void> _pump(WidgetTester tester, Widget child) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: MaterialApp(
        theme: dooryTheme(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: child),
        ),
      ),
    ),
  );
  await tester.pump();
}

Widget _grid(List<ProductCardModel> items, {bool addToCart = false}) =>
    CustomScrollView(
      slivers: [ProductGridSliver(items: items, showAddToCart: addToCart)],
    );

Color? _boxColor(WidgetTester tester, Finder badge) {
  final box = tester.widget<DecoratedBox>(
    find.descendant(of: badge, matching: find.byType(DecoratedBox)).first,
  );
  return (box.decoration as BoxDecoration).color;
}

bool _cairoLoaded = false;

Future<void> _ensureCairo() async {
  if (_cairoLoaded) return;
  final loader = FontLoader('Cairo');
  for (final asset in [
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-SemiBold.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    loader.addFont(rootBundle.load(asset));
  }
  await loader.load();
  _cairoLoaded = true;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _ensureCairo();
  });

  testWidgets('reference card: badges stacked top-right, no sample lines', (
    tester,
  ) async {
    await _pump(
      tester,
      _grid([
        _card(viewers: _views, badges: _bothBadges, favoritesCount: 1247),
      ]),
    );
    expect(tester.takeException(), isNull);

    final card = tester.getRect(find.byType(ProductCard));
    final image = tester.getRect(find.byType(AspectRatio).first);
    final best = find.byKey(const ValueKey('card-badge-0'));
    final local = find.byKey(const ValueKey('card-badge-1'));
    expect(
      find.descendant(of: best, matching: find.text('أفضل سعر')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: local, matching: find.text('منتج محلي')),
      findsOneWidget,
    );
    final bestRect = tester.getRect(best);
    final localRect = tester.getRect(local);
    // Top-right of the photo (RTL start), one under the other.
    expect(bestRect.top - image.top, lessThan(10));
    expect(card.right - bestRect.right, lessThan(10));
    expect(card.right - localRect.right, lessThan(10));
    expect(localRect.top, greaterThanOrEqualTo(bestRect.bottom));
    expect(localRect.bottom, lessThan(image.bottom));
    // «أفضل سعر» orange, «منتج محلي» dark.
    expect(_boxColor(tester, best), DooryColors.primary);
    expect(_boxColor(tester, local), DooryColors.surfaceInverse);

    // Removed: cart counter, favorites sample, net discount, Plus, purchased.
    expect(find.textContaining('وضع'), findsNothing);
    expect(find.textContaining('إعجاب'), findsNothing);
    expect(find.textContaining('ألف'), findsNothing);
    expect(find.byKey(const ValueKey('card-favorites-count')), findsNothing);
    expect(find.byKey(const ValueKey('card-purchased-by')), findsNothing);
    expect(find.textContaining('خصم صافٍ'), findsNothing);
    expect(find.textContaining('Plus'), findsNothing);
    expect(find.textContaining('اشترى'), findsNothing);
    expect(find.byIcon(Icons.favorite), findsNothing); // no filled count heart

    // Kept: rating, -20% chip, price, struck old price, camera.
    expect(find.text('4.7'), findsOneWidget);
    expect(find.text('(3)'), findsOneWidget);
    expect(find.byIcon(Icons.photo_camera_outlined), findsOneWidget);
    expect(find.text(CardStrings.discountBadge(20)), findsOneWidget);
    expect(find.textContaining('18,000'), findsOneWidget);
    final old = tester.widget<Text>(find.textContaining('22,500'));
    expect(old.style?.decoration, TextDecoration.lineThrough);
  });

  testWidgets(
    'viewer count takes the cart-counter slot: title → views → rating',
    (tester) async {
      await _pump(tester, _grid([_card(viewers: _views, badges: _bothBadges)]));
      final line = find.byKey(const ValueKey('card-viewers'));
      expect(line, findsOneWidget);
      expect(
        find.text(CardStrings.cardViewers(formatCompactCount(64), 24)),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);
      final title = tester.getRect(
        find.textContaining('طحينة، 400 غ', findRichText: true),
      );
      final views = tester.getRect(line);
      final rating = tester.getRect(find.text('4.7'));
      expect(views.top, greaterThanOrEqualTo(title.bottom - 0.5));
      expect(views.top - title.bottom, lessThan(4));
      expect(rating.top, greaterThanOrEqualTo(views.bottom - 0.5));
    },
  );

  testWidgets('large view counts use the compact format', (tester) async {
    await _pump(
      tester,
      _grid([
        _card(viewers: const ViewerActivity(count: 1247, windowHours: 24)),
      ]),
    );
    expect(
      find.text('${formatCompactCount(1247)} شاهدوه خلال 24 ساعة'),
      findsOneWidget,
    );
  });

  testWidgets('null viewer_activity and no badges show nothing, short card', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(411, 900) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await _pump(tester, _grid([_card(id: 1), _card(id: 2)], addToCart: true));
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('card-viewers')), findsNothing);
    expect(find.byIcon(Icons.visibility_outlined), findsNothing);
    expect(find.textContaining('شاهدوه'), findsNothing);
    expect(find.byKey(const ValueKey('card-badge-0')), findsNothing);
    final card = tester.getSize(find.byType(ProductCard).first);
    expect(
      card.height,
      closeTo(
        ProductCardMetrics.cardHeight(card.width, 1, showAddToCart: true),
        0.5,
      ),
    );
    expect(ProductCardMetrics.textBlockHeight(1), 78);
  });

  testWidgets(
    'a grid with one viewed card reserves the row; others show none',
    (tester) async {
      await _pump(tester, _grid([_card(id: 1, viewers: _views), _card(id: 2)]));
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('card-viewers')), findsOneWidget);
      final card = tester.getSize(find.byType(ProductCard).first);
      expect(
        card.height,
        closeTo(
          ProductCardMetrics.cardHeight(card.width, 1, showViewers: true),
          0.5,
        ),
      );
    },
  );

  testWidgets('one badge shows alone at the top', (tester) async {
    await _pump(
      tester,
      _grid([
        _card(badges: const ['منتج محلي']),
      ]),
    );
    expect(find.byKey(const ValueKey('card-badge-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('card-badge-1')), findsNothing);
    expect(
      _boxColor(tester, find.byKey(const ValueKey('card-badge-0'))),
      DooryColors.surfaceInverse,
    );
  });

  for (final size in const [Size(411, 900), Size(360, 740)]) {
    for (final scale in const [1.0, 1.3]) {
      testWidgets(
        'shelf with views and badges fits at ${size.width.toInt()} ×$scale',
        (tester) async {
          tester.view.physicalSize = size * 3;
          tester.view.devicePixelRatio = 3;
          addTearDown(tester.view.reset);
          await _pump(
            tester,
            MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: TextScaler.linear(scale),
              ),
              child: SingleChildScrollView(
                child: ProductShelf(
                  title: 'رف',
                  products: [
                    _card(id: 1, viewers: _views, badges: _bothBadges),
                    _card(id: 2),
                    _card(id: 3, badges: _bothBadges),
                  ],
                ),
              ),
            ),
          );
          expect(tester.takeException(), isNull);
          expect(find.byKey(const ValueKey('card-viewers')), findsOneWidget);
        },
      );
    }
  }
}
