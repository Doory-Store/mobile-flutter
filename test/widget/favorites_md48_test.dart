import 'dart:convert';

import 'package:doory_mobile/app/app.dart';
import 'package:doory_mobile/app/router.dart';
import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/format/price_format.dart';
import 'package:doory_mobile/core/l10n/card_strings.dart';
import 'package:doory_mobile/core/l10n/doory_strings.dart';
import 'package:doory_mobile/core/l10n/favorites_strings.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/theme/doory_colors.dart';
import 'package:doory_mobile/core/widgets/rating_stars.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/models/commerce_models.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/auth/session_controller.dart';
import 'package:doory_mobile/features/favorites/favorite_row_card.dart';
import 'package:doory_mobile/features/listing/catalog_widgets.dart';
import 'package:doory_mobile/features/listing/listing_filter_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_transport.dart';

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

class _SampleSignedIn extends SessionController {
  @override
  SessionState build() => SessionState(
    user: BuyerUser(id: 1, phone: '', name: 'تجربة'),
    status: AuthStatus.signedIn,
  );
}

Map<String, dynamic> _detail(int id) => {
  'id': id,
  'slug': '$id-item',
  'name': 'منتج $id',
  'store': {'id': 3, 'name': 'بقالية أبو سليم', 'slug': 'abu-saleem'},
  'category': {'id': 12, 'name': 'زيوت وسمون', 'slug': 'grocery-oil'},
  'photos': ['https://example.test/storage/products/$id/card.webp'],
  'options': [
    {'id': 1, 'label': '250 مل', 'available': true},
  ],
  'price_syp': 8000,
  'can_purchase': true,
  'available': true,
  'share': {'url': 'https://example.test/ar/p/$id-item'},
};

FakeTransport _transport() => FakeTransport((path, query) async {
  if (path == '/home') return {'featured': [], 'latest': []};
  if (path == '/categories') return [];
  if (path == '/meta/status') return {'maintenance_active': false};
  final product = RegExp(r'^/products/(\d+)$').firstMatch(path);
  if (product != null) return _detail(int.parse(product.group(1)!));
  throw const ApiException(ApiFailureKind.notFound, 'no');
});

Map<String, Object?> _fav(
  int id,
  String name, {
  int price = 8000,
  double? rating = 4.0,
  int reviews = 270,
  String? brand,
}) => {
  'id': id,
  'slug': '$id-item',
  'name': name,
  'store_name': 'بقالية أبو سليم',
  'store_slug': 'abu-saleem',
  'available': true,
  'price_syp': price,
  'can_purchase': true,
  'average_rating': rating,
  'reviews_count': reviews,
  'brand_name': brand,
  'favorited_price_syp': price,
  'favorited_at': '2026-11-28T10:00:00.000',
  'category_id': 12,
  'category_name': 'زيوت وسمون',
  'share_url': 'https://example.test/ar/p/$id-item',
};

Future<void> _pump(
  WidgetTester tester,
  List<Map<String, Object?>> favorites,
) async {
  SharedPreferences.setMockInitialValues({
    FavoriteEntriesController.storageKey: jsonEncode(favorites),
  });
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = const Size(390, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(tester.view.resetViewInsets);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiTransportProvider.overrideWith((ref) => _transport()),
        appConfigProvider.overrideWithValue(_config),
        sessionProvider.overrideWith(_SampleSignedIn.new),
      ],
      child: const DooryApp(),
    ),
  );
  await tester.pumpAndSettle();
  ProviderScope.containerOf(tester.element(find.byType(DooryApp)))
      .read(routerProvider)
      .go('/favorites');
  await tester.pumpAndSettle();
}

Finder _row(int id) => find.byKey(ValueKey('fav-row-$id'));
Finder _inRow(int id, String key) =>
    find.descendant(of: _row(id), matching: find.byKey(ValueKey(key)));

List<int> _ids(WidgetTester tester) => [
  for (final row in tester.widgetList<FavoriteRowCard>(
    find.byType(FavoriteRowCard),
  ))
    row.entry.id,
]..sort();

final _field = find.byKey(const ValueKey('fav-search-field'));

/// Opens the search circle and types like the keyboard does: one platform
/// text-input update per keystroke, the keyboard inset showing.
Future<void> _type(WidgetTester tester, String text) async {
  if (_field.evaluate().isEmpty) {
    await tester.tap(find.byKey(const ValueKey('fav-search-open')));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
  }
  await tester.showKeyboard(_field);
  var typed = '';
  for (final rune in text.runes) {
    typed += String.fromCharCode(rune);
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: typed,
        selection: TextSelection.collapsed(offset: typed.length),
      ),
    );
    await tester.pump(const Duration(milliseconds: 40));
  }
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pumpAndSettle();
}

Future<void> _clearSearch(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('fav-search-close')));
  await tester.pumpAndSettle();
}

