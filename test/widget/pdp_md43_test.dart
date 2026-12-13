import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/l10n/pdp_strings.dart';
import 'package:doory_mobile/core/l10n/shop_strings.dart';
import 'package:doory_mobile/core/widgets/social_proof_ticker.dart';
import 'package:doory_mobile/features/product/pdp_mock.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/network/api_transport.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/models/commerce_models.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/auth/session_controller.dart';
import 'package:doory_mobile/features/product/product_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_auth.dart';
import '../support/fake_transport.dart';

// MD-43: the product page keeps only what the backend supports. Removed:
// shipping/delivery, Doory commitments, return policy, sample campaign rows,
// verified tick, sample follower count, sample review button, camera icon.
// Wired: «الإبلاغ عن هذا المنتج» → POST /abuse-reports.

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

FakeTransport _transport({List<Object>? similar, Map<String, dynamic>? extra}) {
  return FakeTransport((path, query) async {
    switch (path) {
      case '/products/7':
        return {..._product(), ...?extra};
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

FakeAuthWrites _writes({String status = 'pending', ApiException? fail}) =>
    FakeAuthWrites((method, path, data) async {
      if (fail != null) throw fail;
      return {'id': 5, 'status': status, 'question': 'سؤال'};
    });

Future<void> _pump(
  WidgetTester tester, {
  required FakeTransport transport,
  required FakeAuthWrites writes,
  required bool signedIn,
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

const _submit = ValueKey('pdp-report-submit');
const _sent = ValueKey('pdp-report-sent');

Future<void> _scrollToReport(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.text(ShopStrings.reportListing),
    300,
    scrollable: find.byType(Scrollable).first,
  );
}

Future<void> _openReport(WidgetTester tester) async {
  await tester.tap(find.text(ShopStrings.reportListing));
  await tester.pumpAndSettle();
  expect(find.byType(BottomSheet), findsOneWidget);
}

List<AuthCall> _posts(FakeAuthWrites writes) => [
  for (final call in writes.accountCalls)
    if (call.path == '/abuse-reports') call,
];

void main() {
  group('product page MD-43 removals', () {
    testWidgets('shipping, commitments and return policy are gone', (
      tester,
    ) async {
      await _pump(
        tester,
        transport: _transport(),
        writes: _writes(),
        signedIn: true,
      );
      for (final removed in [
        'التسليم المتوقع',
        'الشحن والتسليم',
        'شركاء التسليم',
        'التزامات دوري',
        'إرجاع سهل',
        'سياسة الإرجاع',
        'توصيل سريع من متاجر قريبة',
        'اختر العنوان',
      ]) {
        expect(find.text(removed), findsNothing, reason: removed);
      }
      // No sample campaign rows (free-delivery threshold) without a live one.
      expect(find.text(PdpStrings.campaignsTitle), findsNothing);
      // The camera (visual search) icon is gone from the search pill.
      expect(find.byIcon(Icons.photo_camera_outlined), findsNothing);
      // No sample «أضف تقييمك» button, even signed in.
      expect(find.byKey(const ValueKey('pdp-add-review')), findsNothing);
      expect(find.text('أضف تقييمك'), findsNothing);
      // No verified tick or follower sample on the seller row.
      expect(find.byKey(const ValueKey('pdp-seller-verified')), findsNothing);
      expect(find.byKey(const ValueKey('pdp-seller-followers')), findsNothing);
    });

    testWidgets('a live campaign shows alone, without an end time', (
      tester,
    ) async {
      await _pump(
        tester,
        transport: _transport(
          extra: {
            'campaign_badge': {
              'title': 'حملة الشتاء',
              'detail': 'خصم على السلة',
              'code': 'WINTER',
            },
          },
        ),
        writes: _writes(),
        signedIn: true,
      );
      expect(find.text(PdpStrings.campaignsTitle), findsOneWidget);
      expect(find.text('حملة الشتاء'), findsWidgets);
      expect(find.text('توصيل مجاني للطلبات فوق 150,000 ل.س'), findsNothing);
      expect(find.textContaining('ينتهي خلال'), findsNothing);
    });

    testWidgets('the animated ticker and other sellers are kept', (
      tester,
    ) async {
      await _pump(
        tester,
        transport: _transport(),
        writes: _writes(),
        signedIn: true,
      );
      expect(find.byType(SocialProofTicker), findsOneWidget);
      // One default placeholder store.
      expect(PdpMock.otherSellers, hasLength(1));
      expect(find.text(PdpStrings.otherSellersTitle), findsOneWidget);
      expect(find.text(PdpMock.otherSellers.single.name), findsOneWidget);
    });
  });

  group('product page MD-43 report this product', () {
    testWidgets('a guest is gated: no sheet, nothing written', (tester) async {
      final writes = _writes();
      await _pump(
        tester,
        transport: _transport(),
        writes: writes,
        signedIn: false,
      );
      await _scrollToReport(tester);
      await tester.tap(find.text(ShopStrings.reportListing));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(_posts(writes), isEmpty);
    });

    testWidgets('a reason is required; post is method, path and body', (
      tester,
    ) async {
      final writes = _writes();
      await _pump(
        tester,
        transport: _transport(),
        writes: writes,
        signedIn: true,
      );
      await _scrollToReport(tester);
      await _openReport(tester);
      expect(
        tester.widget<FilledButton>(find.byKey(_submit)).onPressed,
        isNull,
      );

      await tester.tap(
        find.byKey(
          ValueKey('pdp-report-reason-${PdpStrings.reportReasons[2]}'),
        ),
      );
      await tester.enterText(
        find.byKey(const ValueKey('pdp-report-details')),
        '  السعر مختلف عن المتجر  ',
      );
      await tester.pump();
      await tester.tap(find.byKey(_submit));
      await tester.pumpAndSettle();

      final posts = _posts(writes);
      expect(posts, hasLength(1));
      expect(posts.single.method, 'POST');
      expect(posts.single.path, '/abuse-reports');
      expect(posts.single.data, {
        'subject_type': 'product',
        'subject_id': 7,
        'reason': PdpStrings.reportReasons[2],
        'details': 'السعر مختلف عن المتجر',
      });
      expect(isAuthWritePath('POST', posts.single.path), isTrue);
      expect(find.byKey(_sent), findsOneWidget);
      expect(find.text(PdpStrings.reportSent), findsOneWidget);
    });

    testWidgets('without details only the reason is sent', (tester) async {
      final writes = _writes();
      await _pump(
        tester,
        transport: _transport(),
        writes: writes,
        signedIn: true,
      );
      await _scrollToReport(tester);
      await _openReport(tester);
      await tester.tap(
        find.byKey(
          ValueKey('pdp-report-reason-${PdpStrings.reportReasons.last}'),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(_submit));
      await tester.pumpAndSettle();
      expect(_posts(writes).single.data, {
        'subject_type': 'product',
        'subject_id': 7,
        'reason': PdpStrings.reportReasons.last,
      });
    });

    testWidgets('a 422 shows the backend message and keeps the sheet', (
      tester,
    ) async {
      final writes = _writes(
        fail: const ApiException(
          ApiFailureKind.validation,
          'The given data was invalid.',
          statusCode: 422,
          fieldErrors: {'subject_id': 'الموضوع غير موجود'},
        ),
      );
      await _pump(
        tester,
        transport: _transport(),
        writes: writes,
        signedIn: true,
      );
      await _scrollToReport(tester);
      await _openReport(tester);
      await tester.tap(
        find.byKey(
          ValueKey('pdp-report-reason-${PdpStrings.reportReasons.first}'),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(_submit));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('pdp-report-error')), findsOneWidget);
      expect(find.text('الموضوع غير موجود'), findsOneWidget);
      expect(find.byKey(_sent), findsNothing);
    });
  });
}
