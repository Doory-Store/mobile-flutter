import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/l10n/pdp_strings.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/core/widgets/rating_stars.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/product/pdp_sheets.dart';
import 'package:doory_mobile/features/product/product_screen.dart';
import 'package:doory_mobile/features/store/store_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_transport.dart';

// MD-65: exact (fractional) rating stars, fixed-size PDP review cards, the
// «N من التقييمات | M من التعليقات» summary and «رد البائع» with its date.

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

final _long = List.filled(60, 'طعم ممتاز وتغليف جيد').join(' ');

Map<String, dynamic> _card(int id) => {
  'id': id,
  'slug': '$id-item',
  'name': 'منتج رقم $id',
  'price_syp': 900,
  'store_name': 'بقالية أبو سليم',
  'store_slug': 'abu-saleem',
  'average_rating': 3.5,
  'reviews_count': 4,
};

Map<String, dynamic> _product(int reviewsCount) => {
  'id': 7,
  'slug': '7-zayt',
  'name': 'زيت زيتون 750 مل',
  'store': {'id': 3, 'name': 'بقالية أبو سليم', 'slug': 'abu-saleem'},
  'photos': ['https://example.test/storage/products/a/card.webp'],
  'options': [
    {'id': 1, 'label': 'قطعة', 'available': true},
  ],
  'price_syp': 42000,
  'can_purchase': true,
  'available': true,
  'average_rating': 4.7,
  'reviews_count': reviewsCount,
};

List<Map<String, dynamic>> _reviews() => [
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
    'comment': _long,
    'seller_reply': null,
    'seller_replied_at': null,
    'created_at': '2026-11-24T15:53:52+03:00',
  },
  {
    'id': 3,
    'rating': 4,
    'comment': null,
    'seller_reply': null,
    'seller_replied_at': null,
    'created_at': '2026-11-24T15:53:52+03:00',
  },
];

