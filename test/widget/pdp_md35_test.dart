import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/l10n/pdp_strings.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/network/api_transport.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/models/commerce_models.dart';
import 'package:doory_mobile/data/models/product_engagement_models.dart';
import 'package:doory_mobile/data/repositories/product_engagement_repository.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/data/repositories/repo_result.dart';
import 'package:doory_mobile/features/auth/session_controller.dart';
import 'package:doory_mobile/features/product/product_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_auth.dart';
import '../support/fake_transport.dart';

// MD-35: «أضف تقييمك» — only a signed-in buyer who may review the product
// sees it; the sheet posts through the order-based review endpoint.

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

const _order = '0b9f7c1e-2a3d-4e5f-8a9b-1c2d3e4f5a6b';

class _SignedIn extends SessionController {
  @override
  SessionState build() => SessionState(
    user: BuyerUser(id: 1, phone: '', name: 'تجربة'),
    sample: false,
    status: AuthStatus.signedIn,
  );
}

class _Guest extends SessionController {
  @override
  SessionState build() => const SessionState(sample: false);
}

/// The real repository (real submit path) with a chosen eligibility.
class _Repo extends ProductEngagementRepository {
  _Repo(super.transport, super.config, super.writes, this.eligibility);

  final ReviewEligibility eligibility;

  @override
  Future<RepoResult<ReviewEligibility>> reviewEligibility(int id) async =>
      RepoOk(eligibility);
}

FakeAuthWrites _writes({ApiException? fail}) =>
    FakeAuthWrites((method, path, data) async {
      if (fail != null) throw fail;
      return {'id': 99, 'product_id': 7, 'rating': 4, 'comment': 'جيد'};
    });

Future<void> _pump(
  WidgetTester tester, {
  required FakeTransport transport,
  required FakeAuthWrites writes,
  required bool signedIn,
  ReviewEligibility eligibility = const ReviewEligibility(
    eligible: true,
    orderPublicId: _order,
  ),
}) async {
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
        authTransportProvider.overrideWithValue(writes),
        appConfigProvider.overrideWithValue(_config),
        sessionProvider.overrideWith(signedIn ? _SignedIn.new : _Guest.new),
        productEngagementRepositoryProvider.overrideWith(
          (ref) => _Repo(transport, _config, writes, eligibility),
        ),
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

const _button = ValueKey('pdp-add-review');
const _submit = ValueKey('pdp-review-submit');

Future<void> _openSheet(WidgetTester tester) async {
  await tester.tap(find.byKey(_button));
  await tester.pumpAndSettle();
  expect(find.byType(BottomSheet), findsOneWidget);
}

List<AuthCall> _reviewPosts(FakeAuthWrites writes) => [
  for (final call in writes.accountCalls)
    if (call.path.endsWith('/product-reviews')) call,
];

void main() {
  group('product page MD-35 add review', () {
    testWidgets('hidden for a guest', (tester) async {
      await _pump(
        tester,
        transport: _transport(),
        writes: _writes(),
        signedIn: false,
      );
      expect(find.byKey(_button), findsNothing);
      expect(find.text(PdpStrings.addReview), findsNothing);
    });

    testWidgets('hidden when the buyer may not review', (tester) async {
      await _pump(
        tester,
        transport: _transport(),
        writes: _writes(),
        signedIn: true,
        eligibility: const ReviewEligibility(eligible: false),
      );
      expect(find.byKey(_button), findsNothing);
    });

    testWidgets('hidden when the buyer already reviewed', (tester) async {
      await _pump(
        tester,
        transport: _transport(),
        writes: _writes(),
        signedIn: true,
        eligibility: const ReviewEligibility(
          eligible: true,
          alreadyReviewed: true,
          orderPublicId: _order,
        ),
      );
      expect(find.byKey(_button), findsNothing);
    });

    testWidgets('shown when eligible (no sample marker with a real order)', (
      tester,
    ) async {
      await _pump(
        tester,
        transport: _transport(),
        writes: _writes(),
        signedIn: true,
      );
      expect(find.byKey(_button), findsOneWidget);
      expect(find.text(PdpStrings.addReview), findsOneWidget);
    });

    testWidgets('a star rating is required before sending', (tester) async {
      final writes = _writes();
      await _pump(
        tester,
        transport: _transport(),
        writes: writes,
        signedIn: true,
      );
      await _openSheet(tester);
      await tester.tap(find.byKey(_submit));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('pdp-review-rating-required')),
        findsOneWidget,
      );
      expect(_reviewPosts(writes), isEmpty);
    });

    testWidgets('submit posts method, path and body, then refreshes', (
      tester,
    ) async {
      final transport = _transport();
      final writes = _writes();
      await _pump(tester, transport: transport, writes: writes, signedIn: true);
      int reviewLoads() =>
          transport.calls.where((p) => p == '/products/7/reviews').length;
      final before = reviewLoads();

      await _openSheet(tester);
      await tester.tap(find.byKey(const ValueKey('pdp-review-star-4')));
      await tester.enterText(
        find.byKey(const ValueKey('pdp-review-comment')),
        '  جيد  ',
      );
      await tester.tap(find.byKey(_submit));
      await tester.pumpAndSettle();

      final posts = _reviewPosts(writes);
      expect(posts, hasLength(1));
      expect(posts.single.method, 'POST');
      expect(posts.single.path, '/orders/$_order/product-reviews');
      expect(posts.single.data, {
        'product_id': 7,
        'rating': 4,
        'comment': 'جيد',
      });
      expect(isAuthWritePath('POST', posts.single.path), isTrue);
      expect(find.byKey(const ValueKey('pdp-review-sent')), findsOneWidget);
      expect(reviewLoads(), greaterThan(before));
    });

    testWidgets('a backend rejection shows its message', (tester) async {
      final writes = _writes(
        fail: const ApiException(
          ApiFailureKind.validation,
          'The given data was invalid.',
          statusCode: 422,
          fieldErrors: {'comment': 'التعليق طويل جداً'},
        ),
      );
      await _pump(
        tester,
        transport: _transport(),
        writes: writes,
        signedIn: true,
      );
      await _openSheet(tester);
      await tester.tap(find.byKey(const ValueKey('pdp-review-star-5')));
      await tester.tap(find.byKey(_submit));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('pdp-review-error')), findsOneWidget);
      expect(find.text('التعليق طويل جداً'), findsOneWidget);
      expect(find.byKey(const ValueKey('pdp-review-sent')), findsNothing);
    });

    testWidgets('sample eligibility: neutral marker, nothing posted', (
      tester,
    ) async {
      final writes = _writes();
      await _pump(
        tester,
        transport: _transport(),
        writes: writes,
        signedIn: true,
        eligibility: const ReviewEligibility.sample(),
      );
      expect(find.byKey(_button), findsOneWidget);
      await _openSheet(tester);
      await tester.tap(find.byKey(const ValueKey('pdp-review-star-3')));
      await tester.tap(find.byKey(_submit));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('pdp-review-unsupported')),
        findsOneWidget,
      );
      expect(find.text(PdpStrings.notSupportedYet), findsOneWidget);
      expect(_reviewPosts(writes), isEmpty);
    });
  });
}
