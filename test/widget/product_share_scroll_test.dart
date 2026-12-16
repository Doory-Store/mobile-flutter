import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/l10n/doory_strings.dart';
import 'package:doory_mobile/core/l10n/pdp_strings.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/theme/doory_colors.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/models/catalog_models.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/product/pdp_widgets.dart';
import 'package:doory_mobile/features/product/product_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_transport.dart';

// MD-31 / MD-32: share and the heart sit on the gallery at the top of the
// page and move into the top bar (next to the cart) once the gallery has
// scrolled away.
// MD-38: until then they stay pinned inside the visible part of the photo,
// and the switch happens only when the gallery's bottom edge has passed
// under the top bar (measured, not assumed).

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

Map<String, dynamic> _product() => {
  'id': 7,
  'slug': '7-zayt',
  'name': 'زيت زيتون بلدي',
  'description': 'زيت زيتون معصور على البارد من حقول حمص. ' * 8,
  'store': {'id': 3, 'name': 'بقالية أبو سليم', 'slug': 'abu-saleem'},
  'category': {'id': 12, 'name': 'زيوت وسمون', 'slug': 'grocery-oil'},
  'photos': [
    'https://example.test/storage/products/a/card.webp',
    'https://example.test/storage/products/b/card.webp',
  ],
  'options': [
    {'id': 1, 'label': '250 مل', 'available': true},
    {'id': 2, 'label': '750 مل', 'available': true},
  ],
  'price_syp': 42000,
  'can_purchase': true,
  'available': true,
  'average_rating': 3.9,
  'reviews_count': 10,
  'share': {'url': 'https://example.test/ar/p/7-zayt'},
};

/// A favourites list that already holds product 7 (a filled heart).
class _SavedFavorites extends FavoritesController {
  @override
  List<ProductCardModel> build() => const [
    ProductCardModel(id: 7, slug: '7-zayt', name: 'زيت زيتون بلدي'),
  ];
}

Future<Widget> _host({bool saved = false, Map<String, dynamic>? extra}) async {
  SharedPreferences.setMockInitialValues(const {});
  final prefs = await SharedPreferences.getInstance();
  final transport = FakeTransport((path, query) async {
    if (path == '/products/7') return {..._product(), ...?extra};
    throw const ApiException(ApiFailureKind.notFound, 'no');
  });
  return ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      apiTransportProvider.overrideWith((ref) => transport),
      appConfigProvider.overrideWithValue(_config),
      if (saved) favoritesProvider.overrideWith(_SavedFavorites.new),
    ],
    child: MaterialApp(
      theme: dooryTheme(),
      locale: const Locale('ar'),
      home: const Directionality(
        textDirection: TextDirection.rtl,
        child: ProductScreen(ref: '7-zayt'),
      ),
    ),
  );
}

Future<void> _phone(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Finder _pdpScrollable() => find
    .descendant(
      of: find.byType(ProductScreen),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable &&
            widget.axisDirection != AxisDirection.left &&
            widget.axisDirection != AxisDirection.right,
      ),
    )
    .first;

Finder get _barShare => find.descendant(
  of: find.byType(AppBar),
  matching: find.byTooltip(PdpStrings.share),
);

Finder get _galleryShare => find.byKey(const ValueKey('pdp-gallery-share'));

Finder get _barHeart => find.byKey(const ValueKey('pdp-bar-favorite'));

Finder get _galleryHeart => find.byKey(const ValueKey('pdp-gallery-favorite'));

double _opacityOf(WidgetTester tester, Finder button) => tester
    .widget<AnimatedOpacity>(
      find.ancestor(of: button, matching: find.byType(AnimatedOpacity)).first,
    )
    .opacity;

bool _ignored(WidgetTester tester, Finder button) => tester
    .widget<IgnorePointer>(
      find.ancestor(of: button, matching: find.byType(IgnorePointer)).first,
    )
    .ignoring;

IconData? _iconOf(WidgetTester tester, Finder button) => tester
    .widget<Icon>(find.descendant(of: button, matching: find.byType(Icon)))
    .icon;

Finder get _cart => find.byKey(const ValueKey('pdp-bar-cart'));

