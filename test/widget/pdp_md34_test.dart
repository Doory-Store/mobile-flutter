import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/l10n/pdp_strings.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/product/pdp_widgets.dart';
import 'package:doory_mobile/features/product/product_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_transport.dart';

// MD-34: seller replies under reviews, «منتجات مشابهة» above the same-store
// shelf, and the description arrow turning like the specs arrow.

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

Map<String, dynamic> _card(int id) => {
  'id': id,
  'slug': '$id-item',
  'name': 'منتج رقم $id',
  'price_syp': 900,
  'store_name': 'بقالية أبو سليم',
  'store_slug': 'abu-saleem',
};

Map<String, dynamic> _page(List<Object> rows) => {
  'data': rows,
  'meta': {'page': 1, 'per_page': 50, 'total': rows.length, 'last_page': 1},
};

Map<String, dynamic> _product() => {
  'id': 7,
  'slug': '7-zayt',
  'name': 'زيت زيتون 750 مل',
  'description': 'زيت زيتون للسلطات والطبخ المنزلي الخفيف.',
  'store': {'id': 3, 'name': 'بقالية أبو سليم', 'slug': 'abu-saleem'},
  'category': {'id': 12, 'name': 'زيوت وسمون', 'slug': 'grocery-oil'},
  'photos': ['https://example.test/storage/products/a/card.webp'],
  'options': [
    {'id': 1, 'label': 'قطعة', 'available': true},
  ],
  'price_syp': 42000,
  'can_purchase': true,
  'available': true,
  'average_rating': 3.9,
  'reviews_count': 2,
  'buyer_attributes': [
    {'label': 'الحجم', 'value': '750 مل'},
  ],
};

FakeTransport _transport({List<Object>? similar}) {
  return FakeTransport((path, query) async {
    switch (path) {
      case '/products/7':
        return _product();
      case '/products/7/reviews':
        return _page([
          {
            'id': 1,
            'rating': 2,
            'comment': 'الطعم أثقل من المتوقع',
            'seller_reply': 'نأسف أن الطعم لم يناسبك.',
            'seller_replied_at': '2026-11-16T12:09:40+03:00',
            'created_at': '2026-11-24T15:53:52+03:00',
          },
          {
            'id': 2,
            'rating': 5,
            'comment': 'ممتاز',
            'seller_reply': null,
            'created_at': '2026-11-24T15:53:52+03:00',
          },
        ]);
      case '/products/7/questions':
        return _page(const []);
      case '/products/7/recommendations':
        return {
          'similar': similar ?? [_card(21), _card(22), _card(7)],
          'related': [_card(31)],
          'also_viewed': const [],
        };
      case '/stores/abu-saleem':
        return {
          'id': 3,
          'name': 'بقالية أبو سليم',
          'slug': 'abu-saleem',
          'products': _page([_card(41), _card(42)]),
        };
    }
    throw const ApiException(ApiFailureKind.notFound, 'no');
  });
}

Future<void> _pump(WidgetTester tester, FakeTransport transport) async {
  SharedPreferences.setMockInitialValues(const {});
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = const Size(390, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiTransportProvider.overrideWith((ref) => transport),
        appConfigProvider.overrideWithValue(_config),
      ],
      child: MaterialApp(
        theme: dooryTheme(),
        locale: const Locale('ar'),
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: ProductScreen(ref: '7-zayt'),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _arrowOf(String title) => find.descendant(
  of: find.ancestor(of: find.text(title), matching: find.byType(PdpExpandable)),
  matching: find.byType(AnimatedRotation),
);

void main() {
  group('product page MD-34', () {
    testWidgets('a seller reply shows under its review, list and sheet', (
      tester,
    ) async {
      await _pump(tester, _transport());

      const replied = ValueKey('pdp-review-reply-1');
      const plain = ValueKey('pdp-review-reply-2');
      expect(find.byKey(replied), findsOneWidget);
      expect(find.byKey(plain), findsNothing);
      expect(find.text('نأسف أن الطعم لم يناسبك.'), findsOneWidget);
      // Headed with the store name, as the Q&A answers are.
      expect(
        find.descendant(
          of: find.byKey(replied),
          matching: find.text('بقالية أبو سليم'),
        ),
        findsOneWidget,
      );
      // Under its own review: below the review comment.
      expect(
        tester.getTopLeft(find.byKey(replied)).dy,
        greaterThan(tester.getTopLeft(find.text('الطعم أثقل من المتوقع')).dy),
      );

      await tester.tap(find.text(PdpStrings.all(2)).last);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byKey(replied),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byKey(plain),
        ),
        findsNothing,
      );
    });

    testWidgets('«منتجات مشابهة» sits above the same-store shelf', (
      tester,
    ) async {
      await _pump(tester, _transport());

      final similar = find.byKey(const ValueKey('pdp-similar-shelf'));
      final sameStore = find.byKey(const ValueKey('pdp-same-store-shelf'));
      expect(similar, findsOneWidget);
      expect(sameStore, findsOneWidget);
      expect(find.text(PdpStrings.similarProductsTitle), findsOneWidget);
      expect(
        tester.getTopLeft(similar).dy,
        lessThan(tester.getTopLeft(sameStore).dy),
      );
      // Real items from `similar`, without the product itself or `related`.
      expect(
        find.descendant(
          of: similar,
          matching: find.textContaining('منتج رقم 21', findRichText: true),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: similar,
          matching: find.textContaining('منتج رقم 31', findRichText: true),
        ),
        findsNothing,
      );
    });

    testWidgets('an empty similar list hides the section', (tester) async {
      await _pump(tester, _transport(similar: const []));
      expect(find.byKey(const ValueKey('pdp-similar-shelf')), findsNothing);
      expect(find.text(PdpStrings.similarProductsTitle), findsNothing);
      expect(
        find.byKey(const ValueKey('pdp-same-store-shelf')),
        findsOneWidget,
      );
    });

    testWidgets('the description arrow turns like the specs arrow', (
      tester,
    ) async {
      await _pump(tester, _transport());

      final description = _arrowOf(PdpStrings.descriptionTitle);
      final specs = _arrowOf(PdpStrings.featuresTitle);
      expect(description, findsOneWidget);
      expect(specs, findsOneWidget);
      final d = tester.widget<AnimatedRotation>(description);
      final s = tester.widget<AnimatedRotation>(specs);
      expect(d.duration, s.duration);
      expect(d.curve, s.curve);

      // Starts open: turned down (a quarter turn, RTL), like an open specs row.
      expect(d.turns, -0.25);
      expect(s.turns, 0);
      await tester.tap(find.text(PdpStrings.descriptionTitle));
      await tester.pumpAndSettle();
      expect(tester.widget<AnimatedRotation>(description).turns, 0);
      await tester.tap(find.text(PdpStrings.featuresTitle));
      await tester.pumpAndSettle();
      expect(tester.widget<AnimatedRotation>(specs).turns, -0.25);
      await tester.tap(find.text(PdpStrings.descriptionTitle));
      await tester.pumpAndSettle();
      expect(tester.widget<AnimatedRotation>(description).turns, -0.25);
    });
  });
}