void main() {
  // ---- 1. Rating row always shows ------------------------------------
  // MD-58 reverts this: an unrated row shows no rating at all (see
  // favorites_md58_test.dart); the rated row is unchanged.
  testWidgets('MD-58 rating: nothing when unrated, rated row unchanged', (
    tester,
  ) async {
    await _pump(tester, [
      _fav(1, 'منتج بلا تقييم', rating: null, reviews: 7),
      _fav(2, 'منتج مقيّم'),
    ]);
    // Unrated row: no «0», no stars, no review count.
    expect(
      find.descendant(of: _row(1), matching: find.text('0')),
      findsNothing,
    );
    expect(
      find.descendant(of: _row(1), matching: find.byIcon(Icons.star_border)),
      findsNothing,
    );
    expect(
      find.descendant(of: _row(1), matching: find.byIcon(Icons.star)),
      findsNothing,
    );
    expect(
      find.descendant(
        of: _row(1),
        matching: find.text(CardStrings.reviewCount(7)),
      ),
      findsNothing,
    );
    // Rated row: «4.0», four full stars, one empty (MD-65 exact fill), the
    // count.
    expect(
      find.descendant(of: _row(2), matching: find.text('4.0')),
      findsOneWidget,
    );
    expect(
      tester
          .widgetList<Align>(
            find.descendant(
              of: find.descendant(
                of: _row(2),
                matching: find.byType(RatingStars),
              ),
              matching: find.byType(Align),
            ),
          )
          .map((a) => a.widthFactor),
      [1, 1, 1, 1, 0],
    );
    expect(
      find.descendant(
        of: _row(2),
        matching: find.text(CardStrings.reviewCount(270)),
      ),
      findsOneWidget,
    );
    // Rated row: name, 4 dp, rating, 4 dp, price.
    final title = tester.getRect(_inRow(2, 'fav-row-title'));
    final rating = tester.getRect(
      find.descendant(of: _row(2), matching: find.text('4.0')),
    );
    final price = tester.getRect(_inRow(2, 'fav-row-price'));
    expect(rating.top - title.bottom, moreOrLessEquals(4, epsilon: 2.5));
    expect(price.top - rating.bottom, moreOrLessEquals(4, epsilon: 2.5));
    // Unrated row: name, 4 dp, price (no gap left by the rating).
    final title1 = tester.getRect(_inRow(1, 'fav-row-title'));
    final price1 = tester.getRect(_inRow(1, 'fav-row-price'));
    expect(price1.top - title1.bottom, moreOrLessEquals(4, epsilon: 2.5));
  });

  // ---- 2. Camera is back ----------------------------------------------
  testWidgets('MD-48 camera: fav-row-photo-reviews is back, 4 dp gap', (
    tester,
  ) async {
    await _pump(tester, [
      _fav(1, 'منتج بلا تقييم', rating: null, reviews: 0),
      _fav(2, 'منتج مقيّم'),
    ]);
    // MD-58: the camera sits in the rating row, so an unrated row has none.
    expect(_inRow(1, 'fav-row-photo-reviews'), findsNothing);
    for (final id in [2]) {
      expect(_inRow(id, 'fav-row-photo-reviews'), findsOneWidget);
      final icon = tester.widget<Icon>(_inRow(id, 'fav-row-photo-reviews'));
      expect(icon.icon, Icons.photo_camera_outlined);
      expect(icon.size, 12);
      expect(icon.color, DooryColors.backendMissing);
      expect(icon.semanticLabel, CardStrings.photoReviews);
    }
    // After the review count, 4 dp away (RTL: the camera is to its left).
    final count = tester.getRect(
      find.descendant(
        of: _row(2),
        matching: find.text(CardStrings.reviewCount(270)),
      ),
    );
    final camera = tester.getRect(_inRow(2, 'fav-row-photo-reviews'));
    expect(count.left - camera.right, moreOrLessEquals(4, epsilon: 0.5));
    // The other two MD-47 removals stay removed.
    expect(find.byKey(const ValueKey('fav-row-purchased-by')), findsNothing);
    expect(find.byKey(const ValueKey('fav-row-net-discount')), findsNothing);
    expect(find.text('خصم صافٍ'), findsNothing);
  });

  // ---- 3. Price presets -------------------------------------------------
  testWidgets('MD-48 price sheet: same presets as the categories filter', (
    tester,
  ) async {
    await _pump(tester, [
      _fav(1, 'رخيص', price: 20000),
      _fav(2, 'وسط', price: 30000),
      _fav(3, 'غالي', price: 70000),
    ]);
    await tester.tap(find.byKey(const ValueKey('fav-chip-price')));
    await tester.pumpAndSettle();
    // One row per categories preset, with the same label.
    expect(PriceFilterEditor.presets, hasLength(5));
    for (final preset in PriceFilterEditor.presets) {
      final key = ValueKey(
        'price-preset-${preset.$1 ?? ''}-${preset.$2 ?? ''}',
      );
      await tester.ensureVisible(find.byKey(key));
      expect(find.byKey(key), findsOneWidget);
      final label = preset.$1 != null && preset.$2 != null
          ? '${formatSyp(preset.$1!)} – ${formatSyp(preset.$2!)}'
          : preset.$1 != null
          ? '${formatSyp(preset.$1!)}+'
          : formatSyp(preset.$2 ?? 0);
      expect(
        find.descendant(of: find.byKey(key), matching: find.text(label)),
        findsOneWidget,
        reason: label,
      );
      expect(tester.getSize(find.byKey(key)).height, 64);
    }
    // The from/to fields stay.
    expect(find.text(DooryStrings.minPrice), findsOneWidget);
    expect(find.text(DooryStrings.maxPrice), findsOneWidget);

    // A preset fills the fields; «تطبيق» applies it to the saved products.
    await tester.tap(find.byKey(const ValueKey('price-preset-25000-50000')));
    await tester.pumpAndSettle();
    final fields = tester.widgetList<TextField>(find.byType(TextField));
    expect(fields.map((f) => f.controller!.text), ['25000', '50000']);
    await tester.tap(find.text(DooryStrings.apply));
    await tester.pumpAndSettle();
    expect(_ids(tester), [2]);
    expect(
      find.text(FavoritesStrings.priceRange(25000, 50000)),
      findsOneWidget,
    );

    // The open-ended preset.
    await tester.tap(find.byKey(const ValueKey('fav-chip-price')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('price-preset-250000-')),
    );
    await tester.tap(find.byKey(const ValueKey('price-preset-0-25000')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(DooryStrings.apply));
    await tester.pumpAndSettle();
    expect(_ids(tester), [1]);
  });

  testWidgets('MD-48 price sheet: other pages keep the plain sheet', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showPriceSheet(context),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text(DooryStrings.minPrice), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.byKey(const ValueKey('price-preset-0-25000')), findsNothing);
  });

  // ---- 4. Search ----------------------------------------------------------
  final saved = [
    _fav(1, 'زيت زيتون بكر'),
    _fav(2, 'منظف أرضيات'),
    _fav(3, 'زيت ذرة', brand: 'نستله'),
    _fav(4, 'مكرونة 500 غ'),
    _fav(5, 'قائمة تسوق'),
  ];

  testWidgets('MD-48 search: typing on the keyboard filters the list', (
    tester,
  ) async {
    await _pump(tester, saved);
    expect(_ids(tester), [1, 2, 3, 4, 5]);
    await _type(tester, 'زيت');
    expect(_ids(tester), [1, 3]);
    // The field stays open with its text; the close button clears it.
    expect(_field, findsOneWidget);
    expect(tester.widget<TextField>(_field).controller!.text, 'زيت');
    await _clearSearch(tester);
    expect(_ids(tester), [1, 2, 3, 4, 5]);
  });

  testWidgets('MD-48 search: words in any order, extra spaces, «ال»', (
    tester,
  ) async {
    await _pump(tester, saved);
    await _type(tester, 'زيتون زيت');
    expect(_ids(tester), [1], reason: 'words in another order');
    await _type(tester, 'زيت  ذرة ');
    expect(_ids(tester), [3], reason: 'double and trailing spaces');
    await _type(tester, 'الزيت');
    expect(_ids(tester), [1, 3], reason: '«ال» prefix');
    await _type(tester, 'نستله ذرة');
    expect(_ids(tester), [3], reason: 'brand plus name');
    await _type(tester, 'ابو سليم');
    expect(_ids(tester), [1, 2, 3, 4, 5], reason: 'store, hamza-insensitive');
  });

  testWidgets('MD-48 search: Arabic digits and ئ/ؤ spellings', (tester) async {
    await _pump(tester, saved);
    await _type(tester, 'مكرونة ٥٠٠');
    expect(_ids(tester), [4], reason: 'Arabic-Indic digits');
    await _type(tester, 'مكرونه 500');
    expect(_ids(tester), [4], reason: 'Latin digits, ة/ه');
    await _type(tester, 'قايمه');
    expect(_ids(tester), [5], reason: 'ي typed for ئ');
  });

  testWidgets('MD-48 search: a list with no match shows the empty state', (
    tester,
  ) async {
    await _pump(tester, saved);
    await _type(tester, 'سيارة');
    expect(_ids(tester), isEmpty);
    expect(find.text(FavoritesStrings.filteredEmpty), findsOneWidget);
    expect(_field, findsOneWidget);
    await _type(tester, 'ذرة');
    expect(_ids(tester), [3]);
  });

  testWidgets('MD-48 search: a short focus loss does not close the field', (
    tester,
  ) async {
    await _pump(tester, saved);
    await tester.tap(find.byKey(const ValueKey('fav-search-open')));
    await tester.pumpAndSettle();
    expect(_field, findsOneWidget);
    // The keyboard / IME hands focus over for a moment (empty text).
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(_field);
    await tester.pump(const Duration(milliseconds: 600));
    expect(_field, findsOneWidget);
    await _type(tester, 'ذرة');
    expect(_ids(tester), [3]);

    // A real blur with empty text still folds back into the circle.
    await _clearSearch(tester);
    await tester.tap(find.byKey(const ValueKey('fav-search-open')));
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(_field, findsNothing);
    expect(find.byKey(const ValueKey('fav-search-open')), findsOneWidget);
  });
}
