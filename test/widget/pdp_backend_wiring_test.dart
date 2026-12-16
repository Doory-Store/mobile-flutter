import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/format/price_format.dart';
import 'package:doory_mobile/core/l10n/pdp_strings.dart';
import 'package:doory_mobile/core/l10n/shop_strings.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/theme/doory_colors.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/core/widgets/sample_badge.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/product/product_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_transport.dart';

// MD-33: the product page shows what GET /products/{id} and its sibling
// endpoints return; what the API lacks keeps sample data behind the neutral
// grey «تجريبي» pill (never red).

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

Map<String, dynamic> _product() => {
  'id': 7,
  'slug': '7-zayt',
  'name': 'زيت زيتون 750 مل',
  'description': 'زيت زيتون للسلطات والطبخ المنزلي الخفيف.',
  'store': {
    'id': 3,
    'name': 'بقالية أبو سليم',
    'slug': 'abu-saleem',
    'average_rating': 4.5,
    'followers_count': 201,
  },
  'category': {'id': 12, 'name': 'زيوت وسمون', 'slug': 'grocery-oil'},
  'photos': ['https://example.test/storage/products/a/card.webp'],
  'options': [
    {
      'id': 1,
      'label': '250 مل',
      'available': true,
      'price_syp': 16000,
      'compare_at_syp': 20000,
      'discount_percent': 20,
    },
    {
      'id': 2,
      'label': '750 مل',
      'available': true,
      'price_syp': 42000,
      'compare_at_syp': 52500,
      'discount_percent': 20,
    },
  ],
  'price_syp': 42000,
  'compare_at_syp': 52500,
  'discount_percent': 20,
  'can_purchase': true,
  'available': true,
  'average_rating': 3.9,
  'reviews_count': 10,
  'brand_id': 11,
  'brand_name': 'دار المونة',
  'brand_verified': true,
  'share': {
    'url': 'https://example.test/ar/p/7-zayt',
    'share_text': 'شاهد زيت زيتون على دووري',
  },
  'buyer_attributes': [
    {'label': 'الحجم', 'value': '750 مل'},
    {'label': 'الغطاء', 'value': 'معدني'},
  ],
  'badges': [
    {'code': 'local_product', 'label': 'منتج محلي'},
  ],
  'campaign_badge': {
    'title': 'حملة الشتاء',
    'detail': 'خصم على كامل السلة',
    'code': 'WINTER',
  },
};

Map<String, dynamic> _reviews(List<Map<String, dynamic>> rows) => {
  'data': rows,
  'meta': {'page': 1, 'per_page': 50, 'total': rows.length, 'last_page': 1},
};

FakeTransport _transport({
  Map<String, dynamic>? product,
  List<Map<String, dynamic>>? reviews,
  List<Map<String, dynamic>>? questions,
  Object? paymentGuide,
  bool paymentFails = false,
}) {
  return FakeTransport((path, query) async {
    switch (path) {
      case '/products/7':
        return product ?? _product();
      case '/products/7/reviews':
        return _reviews(
          reviews ??
              [
                {
                  'id': 1,
                  'rating': 5,
                  'comment': 'ممتاز وطازج',
                  'created_at': '2026-11-24T15:53:52+03:00',
                },
              ],
        );
      case '/products/7/questions':
        return _reviews(
          questions ??
              [
                {
                  'id': 9,
                  'question': 'كيف يُحفظ بعد الفتح؟',
                  'answer': 'في مكان بارد',
                  'author': 'أحمد',
                  'answers': [
                    {
                      'id': 2,
                      'answer': 'في مكان بارد',
                      'author_role': 'seller',
                    },
                  ],
                  'created_at': '2026-11-24T15:53:52+03:00',
                },
              ],
        );
      case '/payment-guide':
        if (paymentFails) {
          throw const ApiException(ApiFailureKind.server, 'down');
        }
        return paymentGuide ??
            {
              'methods': [
                {'method': 'sham_cash', 'label_ar': 'شام كاش', 'steps_ar': []},
              ],
            };
    }
    throw const ApiException(ApiFailureKind.notFound, 'no');
  });
}