FakeTransport _transport({int total = 3}) {
  return FakeTransport((path, query) async {
    switch (path) {
      case '/products/7':
        return _product(total);
      case '/products/7/reviews':
        return {
          'data': _reviews(),
          'meta': {'page': 1, 'per_page': 50, 'total': total, 'last_page': 1},
        };
      case '/products/7/recommendations':
        return {
          'similar': [_card(21), _card(22)],
          'related': const [],
          'also_viewed': const [],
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

/// The fill of each star (0..1, two decimals) under [stars].
List<double> _fills(WidgetTester tester, Finder stars) => [
  for (final a in tester.widgetList<Align>(
    find.descendant(of: stars, matching: find.byType(Align)),
  ))
    ((a.widthFactor ?? 1) * 100).round() / 100,
];

Future<void> _pumpStars(WidgetTester tester, Widget child) {
  return tester.pumpWidget(
    MaterialApp(
      theme: dooryTheme(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Center(child: child),
      ),
    ),
  );
}

void main() {
  group('starFill (MD-65)', () {
    List<double> row(num? r) => [
      for (var i = 0; i < 5; i++) (starFill(r, i) * 100).round() / 100,
    ];

    test('4.7 fills four stars and 0.7 of the fifth', () {
      expect(row(4.7), [1, 1, 1, 1, 0.7]);
    });
    test('3.5 is three and a half stars, 3.4 is not rounded down', () {
      expect(row(3.5), [1, 1, 1, 0.5, 0]);
      expect(row(3.4), [1, 1, 1, 0.4, 0]);
    });
    test('whole, empty, null and out-of-range ratings', () {
      expect(row(4), [1, 1, 1, 1, 0]);
      expect(row(0), [0, 0, 0, 0, 0]);
      expect(row(null), [0, 0, 0, 0, 0]);
      expect(row(double.nan), [0, 0, 0, 0, 0]);
      expect(row(7), [1, 1, 1, 1, 1]);
    });
  });

  group('RatingStars / StarsRow (MD-65)', () {
    testWidgets('a partial star fills from the right in Arabic', (
      tester,
    ) async {
      await _pumpStars(
        tester,
        const RatingStars(
          rating: 4.7,
          size: 20,
          filledColor: Colors.amber,
          emptyColor: Colors.grey,
        ),
      );
      final aligns = find.byType(Align);
      expect(_fills(tester, find.byType(RatingStars)), [1, 1, 1, 1, 0.7]);
      // In RTL the fifth star is the leftmost; its fill hugs its right edge.
      final fifth = tester.getRect(aligns.at(4));
      final box = tester.getRect(
        find.ancestor(of: aligns.at(4), matching: find.byType(Stack)),
      );
      expect(fifth.right, moreOrLessEquals(box.right));
      expect(fifth.width, moreOrLessEquals(14));
      expect(box.left, lessThan(tester.getRect(aligns.at(0)).left));
    });

    testWidgets('StarsRow: an average is exact, a review int is whole', (
      tester,
    ) async {
      await _pumpStars(tester, const StarsRow(rating: 3.5));
      expect(_fills(tester, find.byType(StarsRow)), [1, 1, 1, 0.5, 0]);
      await _pumpStars(tester, const StarsRow(rating: 4));
      expect(_fills(tester, find.byType(StarsRow)), [1, 1, 1, 1, 0]);
    });
  });

  group('product page reviews (MD-65)', () {
    testWidgets('every average on the page is exact, never rounded', (
      tester,
    ) async {
      await _pump(tester, _transport());
      final averages = find.byWidgetPredicate(
        (w) => w is StarsRow && w.rating == 4.7,
      );
      // Title block and the reviews summary.
      expect(averages, findsNWidgets(2));
      expect(_fills(tester, averages.first), [1, 1, 1, 1, 0.7]);
      expect(_fills(tester, averages.last), [1, 1, 1, 1, 0.7]);
      // Review cards keep their whole int ratings.
      expect(
        _fills(
          tester,
          find.descendant(
            of: find.byType(PdpReviewCard).first,
            matching: find.byType(StarsRow),
          ),
        ),
        [1, 1, 0, 0, 0],
      );
      // Product cards (similar shelf) show 3.5 as three and a half stars.
      final cardStars = find.byWidgetPredicate(
        (w) => w is RatingStars && w.rating == 3.5,
      );
      expect(cardStars, findsWidgets);
      expect(_fills(tester, cardStars.first), [1, 1, 1, 0.5, 0]);

      // The reviews sheet summary is exact too.
      await tester.tap(find.text(PdpStrings.all(3)).last);
      await tester.pumpAndSettle();
      final sheetAverage = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byWidgetPredicate(
          (w) => w is StarsRow && w.rating == 4.7,
        ),
      );
      expect(sheetAverage, findsOneWidget);
      expect(_fills(tester, sheetAverage), [1, 1, 1, 1, 0.7]);
    });

    testWidgets('summary: ratings | comments when the list is complete', (
      tester,
    ) async {
      await _pump(tester, _transport());
      final summary = tester.widget<Text>(
        find.byKey(const ValueKey('pdp-reviews-summary')),
      );
      // 3 reviews (all rated), 2 with a comment.
      expect(summary.data, '3 من التقييمات | 2 من التعليقات');
    });

    testWidgets('summary: ratings only when the list is partial', (
      tester,
    ) async {
      await _pump(tester, _transport(total: 60));
      final summary = tester.widget<Text>(
        find.byKey(const ValueKey('pdp-reviews-summary')),
      );
      expect(summary.data, PdpStrings.ratingsCount(60));
    });

    testWidgets('rail cards share one fixed size; long text ends with …', (
      tester,
    ) async {
      await _pump(tester, _transport());
      // The rail builds lazily: the first two of three are on screen.
      final cards = find.byType(PdpReviewCard);
      expect(cards, findsNWidgets(2));
      for (var i = 0; i < 2; i++) {
        expect(
          tester.getSize(cards.at(i)),
          const Size(PdpReviewCard.railWidth, PdpReviewCard.railHeight),
        );
      }
      final long = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const ValueKey('pdp-review-comment-2')),
          matching: find.byType(Text),
        ),
      );
      expect(long.overflow, TextOverflow.ellipsis);
      expect(long.maxLines, isNotNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('seller reply: «رد البائع» with its date on the left', (
      tester,
    ) async {
      await _pump(tester, _transport());
      final reply = find.byKey(const ValueKey('pdp-review-reply-1'));
      expect(reply, findsOneWidget);
      expect(find.byKey(const ValueKey('pdp-review-reply-2')), findsNothing);
      expect(find.byKey(const ValueKey('pdp-review-reply-3')), findsNothing);
      final title = find.descendant(
        of: reply,
        matching: find.text(PdpStrings.sellerReply),
      );
      final date = find.descendant(
        of: reply,
        matching: find.text('16 تشرين الثاني 2026'),
      );
      expect(title, findsOneWidget);
      expect(date, findsOneWidget);
      expect(
        find.descendant(of: reply, matching: find.text('بقالية أبو سليم')),
        findsNothing,
      );
      expect(tester.getCenter(date).dx, lessThan(tester.getCenter(title).dx));
      expect(find.text('نأسف أن الطعم لم يناسبك.'), findsOneWidget);
    });
  });
}