double _pixels(WidgetTester tester) =>
    tester.state<ScrollableState>(_pdpScrollable()).position.pixels;

void main() {
  testWidgets('share moves from the gallery into the bar past the gallery', (
    tester,
  ) async {
    await _phone(tester);
    await tester.pumpWidget(await _host());
    await tester.pumpAndSettle();

    // Top of the page: no share in the bar, the floating gallery share shows.
    expect(_pixels(tester), 0);
    expect(_barShare, findsNothing);
    expect(_galleryShare, findsOneWidget);
    expect(
      tester
          .widget<AnimatedOpacity>(
            find.ancestor(
              of: _galleryShare,
              matching: find.byType(AnimatedOpacity),
            ),
          )
          .opacity,
      1,
    );
    final cartBefore = tester.getRect(_cart);

    // Gallery is 390 / (4/5) = 487.5 px tall: scroll well past it.
    await tester.drag(_pdpScrollable(), const Offset(0, -700));
    await tester.pump();
    expect(_pixels(tester), greaterThan(487.5));
    // Mid-animation the cart has not moved.
    await tester.pump(const Duration(milliseconds: 110));
    expect(tester.getRect(_cart), cartBefore);
    await tester.pumpAndSettle();

    expect(_barShare, findsOneWidget);
    expect(tester.getRect(_cart), cartBefore);
    final share = tester.getRect(_barShare);
    // RTL: the share sits just inside the cart (on its right), same row.
    expect(share.left, greaterThanOrEqualTo(cartBefore.right - 1));
    expect(share.center.dy, closeTo(cartBefore.center.dy, 1));

    // Scroll back near the top: the bar share leaves again.
    await tester.drag(_pdpScrollable(), const Offset(0, 650));
    await tester.pumpAndSettle();
    expect(_pixels(tester), lessThan(487.5));
    expect(_barShare, findsNothing);
    expect(_galleryShare, findsOneWidget);
    expect(tester.getRect(_cart), cartBefore);
  });

  for (final saved in [false, true]) {
    testWidgets('heart moves from the gallery into the bar (saved: $saved)', (
      tester,
    ) async {
      final glyph = saved ? Icons.favorite : Icons.favorite_border;
      final tip = saved
          ? DooryStrings.removeFavorite
          : DooryStrings.addFavorite;
      await _phone(tester);
      await tester.pumpWidget(await _host(saved: saved));
      await tester.pumpAndSettle();

      // Top: no heart in the bar; the gallery heart shows and takes taps.
      expect(_barHeart, findsNothing);
      expect(_galleryHeart, findsOneWidget);
      expect(_opacityOf(tester, _galleryHeart), 1);
      expect(_ignored(tester, _galleryHeart), isFalse);
      expect(_iconOf(tester, _galleryHeart), glyph);
      final cartBefore = tester.getRect(_cart);

      // MD-62: the heart moves when its top reaches the bar, at gallery
      // height − the stacked column (487.5 − 104 = 383.5 px); before that
      // nothing moves.
      await tester.drag(_pdpScrollable(), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(_pixels(tester), inInclusiveRange(200, 383));
      expect(_barHeart, findsNothing);
      expect(_opacityOf(tester, _galleryHeart), 1);

      // Past the gallery: the bar heart is in, the gallery one is out.
      await tester.drag(_pdpScrollable(), const Offset(0, -300));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 110));
      expect(tester.getRect(_cart), cartBefore);
      await tester.pumpAndSettle();
      expect(_pixels(tester), greaterThan(487.5));
      expect(_barHeart, findsOneWidget);
      expect(
        find.descendant(of: find.byType(AppBar), matching: find.byTooltip(tip)),
        findsOneWidget,
      );
      expect(_iconOf(tester, _barHeart), glyph);
      expect(tester.getRect(_cart), cartBefore);
      final heart = tester.getRect(_barHeart);
      final share = tester.getRect(_barShare);
      // RTL order from the cart inward: cart, share, heart; one row.
      expect(heart.left, greaterThanOrEqualTo(share.right - 1));
      expect(heart.center.dy, closeTo(cartBefore.center.dy, 1));
      if (_galleryHeart.evaluate().isNotEmpty) {
        // Still built in the list cache: faded and not tappable.
        expect(_opacityOf(tester, _galleryHeart), 0);
        expect(_ignored(tester, _galleryHeart), isTrue);
      }

      // Back up: reversed.
      await tester.drag(_pdpScrollable(), const Offset(0, 650));
      await tester.pumpAndSettle();
      expect(_pixels(tester), lessThan(487.5));
      expect(_barHeart, findsNothing);
      expect(_opacityOf(tester, _galleryHeart), 1);
      expect(_ignored(tester, _galleryHeart), isFalse);
      expect(_iconOf(tester, _galleryHeart), glyph);
      expect(tester.getRect(_cart), cartBefore);
    });
  }

  testWidgets('the bar share opens the existing share sheet', (tester) async {
    await _phone(tester);
    await tester.pumpWidget(await _host());
    await tester.pumpAndSettle();

    await tester.drag(_pdpScrollable(), const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(_barShare, findsOneWidget);

    await tester.tap(_barShare);
    await tester.pumpAndSettle();
    expect(find.text(PdpStrings.shareTitle), findsOneWidget);
    expect(find.text('https://example.test/ar/p/7-zayt'), findsOneWidget);
  });
  testWidgets('MD-38 / MD-62: stacked on the photo; the heart moves into '
      'the bar first, then the share', (tester) async {
    await _phone(tester);
    await tester.pumpWidget(await _host());
    await tester.pumpAndSettle();

    final position = tester.state<ScrollableState>(_pdpScrollable()).position;
    final barBottom = tester.getRect(find.byType(AppBar)).bottom;
    final galleryTop = tester.getTopLeft(find.byType(PdpGallery)).dy;
    final galleryHeight = tester.getSize(find.byType(PdpGallery)).height;
    // The real gallery is measured; at 390 wide it is 487.5 px.
    expect(galleryHeight, closeTo(487.5, 0.5));
    expect(galleryTop, closeTo(barBottom, 0.5));

    void expectOnPhoto(String label, {bool full = true}) {
      final galleryBottom = tester.getRect(find.byType(PdpGallery)).bottom;
      for (final button in [_galleryHeart, _galleryShare]) {
        expect(button, findsOneWidget, reason: label);
        expect(_opacityOf(tester, button), 1, reason: label);
        expect(_ignored(tester, button), isFalse, reason: label);
        final rect = tester.getRect(button);
        // On screen, below the bar, and still on the photo.
        if (full) {
          expect(rect.top, greaterThanOrEqualTo(barBottom), reason: label);
        } else {
          expect(rect.bottom, greaterThan(barBottom), reason: label);
        }
        expect(rect.bottom, lessThanOrEqualTo(galleryBottom), reason: label);
      }
      expect(_barHeart, findsNothing, reason: label);
      expect(_barShare, findsNothing, reason: label);
    }

    // Stacked (share under the heart, same column), never side by side.
    void expectStacked(String label) {
      final heart = tester.getRect(_galleryHeart);
      final share = tester.getRect(_galleryShare);
      expect(share.top, greaterThan(heart.bottom), reason: label);
      expect(share.center.dx, closeTo(heart.center.dx, 0.5), reason: label);
    }

    // The stacked column: two 48 px buttons and the 8 px gap.
    const column = 48.0 * 2 + 8;
    final heartAt = galleryHeight - column;
    final shareAt = heartAt + 48 + 8;

    // Half way, and just before the heart reaches the bar: both on the
    // photo, stacked.
    for (final offset in [galleryHeight * 0.5, heartAt - 4]) {
      position.jumpTo(offset);
      await tester.pumpAndSettle();
      expectOnPhoto('at $offset');
      expectStacked('at $offset');
    }
    // Riding on the photo's bottom edge, never below the gallery.
    expect(
      tester.getRect(_galleryShare).bottom,
      closeTo(tester.getRect(find.byType(PdpGallery)).bottom, 0.5),
    );

    // The heart's top reaches the bar: only the heart moves into the bar;
    // the share stays on the photo, still under where the heart was.
    position.jumpTo(heartAt);
    await tester.pump();
    await tester.pumpAndSettle();
    expect(_barHeart, findsOneWidget);
    expect(_barShare, findsNothing);
    expect(_opacityOf(tester, _galleryHeart), 0);
    expect(_ignored(tester, _galleryHeart), isTrue);
    expect(_opacityOf(tester, _galleryShare), 1);
    expect(_ignored(tester, _galleryShare), isFalse);
    expect(tester.getRect(_galleryShare).top, greaterThanOrEqualTo(barBottom));
    expectStacked('heart handed off');

    // Then the share's top reaches the bar: it follows.
    position.jumpTo(shareAt - 1);
    await tester.pumpAndSettle();
    expect(_barShare, findsNothing);
    position.jumpTo(shareAt);
    await tester.pump();
    await tester.pumpAndSettle();
    expect(_barHeart, findsOneWidget);
    expect(_barShare, findsOneWidget);
    if (_galleryShare.evaluate().isNotEmpty) {
      expect(_opacityOf(tester, _galleryShare), 0);
      expect(_ignored(tester, _galleryShare), isTrue);
    }

    // Photo fully gone: both stay in the bar.
    position.jumpTo(galleryHeight);
    await tester.pumpAndSettle();
    expect(_barHeart, findsOneWidget);
    expect(_barShare, findsOneWidget);

    // Back up: share returns first, then the heart.
    position.jumpTo(shareAt - 1);
    await tester.pumpAndSettle();
    expect(_barHeart, findsOneWidget);
    expect(_barShare, findsNothing);
    position.jumpTo(galleryHeight * 0.5);
    await tester.pumpAndSettle();
    expectOnPhoto('back at 50%');
    expectStacked('back at 50%');
  });

  testWidgets('MD-40: buy bar at 360 dp — 28 px price, struck price and '
      'chip above it, button slightly wider than the price block', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      await _host(
        extra: {
          'price_syp': 1250000,
          'compare_at_syp': 1500000,
          'discount_percent': 17,
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final price = find.byKey(const ValueKey('pdp-price'));
    final oldPrice = find.byKey(const ValueKey('pdp-old-price'));
    final chip = find.byKey(const ValueKey('pdp-discount-chip'));
    final button = find.byKey(const ValueKey('pdp-add-to-cart'));
    expect(price, findsOneWidget);
    expect(oldPrice, findsOneWidget);
    expect(find.byKey(const ValueKey('pdp-discount')), findsOneWidget);
    final style = tester.widget<Text>(price).style!;
    expect(style.fontSize, 28);
    expect(style.fontWeight, FontWeight.w800);
    final oldStyle = tester.widget<Text>(oldPrice).style!;
    expect(oldStyle.fontSize, 15);
    expect(oldStyle.decoration, TextDecoration.lineThrough);
    expect(oldStyle.decorationThickness, greaterThan(1));
    expect(oldStyle.color, DooryColors.textMuted);
    final discount = tester
        .widget<Text>(find.byKey(const ValueKey('pdp-discount')))
        .style!;
    expect(discount.fontSize, 13);

    // Button: 48 high, a little wider than the price block (13 : 12 of the
    // row after the 16 dp paddings and the 12 dp gap), never the old 60%.
    final buttonRect = tester.getRect(button);
    expect(buttonRect.height, 48);
    const row = 360 - 32 - 12;
    expect(buttonRect.width, closeTo(row * 13 / 25, 1));
    expect(buttonRect.width, lessThan(row * 0.6));
    final priceBlock = tester.getRect(
      find.ancestor(of: price, matching: find.byType(Column)).first,
    );
    expect(buttonRect.width, greaterThan(priceBlock.width));

    // All inside the screen and clear of the button.
    for (final key in [
      'pdp-price',
      'pdp-old-price',
      'pdp-discount',
      'pdp-discount-chip',
    ]) {
      final rect = tester.getRect(find.byKey(ValueKey(key)));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(360));
      expect(
        rect.overlaps(buttonRect),
        isFalse,
        reason: '$key overlaps the button',
      );
    }
    // Stacked: the struck price and the chip share one line above the price.
    final oldRect = tester.getRect(oldPrice);
    final chipRect = tester.getRect(chip);
    expect(oldRect.center.dy, closeTo(chipRect.center.dy, 1));
    expect(chipRect.bottom, lessThanOrEqualTo(tester.getRect(price).top + 1));
  });
}