Future<void> _pump(WidgetTester tester, FakeTransport transport) async {
  SharedPreferences.setMockInitialValues(const {});
  final prefs = await SharedPreferences.getInstance();
  // Tall enough that the lazy list builds the whole page.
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

/// Sample copy the product page used to show (removed in MD-43).
const _oldSampleQuestion = 'هل المنتج من إنتاج محلي؟';
const _oldSamplePayment = 'الدفع نقدًا عند الاستلام';

/// Anything painted in the red `backendMissing` colour.
Iterable<String> _redThings(WidgetTester tester) {
  final red = DooryColors.backendMissing;
  final found = <String>[];
  for (final element in find.byType(Text).evaluate()) {
    final text = element.widget as Text;
    if (text.style?.color == red) found.add('Text(${text.data})');
  }
  for (final element in find.byType(Icon).evaluate()) {
    if ((element.widget as Icon).color == red) found.add('Icon');
  }
  for (final element in find.byType(DecoratedBox).evaluate()) {
    final decoration = (element.widget as DecoratedBox).decoration;
    if (decoration is BoxDecoration && decoration.color == red) {
      found.add('DecoratedBox');
    }
  }
  for (final element in find.byType(RichText).evaluate()) {
    var hit = false;
    void visit(InlineSpan span) {
      if (span is! TextSpan) return;
      if (span.style?.color == red) hit = true;
      span.children?.forEach(visit);
    }

    visit((element.widget as RichText).text);
    if (hit) found.add('RichText');
  }
  return found;
}

void main() {
  group('product page backend wiring (MD-33)', () {
    testWidgets('renders the real fields from the API response', (
      tester,
    ) async {
      await _pump(tester, _transport());

      // Brand leads the title; the store name is no longer used there.
      expect(
        find.textContaining('دار المونة', findRichText: true),
        findsWidgets,
      );
      // Gallery badge, campaign strip + row, seller score, followers.
      expect(find.byKey(const ValueKey('pdp-gallery-badge')), findsOneWidget);
      expect(find.text('منتج محلي'), findsOneWidget);
      expect(find.text('حملة الشتاء'), findsWidgets);
      expect(find.text('4.5'), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('pdp-seller-followers')))
            .data,
        PdpStrings.followers(201),
      );
      // Price, struck old price and discount in the sticky bar.
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('pdp-price'))).data,
        formatSyp(42000),
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('pdp-old-price'))).data,
        formatSypDigits(52500),
      );
      expect(find.byKey(const ValueKey('pdp-discount')), findsOneWidget);
      // Options show their own price once picked.
      await tester.tap(find.text('250 مل').first);
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('pdp-price'))).data,
        formatSyp(16000),
      );
      // Attributes, reviews, questions; MD-61 removed the payment methods.
      expect(find.text(PdpStrings.featuresTitle), findsOneWidget);
      expect(find.text('ممتاز وطازج'), findsOneWidget);
      expect(find.text('كيف يُحفظ بعد الفتح؟'), findsOneWidget);
      expect(find.text('أحمد'), findsOneWidget);
      expect(find.text('شام كاش'), findsNothing);
      // None of the old sample questions or payment chips.
      expect(find.text(_oldSampleQuestion), findsNothing);
      expect(find.text(_oldSamplePayment), findsNothing);
    });

    testWidgets('what is left of the samples is neutral and nothing is red', (
      tester,
    ) async {
      await _pump(tester, _transport());

      // MD-43: only the animated ticker's favourites line and the other
      // sellers placeholder still carry a sample marker.
      final badges = tester.widgetList<SampleBadge>(find.byType(SampleBadge));
      expect(badges, isNotEmpty);
      for (final badge in badges) {
        expect(badge.tone, SampleBadgeTone.neutral);
      }
      expect(_redThings(tester), isEmpty);
    });

    testWidgets('a failed payment guide hides the chips (no sample chips)', (
      tester,
    ) async {
      await _pump(tester, _transport(paymentFails: true));
      expect(find.text(_oldSamplePayment), findsNothing);
      expect(find.text('شام كاش'), findsNothing);
      expect(_redThings(tester), isEmpty);
    });

    testWidgets('empty real lists show no sample content', (tester) async {
      final bare = _product()
        ..remove('buyer_attributes')
        ..remove('campaign_badge')
        ..remove('badges')
        ..remove('compare_at_syp')
        ..remove('discount_percent');
      bare['options'] = [
        {'id': 1, 'label': 'قطعة', 'available': true, 'price_syp': 42000},
      ];
      await _pump(
        tester,
        _transport(
          product: bare,
          reviews: const [],
          questions: const [],
          paymentGuide: {'methods': <Object>[]},
        ),
      );

      // Reviews and questions: the empty message, not the old samples.
      expect(find.text(ShopStrings.noReviews), findsOneWidget);
      expect(find.byKey(const ValueKey('pdp-no-questions')), findsOneWidget);
      expect(find.text(_oldSampleQuestion), findsNothing);
      // Attributes, campaign strip, gallery badge, struck price: hidden.
      expect(find.text(PdpStrings.featuresTitle), findsNothing);
      expect(find.text(PdpStrings.specialCode), findsNothing);
      expect(find.byKey(const ValueKey('pdp-gallery-badge')), findsNothing);
      expect(find.byKey(const ValueKey('pdp-old-price')), findsNothing);
      // Payment guide loaded but empty: no chips, no sample chips.
      expect(find.text(_oldSamplePayment), findsNothing);
      // Everything still marked is neutral.
      expect(_redThings(tester), isEmpty);
    });
  });
}
